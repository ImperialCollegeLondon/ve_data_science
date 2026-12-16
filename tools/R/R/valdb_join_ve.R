#| ---
#| title: VE join logic and scenario metadata handling
#|
#| description: |
#|     Functions for joining Virtual Ecosystem (VE) outputs to validation data,
#|     including spatial and temporal matching, scenario metadata parsing,
#|     and VE output aggregation.
#|     This file contains the main [join_ve_outputs()] function and supporting helpers.
#|
#| virtual_ecosystem_module: [Soil, Litter]
#|
#| author:
#|   - Hao Ran Lai
#|   - Nicholas Wei Cheng Tan
#|
#| status: final
#|
#| source_files:
#|   - name: get_ve_variables.R
#|     path: tools/R/R/get_ve_variables.R
#|     description: |
#|       Provides `get_data_variables()` and `get_derived_variables()` used by
#|       `join_ve_outputs()`.
#|   - name: valdb_build.R
#|     path: tools/R/R/valdb_build.R
#|     description: |
#|       Provides `fill_point_extent()`; source both through `valdb.R`.
#|
#| package_dependencies:
#|   - cli
#|   - dplyr
#|   - lubridate
#|   - pizzarr
#|   - purrr
#|   - reshape2
#|   - sf
#|   - stats
#|   - tidyr
#|   - toml
#| ---

source(here::here("tools/R/R/get_ve_variables.R"))

#' Read VE scenario metadata from compiled configuration
#'
#' Internal helper for [join_ve_outputs()]. It reads VE grid and timing metadata
#' from a compiled configuration TOML and reconstructs WGS84 spatial bounds from
#' the UTM 50N grid definition.
#'
#' @param config_path Path to a compiled VE configuration TOML file.
#'
#' @returns A list with `grid_res`, `start_date`, `spatial_bounds`, and
#'   `temporal_bounds`.

read_scenario_definition <- function(config_path) {
  scenario <- toml::read_toml(config_path)
  scenario$res <- sqrt(scenario$core$grid$cell_area)
  run_length_parts <- stringr::str_split_1(scenario$core$timing$run_length, " ")
  start_date <- lubridate::ymd(scenario$core$timing$start_date)

  utm_bounds <- c(
    xmin = scenario$core$grid$xoff,
    ymin = scenario$core$grid$yoff,
    xmax = scenario$core$grid$xoff +
      scenario$core$grid$cell_nx * scenario$res,
    ymax = scenario$core$grid$yoff +
      scenario$core$grid$cell_ny * scenario$res
  )

  wgs84_bbox <-
    sf::st_bbox(utm_bounds, crs = sf::st_crs(32650)) |>
    sf::st_as_sfc() |>
    sf::st_transform(crs = 4326) |>
    sf::st_bbox()

  list(
    grid_res = scenario$res,
    start_date = start_date,
    spatial_bounds = stats::setNames(as.numeric(wgs84_bbox), names(wgs84_bbox)),
    temporal_bounds = c(
      start_date,
      start_date +
        lubridate::duration(
          as.numeric(run_length_parts[1]),
          run_length_parts[2]
        )
    )
  )
}


#' Classify whether observation extents are inside scenario bounds
#'
#' Internal helper for [join_ve_outputs()]. A point observation is a
#' zero-width extent, so it is either `"within"` or `"outside"`.
#'
#' @param latitude_min,latitude_max Numeric latitude bounds in WGS84.
#' @param longitude_min,longitude_max Numeric longitude bounds in WGS84.
#' @param bounds_spatial Numeric vector `c(xmin, ymin, xmax, ymax)`.
#'
#' @returns Character vector with values `"within"`, `"partial"`,
#'   `"outside"`, or `"missing"`.

classify_spatial_bounds <- function(
  latitude_min,
  latitude_max,
  longitude_min,
  longitude_max,
  bounds_spatial
) {
  within <-
    (longitude_min >= bounds_spatial[1] & longitude_max <= bounds_spatial[3]) &
    (latitude_min >= bounds_spatial[2] & latitude_max <= bounds_spatial[4])
  overlaps <-
    (longitude_min <= bounds_spatial[3] & longitude_max >= bounds_spatial[1]) &
    (latitude_min <= bounds_spatial[4] & latitude_max >= bounds_spatial[2])
  missing <- is.na(latitude_min) |
    is.na(latitude_max) |
    is.na(longitude_min) |
    is.na(longitude_max)
  dplyr::case_when(
    missing ~ "missing",
    within ~ "within",
    overlaps ~ "partial",
    !overlaps ~ "outside"
  )
}


#' Classify temporal overlap with scenario bounds
#'
#' Internal helper for [join_ve_outputs()].
#'
#' @param time_start Observation start time.
#' @param time_end Observation end time; if missing, `time_start` is used.
#' @param bounds_temporal Length-2 vector with scenario start and end time.
#' @param tz Time zone used for coercing `bounds_temporal`.
#'
#' @returns Character vector with values `"within"`, `"partial"`,
#'   `"outside"`, or `NA`.

classify_temporal_bounds <- function(
  time_start,
  time_end,
  bounds_temporal,
  tz = "UTC"
) {
  obs_end <- dplyr::coalesce(time_end, time_start)
  bounds_temporal <- as.POSIXct(bounds_temporal, tz = tz)
  bounds_start <- bounds_temporal[1]
  bounds_end <- bounds_temporal[2]

  no_overlap <- obs_end <= bounds_start | time_start >= bounds_end
  fully_within <- time_start >= bounds_start & obs_end <= bounds_end

  dplyr::case_when(
    is.na(time_start) ~ NA_character_,
    no_overlap ~ "outside",
    fully_within ~ "within",
    .default = "partial"
  )
}


#' Compute the beta-median of a sample
#'
#' Internal helper for [join_ve_outputs()]. The beta-median med(beta)(F), as
#' defined in Gneiting (2011, "Making and Evaluating Point Forecasts"), is the
#' median of a distribution whose density is proportional to `y^beta * f(y)`,
#' where `f` is the density of `F`. It is the Bayes-optimal point prediction
#' under the scoring function class `S_beta(x, y) = |1 - (y / x)^beta|`, which
#' nests the absolute percentage error (`beta = -1`) and relative error
#' (`beta = 1`). The ordinary median (`beta = 0`) is the limiting case and is
#' optimal for absolute error.
#'
#' @param values Numeric vector of sample values approximating `F`.
#' @param beta Numeric exponent of the beta-median. Must be `0` or the sample
#'   must be strictly positive, since the weighting `values^beta` is otherwise
#'   undefined or infinite.
#'
#' @returns A single numeric value, or `NA_real_` if `values` is empty or the
#'   weighting is not finite for the requested `beta`.

beta_median <- function(values, beta) {
  if (length(values) == 0) {
    return(NA_real_)
  }
  if (length(beta) != 1L || is.na(beta) || !is.finite(beta)) {
    return(NA_real_)
  }
  if (beta == 0) {
    return(stats::median(values))
  }
  if (any(!is.finite(values)) || any(values <= 0)) {
    return(NA_real_)
  }

  log_weights <- beta * log(values)
  weights <- exp(log_weights - max(log_weights))
  order_values <- order(values)
  values_sorted <- values[order_values]
  cumulative_weight <- cumsum(weights[order_values]) / sum(weights)
  values_sorted[which(cumulative_weight >= 0.5)[1]]
}


#' Summarise VE outputs for one validation row
#'
#' Internal helper for [join_ve_outputs()].
#'
#' @param ve_data VE output table prepared by [join_ve_outputs()].
#' @param var_canonical Canonical variable name to match.
#' @param time_start Observation start time.
#' @param time_end Observation end time.
#' @param latitude Observation latitude.
#' @param longitude Observation longitude.
#' @param spatiotemporal_join_class Join class label used to choose matching
#'   logic.
#' @param latitude_min,latitude_max,longitude_min,longitude_max Observation
#'   bounding box. Defaults to the zero-width box at `latitude`, `longitude`.
#'
#' @details Variables with a non-missing `spatial_scope` column are aggregate
#'   landscape- or territory-level series. They are matched by time without
#'   filtering to the observation coordinates. Other variables are filtered to
#'   the cells overlapping the observation bounding box (for a point, the cell
#'   containing it) when it is spatially within or partially within the
#'   scenario.
#'
#' @returns Named vector with `value_VE_q05`, `value_VE_q50`, `value_VE_q95`,
#'   `value_VE_med_neg1`, `value_VE_mean`, and `value_VE_n`.

join_ve_outputs_per_row <- function(
  ve_data,
  var_canonical,
  time_start,
  time_end,
  latitude,
  longitude,
  spatiotemporal_join_class,
  latitude_min = latitude,
  latitude_max = latitude,
  longitude_min = longitude,
  longitude_max = longitude
) {
  # placeholder to fill NA for empty variables
  empty_quantiles <- c(
    value_VE_q05 = NA_real_,
    value_VE_q50 = NA_real_,
    value_VE_q95 = NA_real_,
    value_VE_med_neg1 = NA_real_,
    value_VE_mean = NA_real_,
    value_VE_n = 0L
  )

  if (startsWith(spatiotemporal_join_class, "spatial_missing_temporal_")) {
    return(empty_quantiles)
  }

  # flag indicating whether the matched variable data has a spatial scope
  matched_variable_data <-
    ve_data |>
    dplyr::filter(var_canonical == !!var_canonical)
  has_spatial_scope <- "spatial_scope" %in%
    names(matched_variable_data) &&
    any(!is.na(matched_variable_data$spatial_scope))

  # function to summarise/aggregate VE outputs
  # currently it is median, the lower/upper quantiles, the beta = -1 median
  # med(-1)(F) (the theoretically proper point prediction to pair with
  # absolute percentage error (APE) scoring), and the mean (the Bayes-optimal
  # prediction for squared error (SE) scoring; Gneiting 2011); this can be
  # changed later
  summarise_ve_outputs <- function(data) {
    values <- dplyr::pull(data, value)
    if (length(values) == 0) {
      return(empty_quantiles)
    }
    c(
      stats::quantile(values, probs = c(0.05, 0.5, 0.95)) |>
        stats::setNames(c("value_VE_q05", "value_VE_q50", "value_VE_q95")),
      value_VE_med_neg1 = beta_median(values, beta = -1),
      value_VE_mean = mean(values),
      value_VE_n = length(values)
    )
  }

  # For interval observations, match both time_start and time_end to their
  # nearest VE timestamps. For point observations (time_end is NA), match only
  # time_start. This ensures we aggregate VE values over the matched simulation
  # interval, not just a single timepoint.
  ve_dates <-
    matched_variable_data |>
    dplyr::pull(date) |>
    unique() |>
    sort()

  if (length(ve_dates) == 0) {
    return(empty_quantiles)
  }

  # Find nearest VE timestamp to observation start
  obs_start_diff <- abs(as.numeric(difftime(
    ve_dates,
    time_start,
    units = "secs"
  )))
  nearest_start <- ve_dates[which.min(obs_start_diff)]

  # Find nearest VE timestamp to observation end (or start if no end provided)
  obs_end_effective <- if (!is.na(time_end) && time_end > time_start) {
    time_end
  } else {
    time_start
  }
  obs_end_diff <- abs(as.numeric(difftime(
    ve_dates,
    obs_end_effective,
    units = "secs"
  )))
  nearest_end <- ve_dates[which.min(obs_end_diff)]

  # Use the matched interval: all VE outputs from nearest_start to nearest_end
  ve_interval_start <- min(nearest_start, nearest_end)
  ve_interval_end <- max(nearest_start, nearest_end)

  switch(
    spatiotemporal_join_class,
    "spatial_partial_temporal_within" = ,
    "spatial_within_temporal_within" = {
      matched_data <-
        matched_variable_data |>
        dplyr::filter(
          date >= ve_interval_start,
          date <= ve_interval_end
        )
      # Cell-level variables keep only cells overlapping the observation
      # bounding box; landscape-level (spatial_scope) variables keep all.
      if (!has_spatial_scope) {
        matched_data <-
          matched_data |>
          dplyr::filter(
            lat_min <= !!latitude_max & !!latitude_min <= lat_max,
            lon_min <= !!longitude_max & !!longitude_min <= lon_max
          )
      }
      matched_data |>
        summarise_ve_outputs()
    },
    "spatial_within_temporal_outside" = empty_quantiles,
    "spatial_within_temporal_partial" = empty_quantiles,
    "spatial_outside_temporal_within" = {
      matched_variable_data |>
        dplyr::filter(
          date >= ve_interval_start,
          date <= ve_interval_end
        ) |>
        summarise_ve_outputs()
    },
    "spatial_outside_temporal_outside" = empty_quantiles,
    "spatial_outside_temporal_partial" = empty_quantiles,
    "spatial_partial_temporal_outside" = empty_quantiles,
    "spatial_partial_temporal_partial" = empty_quantiles,
    stop("Unknown case: ", spatiotemporal_join_class)
  )
}


#' Join VE outputs to a validation database
#'
#' Reads direct and derived Virtual Ecosystem (VE) outputs, reshapes VE spatial
#' and temporal coordinates, classifies validation observations against scenario
#' bounds, and appends VE quantile predictions to each validation row.
#'
#' The output preserves all rows and columns of `validation_database` and adds
#' `value_VE_q05`, `value_VE_q50`, `value_VE_q95`, `value_VE_med_neg1`, and
#' `value_VE_mean`, and `value_VE_n`. The integer `value_VE_n` counts matched
#' model values used for the summaries, including repeated values. It can be
#' positive when `value_VE_med_neg1` is unavailable; zero means no values were
#' available for the summaries; it is not a count of field observations,
#' distinct values, or independent samples. `value_VE_med_neg1` is med(-1)(F)
#' (Gneiting 2011), the theoretically proper point prediction to pair with
#' absolute percentage error (APE) scoring; it differs from the ordinary
#' median `value_VE_q50` used for absolute error. `value_VE_mean` is the
#' Bayes-optimal point prediction to pair with squared error (SE) scoring. If
#' matched values are non-positive or cannot produce finite weights,
#' `value_VE_med_neg1` is `NA` and a warning reports the number of affected
#' rows.
#'
#' @param validation_database A data frame containing at least
#'   `var_canonical`, `time_start`, `time_end`, `latitude`, and `longitude`.
#'   Optional `latitude_min`, `latitude_max`, `longitude_min`, and
#'   `longitude_max` give a bounding box; rows without one are points.
#' @param zarr_path Path to VE model outputs in a Zarr store.
#' @param config_path Path to a compiled VE configuration TOML.
#' @param cohort_data_path Optional path to the animal cohort CSV for the model
#'   run. When supplied, FG landscape densities are calculated and included.
#'
#' @details
#' Temporal matching uses nearest-neighbor interval semantics:
#' \itemize{
#'   \item For point observations (no `time_end`): match `time_start` to the nearest
#'         VE output timestamp and aggregate all VE values at that timestamp.
#'   \item For interval observations (with `time_end`): match `time_start` and
#'         `time_end` separately to their nearest VE timestamps, then aggregate
#'         all VE values within the matched interval. This ensures observations
#'         spanning a time window are compared to VE predictions over the
#'         corresponding simulation interval.
#' }
#' Spatiotemporal join classes then determine spatial filtering:
#' \itemize{
#'   \item `spatial_within_temporal_within`: aggregate within the matched time
#'         interval. Cell-level variables are filtered to cells overlapping the
#'         observation bounding box (for a point, the cell containing it);
#'         variables with `spatial_scope` are matched
#'         as landscape- or territory-level series without coordinate filtering.
#'   \item `spatial_partial_temporal_within`: as above, for a bounding box that
#'         only partly overlaps the scenario; only the overlapping cells are
#'         used.
#'   \item `spatial_outside_temporal_within`: aggregate within the matched time
#'         interval across all cells (temporal matching only, no spatial filter).
#'   \item `spatial_missing`: return `NA` quantiles with a warning.
#'   \item Other classes are not yet implemented and currently return `NA` quantiles by design. There will be a warning to the user.
#' }
#'
#' @returns A data frame with six appended columns: `value_VE_q05`,
#'   `value_VE_q50`, `value_VE_q95`, `value_VE_med_neg1`, `value_VE_mean`,
#'   and integer `value_VE_n`.
#'
#' @export
#'
#' @examples
#' \dontrun{
#' module_name <- "soil"
#' scenario_group <- "maliau"
#' scenario_name <- "maliau_2"
#' validation_root <- here::here(
#'   "data", "derived", module_name, "validation"
#' )
#' scenario_root <- here::here(
#'   "data", "scenarios", scenario_group, scenario_name, "out"
#' )
#' db <- arrow::open_dataset(file.path(validation_root, "database")) |>
#'   dplyr::collect()
#' join_ve_outputs(
#'   validation_database = db,
#'   zarr_path = file.path(scenario_root, "model_data.zarr"),
#'   config_path = file.path(scenario_root, "compiled_configuration.toml")
#' )
#' }

join_ve_outputs <- function(
  validation_database,
  zarr_path,
  config_path,
  cohort_data_path = NULL
) {
  scenario_def <- read_scenario_definition(config_path)

  # Half-cell offset used to convert grid centroids to grid bounds.
  grid_offset <- scenario_def$grid_res / 2

  # xy coordinates: convert UTM centroids to WGS84 cell bounds.
  xy_ve <-
    get_data_variables(zarr_path, group = "outputs", variables = c("x", "y")) |>
    reshape2::melt() |>
    tidyr::pivot_wider(names_from = L1, values_from = value) |>
    dplyr::mutate(
      x_min = x - grid_offset,
      x_max = x + grid_offset,
      y_min = y - grid_offset,
      y_max = y + grid_offset,
      geometry = purrr::pmap(
        list(x_min, x_max, y_min, y_max),
        \(xmin, xmax, ymin, ymax) {
          sf::st_polygon(list(matrix(
            c(xmin, ymin, xmax, ymin, xmax, ymax, xmin, ymax, xmin, ymin),
            ncol = 2,
            byrow = TRUE
          )))
        }
      )
    ) |>
    sf::st_as_sf(sf_column_name = "geometry", crs = 32650) |>
    sf::st_transform(crs = 4326) |>
    dplyr::mutate(
      bbox = purrr::map(geometry, sf::st_bbox),
      lon_min = purrr::map_dbl(bbox, \(b) b[["xmin"]]),
      lon_max = purrr::map_dbl(bbox, \(b) b[["xmax"]]),
      lat_min = purrr::map_dbl(bbox, \(b) b[["ymin"]]),
      lat_max = purrr::map_dbl(bbox, \(b) b[["ymax"]])
    ) |>
    dplyr::select(-bbox) |>
    sf::st_drop_geometry()

  # Timestamps from VE simulation.
  timestamp_ve <-
    get_data_variables(
      zarr_path,
      group = "outputs",
      variables = c("timestamp")
    ) |>
    reshape2::melt() |>
    tidyr::pivot_wider(names_from = L1, values_from = value)

  # Direct data variables from the Zarr store.
  vars_target <- base::unique(validation_database$var_canonical)
  vars_ve_output <-
    pizzarr::zarr_open(zarr_path)$get_item("outputs")$get_store()$listdir(
      "outputs"
    )
  # Identify the direct data variables that are present in both the
  #   validation database and the VE outputs.
  vars_direct <- base::intersect(vars_target, vars_ve_output)
  # Store them in tibble
  data_variables <- tibble::tibble()
  if (length(vars_direct) > 0L) {
    data_variables <-
      get_data_variables(
        zarr_path,
        group = "outputs",
        variables = vars_direct
      ) |>
      reshape2::melt() |>
      dplyr::rename(var_canonical = L1)
  }

  # Derived variables, calculated from direct data variables.
  all_derived_variables <-
    get_derived_variables(
      zarr_path,
      config_path,
      group = "outputs",
      cohort_data_path = cohort_data_path
    )
  # Separate derived variables into those with/without a spatial scope
  has_spatial_scope <- purrr::map_lgl(
    all_derived_variables,
    function(variable) {
      "spatial_scope" %in% names(dimnames(variable))
    }
  )
  fg_density_arrays <- all_derived_variables[has_spatial_scope]
  cell_derived_arrays <- all_derived_variables[!has_spatial_scope]
  # Melt the cell-derived arrays into a long format for further processing
  derived_variables <- cell_derived_arrays |>
    reshape2::melt() |>
    dplyr::rename(var_canonical = L1)
  # Process the density arrays if any exist
  if (length(fg_density_arrays) > 0L) {
    fg_density_variables <-
      purrr::imap_dfr(
        fg_density_arrays,
        function(variable, variable_name) {
          variable |>
            reshape2::melt() |>
            dplyr::mutate(
              var_canonical = variable_name,
              time_index = as.integer(time_index)
            )
        }
      )
    # Combine the density variables with the cell-derived variables
    derived_variables <-
      dplyr::bind_rows(
        derived_variables,
        fg_density_variables
      )
  }

  ve_variables <-
    dplyr::bind_rows(data_variables, derived_variables) |>
    dplyr::left_join(
      dplyr::select(
        xy_ve,
        cell_id,
        dplyr::starts_with("lon"),
        dplyr::starts_with("lat")
      ),
      by = dplyr::join_by(cell_id)
    ) |>
    dplyr::left_join(timestamp_ve, by = dplyr::join_by(time_index)) |>
    dplyr::mutate(date = scenario_def$start_date + timestamp)

  scenario_bounds <- list(
    spatial = scenario_def$spatial_bounds,
    temporal = scenario_def$temporal_bounds
  )

  validation_database_classified <-
    validation_database |>
    fill_point_extent() |>
    dplyr::mutate(
      spatial_join_class = classify_spatial_bounds(
        latitude_min,
        latitude_max,
        longitude_min,
        longitude_max,
        scenario_bounds$spatial
      ),
      temporal_join_class = classify_temporal_bounds(
        time_start,
        time_end,
        scenario_bounds$temporal
      )
    ) |>
    dplyr::mutate(
      spatiotemporal_join_class = paste(
        "spatial",
        spatial_join_class,
        "temporal",
        temporal_join_class,
        sep = "_"
      )
    )

  n_missing_spatial <- sum(
    validation_database_classified$spatial_join_class == "missing"
  )
  if (n_missing_spatial > 0) {
    cli::cli_warn(
      "{n_missing_spatial} observation{?s} have missing spatial coordinates;
       their VE quantiles will be NA."
    )
  }

  # A summary warning if any of the unimplemented spatiotemporal classes is
  # found in the database
  unimplemented_summary_classes <- c(
    "spatial_within_temporal_outside",
    "spatial_within_temporal_partial",
    "spatial_outside_temporal_outside",
    "spatial_outside_temporal_partial",
    "spatial_partial_temporal_outside",
    "spatial_partial_temporal_partial"
  )
  unimplemented_counts <-
    validation_database_classified |>
    dplyr::count(spatiotemporal_join_class, name = "n") |>
    dplyr::filter(spatiotemporal_join_class %in% unimplemented_summary_classes)
  if (nrow(unimplemented_counts) > 0) {
    counts_text <- paste0(
      unimplemented_counts$spatiotemporal_join_class,
      "=",
      unimplemented_counts$n,
      collapse = ", "
    )
    cli::cli_warn(c(
      "Summary method not implemented yet for selected classes.",
      "i" = "Rows will return NA quantiles for: {.val {counts_text}}"
    ))
  }

  joined_database <- validation_database_classified |>
    dplyr::mutate(
      value_VE = purrr::pmap(
        list(
          var_canonical = var_canonical,
          time_start = time_start,
          time_end = time_end,
          latitude = latitude,
          longitude = longitude,
          spatiotemporal_join_class = spatiotemporal_join_class,
          latitude_min = latitude_min,
          latitude_max = latitude_max,
          longitude_min = longitude_min,
          longitude_max = longitude_max
        ),
        \(...) join_ve_outputs_per_row(ve_data = ve_variables, ...)
      )
    ) |>
    tidyr::unnest_wider(value_VE) |>
    dplyr::mutate(value_VE_n = as.integer(value_VE_n))

  unavailable_medians <- sum(
    !is.na(joined_database$value_VE_q50) &
      is.na(joined_database$value_VE_med_neg1)
  )
  if (unavailable_medians > 0) {
    cli::cli_warn(c(
      "{unavailable_medians} matched row{?s} without a beta-median prediction.",
      "i" = paste(
        "Model values must be strictly positive and weights must have",
        "a finite, nonzero total."
      )
    ))
  }

  joined_database
}
