#| ---
#| title: Virtual Ecosystem variable retrieval and derivation
#|
#| description: |
#|     Functions for retrieving and computing derived Virtual Ecosystem
#|     variables from Zarr output datasets, plus a legacy netCDF reader for
#|     backward compatibility.
#|
#| virtual_ecosystem_module: All
#|
#| author:
#|   - Hao Ran Lai
#|   - Nicholas Wei Cheng Tan
#|
#| status: final
#|
#| input_files:
#|     - Virtual Ecosystem Zarr output dataset (.zarr)
#|     - Virtual Ecosystem netCDF dataset (.nc)
#|     - Virtual Ecosystem configuration TOML file (.toml)
#|
#| output_files: None (returns R objects)
#|
#| package_dependencies:
#|     - pizzarr
#|     - tidync
#|     - purrr
#|     - dplyr
#|     - here
#|     - stringr
#|     - toml
#|     - cli
#|     - readr
#|     - reticulate
#|
#| usage_notes: |
#|     See individual function documentation below for details and examples.
#| ---

#' Retrieve (non-dimension) state variables from a Zarr dataset
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param group Character string for which Zarr group to retrieve data from.
#'   One of `"outputs"` (default), `"inputs"`, or `"init"`.
#' @param variables Optional character vector of variable names to retrieve.
#'   If `NULL` (default), all non-dimension state variables are retrieved.
#'
#' @returns A named list of arrays for the requested non-dimension state
#'   variables. Names correspond to variable names.
#'
#' @examples
#' \dontrun{
#'   # Retrieve all variables from outputs group
#'   all_vars <- get_data_variables("out/model_state.zarr", group = "outputs")
#'
#'   # Retrieve specific variables from inputs group
#'   subset_vars <- get_data_variables(
#'     "out/model_state.zarr",
#'     group = "inputs",
#'     variables = c("air_temperature", "precipitation")
#'   )
#' }
#'
#' @export

get_data_variables <- function(
  zarr_path,
  group = c("outputs", "inputs", "init"),
  variables = NULL
) {
  # read Zarr variables from VE
  ve_vars <- pizzarr::zarr_open(zarr_path)$get_item(group)

  # retrieve state variables
  vars <- ve_vars$get_store()$listdir(group)
  var_discard <- c(".zattrs", ".zgroup", "number", "spatial_ref")
  vars <- vars[vars %notin% var_discard]

  # use all variables if none specified,
  # otherwise validate requested variables exist
  if (!is.null(variables)) {
    # check that all requested variables are present in the data
    missing_vars <- setdiff(variables, vars)
    if (length(missing_vars) > 0) {
      cli::cli_abort(
        "The following variables are not found: {.val {missing_vars}}"
      )
    }
  } else {
    variables <- vars
  }

  # check that all variables have shape
  var_dims <- purrr::map_int(variables, \(var) {
    ve_vars$get_item(var)$get_ndim()
  })
  if (any(var_dims == 0)) {
    var_zero_dim <- variables[var_dims == 0]
    cli::cli_abort(
      "The following variables have zero dimension: {.val {var_zero_dim}}.
      Did you intend to remove them?"
    )
  }

  # extract each variable's array
  # also put the dimension names back from the attributes
  # for Zarr V2 the dimension-name is a clunky round-about process
  out <- purrr::map(
    variables,
    \(variable) {
      tmp_zarr <- ve_vars$get_item(variable)
      out_array <- tmp_zarr$as.array()
      if (inherits(out_array, "integer64")) {
        out_array <- array(as.numeric(out_array), dim = dim(out_array))
      }
      dimnames_names <-
        tmp_zarr$get_attrs()$to_list()$`_ARRAY_DIMENSIONS` |>
        unlist()
      dimnames <-
        dimnames_names |>
        purrr::map(\(name) {
          coordinate <- ve_vars$get_item(name)$as.array()
          if (inherits(coordinate, "integer64")) {
            coordinate <- as.character(coordinate)
          }
          coordinate
        })
      names(dimnames) <- dimnames_names
      dimnames(out_array) <- dimnames
      return(out_array)
    },
    .progress = TRUE
  )

  names(out) <- variables
  return(out)
}


#' Retrieve (non-dimension) state variables from a netCDF file
#'
#' @param tidync A tidync object from tidync(), which reads in data from
#'   a netCDF file.
#' @param variables Optional character vector of variable names to retrieve.
#'   If `NULL` (default), all non-dimension state variables are retrieved.
#'
#' @returns A list of arrays for all non-dimension state variables, including
#'   each of their dimension names. Names correspond to variable names.
#'
#' @examples
#' \dontrun{
#'   # Retrieve all variables
#'   nc <- tidync::tidync("data.nc")
#'   all_vars <- get_data_variables_nc(nc)
#'
#'   # Retrieve specific variables
#'   subset_vars <- get_data_variables_nc(
#'     nc,
#'     variables = c("temp", "precip")
#'   )
#' }
#'
#' @export

get_data_variables_nc <- function(tidync, variables = NULL) {
  # retrieve all non-dimension state variables
  vars <-
    tidync$variable |>
    dplyr::filter(dim_coord == FALSE) |>
    dplyr::pull(name)

  # use all variables if none specified,
  # otherwise validate requested variables exist
  if (!is.null(variables)) {
    # check that all requested variables are present in the data
    missing_vars <- setdiff(variables, vars)
    if (length(missing_vars) > 0) {
      cli::cli_abort(
        "The following variables are not found: {.val {missing_vars}}"
      )
    }
  } else {
    # default to all available variables
    variables <- vars
  }

  # activate each variable and extract its array iteratively
  out <-
    variables |>
    purrr::map(\(var) {
      tidync |>
        tidync::activate(var) |>
        tidync::hyper_array(drop = FALSE) |>
        purrr::pluck(var)
    })
  names(out) <- variables
  return(out)
}

#' Get derived variables
#'
#' Wrapper around \code{get_*()} to compute derived variables from a
#' Virtual Ecosystem Zarr output dataset.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config_path Path to the exported full VE configuration TOML file.
#' @param ... Additional arguments passed to \code{get_data_variables()}.
#' @param cohort_data_path Optional path to the animal cohort CSV for the model
#'   run. When supplied, FG population-density arrays are appended: landscape
#'   series named `density_<FG>_L5` and per-cell arrays named
#'   `cell_density_<FG>_L5`.
#' @return A named list with derived variables.
#'
#' @examples
#' \dontrun{
#'   zarr_path <- "data/scenarios/maliau/maliau_2/out/model_data.zarr"
#'   config_path <-
#'     "data/scenarios/maliau/maliau_2/out/compiled_configuration.toml"
#'   get_derived_variables(zarr_path, config_path)
#' }
#'
#' @export

get_derived_variables <- function(
  zarr_path,
  config_path,
  ...,
  cohort_data_path = NULL
) {
  config <- toml::read_toml(config_path)

  # first collect the derived variables that are returned as a single array
  derived_variables <- list(
    total_soil_c_per_volume = get_total_soil_c_per_volume(zarr_path),
    total_soil_c_per_mass = get_total_soil_c_per_mass(zarr_path, config),
    total_soil_c_per_area = get_total_soil_c_per_area(zarr_path, config),
    total_soil_n_per_volume = get_total_soil_n_per_volume(zarr_path, config),
    total_soil_n_per_mass = get_total_soil_n_per_mass(zarr_path, config),
    total_soil_n_per_area = get_total_soil_n_per_area(zarr_path, config),
    total_soil_p_per_volume = get_total_soil_p_per_volume(zarr_path, config),
    total_soil_p_per_mass = get_total_soil_p_per_mass(zarr_path, config),
    total_soil_p_per_area = get_total_soil_p_per_area(zarr_path, config),
    soil_n_pool_ammonium_per_mass = get_soil_n_pool_ammonium_per_mass(
      zarr_path,
      config
    ),
    soil_n_pool_nitrate_per_mass = get_soil_n_pool_nitrate_per_mass(
      zarr_path,
      config
    ),
    soil_p_pool_labile_per_mass = get_soil_p_pool_labile_per_mass(
      zarr_path,
      config
    ),
    soil_n_pool_inorganic_per_volume = get_soil_n_pool_inorganic_per_volume(
      zarr_path,
      config
    ),
    soil_n_pool_inorganic_per_area = get_soil_n_pool_inorganic_per_area(
      zarr_path,
      config
    ),
    soil_respiration_CO2_molar = get_soil_respiration_CO2_molar(zarr_path),
    soil_respiration_CO2_mass = get_soil_respiration_CO2_mass(zarr_path),
    soil_nitrous_oxide_emission_N2O_mass = get_soil_nitrous_oxide_emission_N2O_mass(
      zarr_path
    )
  ) |>
    # then collect the derived variables that are returned as a list of arrays
    append(get_soil_np_pool_microbial(zarr_path, config))

  if (!is.null(cohort_data_path)) {
    # Density series are filled over every simulated time step, so absent
    # functional groups read as zero instead of matching a neighbouring step
    timestamp <- get_data_variables(
      zarr_path,
      group = "outputs",
      variables = "timestamp"
    )$timestamp
    time_index <- as.integer(dimnames(timestamp)$time_index)

    derived_variables <- append(
      derived_variables,
      c(
        get_fg_population_density(
          cohort_data_path = cohort_data_path,
          config = config,
          time_index = time_index
        ),
        get_fg_population_density(
          cohort_data_path = cohort_data_path,
          config = config,
          density_scope = "cell",
          time_index = time_index
        )
      )
    )
  }

  derived_variables
}


#' Calculate functional-group population density from animal cohort output
#'
#' Wraps the Python density calculator and labels each FG series with its
#' canonical variable name for validation matching.
#'
#' @param cohort_data_path Path to the animal cohort CSV for the model run.
#' @param config A parsed VE configuration containing grid settings.
#' @param density_unit Unit used by the Python calculator: `m2`, `ha`, or `km2`.
#' @param density_scope Area used by the Python calculator: `landscape`,
#'   `territory`, or `cell`.
#' @param complexity_level Functional-group level used in canonical names.
#' @param territory_column Cohort CSV column containing territory cell lists.
#' @param time_index Optional integer vector of all simulated time steps. Steps
#'   with no cohort rows are filled with zero. Defaults to the steps present in
#'   the cohort file.
#'
#' @returns A named list of arrays, one per functional group. For `landscape`
#'   and `territory`, each array has `spatial_scope` and `time_index`
#'   dimensions and is named `density_<FG>_L<level>`. For `cell`, each array
#'   has `time_index` and `cell_id` dimensions, like other VE grid variables,
#'   and is named `cell_density_<FG>_L<level>`.
#'
#' @export

get_fg_population_density <- function(
  cohort_data_path,
  config,
  density_unit = "km2",
  density_scope = "landscape",
  complexity_level = 5L,
  territory_column = "territory",
  time_index = NULL
) {
  grid <- config$core$grid
  cohort_df <- readr::read_csv(cohort_data_path, show_col_types = FALSE)

  density_tool <- reticulate::import_from_path(
    "ve_data_tools.fg_population_density",
    path = here::here("tools", "python", "src"),
    convert = FALSE
  )
  density_df <- density_tool$calculate_fg_population_density(
    cohort_df = cohort_df,
    cell_size = sqrt(grid$cell_area),
    n_cells_x = as.integer(grid$cell_nx),
    n_cells_y = as.integer(grid$cell_ny),
    density_unit = density_unit,
    density_scope = density_scope,
    territory_column = territory_column
  ) |>
    reticulate::py_to_r()

  build_fg_density_arrays(
    density_df = density_df,
    density_scope = density_scope,
    complexity_level = complexity_level,
    time_index = time_index,
    cell_id = seq_len(grid$cell_nx * grid$cell_ny) - 1L
  )
}

#' Build per-functional-group density arrays from the density calculator output
#'
#' Pure reshaping step of [get_fg_population_density()], kept separate so it
#' can be used and tested without Python. Every array covers all `time_index`
#' values (and all `cell_id` values for the cell scope); combinations missing
#' from `density_df` are zero.
#'
#' @param density_df Data frame returned by the Python density calculator, with
#'   `functional_group`, `time_index`, `population_density`, and `cell_id` for
#'   the cell scope.
#' @param density_scope `landscape`, `territory`, or `cell`.
#' @param complexity_level Functional-group level used in canonical names.
#' @param time_index Integer vector of all time steps. Defaults to the steps in
#'   `density_df`.
#' @param cell_id Integer vector of all grid cells, used for the cell scope.
#'
#' @returns A named list of arrays; see [get_fg_population_density()].

build_fg_density_arrays <- function(
  density_df,
  density_scope,
  complexity_level = 5L,
  time_index = NULL,
  cell_id = NULL
) {
  is_cell <- density_scope == "cell"
  if (is.null(time_index)) {
    time_index <- sort(unique(density_df$time_index))
  }
  if (is_cell && is.null(cell_id)) {
    cell_id <- sort(unique(density_df$cell_id))
  }

  outside_run <- !density_df$time_index %in% time_index
  if (any(outside_run)) {
    cli::cli_warn(
      "Dropping density rows at {sum(outside_run)} time step{?s} not in the
       simulated {.arg time_index}."
    )
    density_df <- density_df[!outside_run, , drop = FALSE]
  }

  density_groups <- split(density_df, density_df$functional_group)

  density_arrays <- purrr::map(density_groups, function(group_data) {
    time_position <- match(group_data$time_index, time_index)
    density <- as.numeric(group_data$population_density)
    if (is_cell) {
      density_array <- array(
        0,
        dim = c(length(time_index), length(cell_id)),
        dimnames = list(
          time_index = as.character(time_index),
          cell_id = as.character(cell_id)
        )
      )
      density_array[cbind(
        time_position,
        match(group_data$cell_id, cell_id)
      )] <- density
    } else {
      density_array <- array(
        0,
        dim = c(1L, length(time_index)),
        dimnames = list(
          spatial_scope = density_scope,
          time_index = as.character(time_index)
        )
      )
      density_array[cbind(1L, time_position)] <- density
    }
    density_array
  })
  names(density_arrays) <- paste0(
    if (is_cell) "cell_density_" else "density_",
    names(density_groups),
    "_L",
    complexity_level
  )

  density_arrays
}

#' Arrange per-cell FG density arrays on the x/y grid
#'
#' Reshapes the `cell_density_<FG>_L<level>` arrays from
#' [get_fg_population_density()] into one array indexed by grid position, for
#' maps and export. The validation join keeps using the `cell_id` form.
#'
#' @param cell_density_arrays Named list of `time_index` by `cell_id` arrays.
#' @param x,y Numeric cell-centre coordinates (UTM, from the VE `x` and `y`
#'   variables), named by `cell_id`.
#'
#' @returns Array with dimensions `x`, `y`, `time_index`, and `FG`, holding
#'   population density. `x` and `y` are in increasing order. `FG` is the name
#'   without the `cell_density_` prefix and `_L<level>` suffix.
#'
#' @export

cell_density_to_xy_array <- function(cell_density_arrays, x, y) {
  x_values <- sort(unique(x))
  y_values <- sort(unique(y))
  fg_names <- sub(
    "_L[0-9]+$",
    "",
    sub("^cell_density_", "", names(cell_density_arrays))
  )

  first_array <- cell_density_arrays[[1]]
  time_index <- dimnames(first_array)$time_index
  cell_id <- dimnames(first_array)$cell_id
  n_time <- length(time_index)
  n_cell <- length(cell_id)
  x_position <- match(x[cell_id], x_values)
  y_position <- match(y[cell_id], y_values)

  xy_array <- array(
    NA_real_,
    dim = c(length(x_values), length(y_values), n_time, length(fg_names)),
    dimnames = list(
      x = as.character(x_values),
      y = as.character(y_values),
      time_index = time_index,
      FG = fg_names
    )
  )
  # An array's values run time-fastest, then cell, matching these index vectors
  for (fg in seq_along(cell_density_arrays)) {
    xy_array[cbind(
      rep(x_position, each = n_time),
      rep(y_position, each = n_time),
      rep(seq_len(n_time), times = n_cell),
      fg
    )] <- as.vector(aperm(
      cell_density_arrays[[fg]],
      c("time_index", "cell_id")
    ))
  }

  xy_array
}

#' Compute total soil carbon per volume
#'
#' Sum carbon pools from soil variable arrays.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset. See examples.
#' @return Array of total soil carbon per volume.
#'
#' @export

get_total_soil_c_per_volume <- function(zarr_path) {
  # get the soil C variables
  input_vars <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = c(
      "soil_cnp_pool_lmwc",
      "soil_cnp_pool_maom",
      "soil_cnp_pool_necromass",
      "soil_cnp_pool_pom",
      "soil_c_pool_arbuscular_mycorrhiza",
      "soil_c_pool_bacteria",
      "soil_c_pool_ectomycorrhiza",
      "soil_c_pool_saprotrophic_fungi"
    )
  )

  # summation
  with(
    input_vars,
    soil_cnp_pool_lmwc[,, "C"] +
      soil_cnp_pool_maom[,, "C"] +
      soil_cnp_pool_necromass[,, "C"] +
      soil_cnp_pool_pom[,, "C"] +
      soil_c_pool_arbuscular_mycorrhiza +
      soil_c_pool_bacteria +
      soil_c_pool_ectomycorrhiza +
      soil_c_pool_saprotrophic_fungi
  )
}

#' Convert nutrient per volume to mass basis
#'
#' @param volume_basis_data Data in volume basis.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of soil nutrient per mass.

convert_volume_to_mass_basis <- function(volume_basis_data, config) {
  # retrieve bulk density from full configurations, but it won't be exported
  # unless the abiotic model is used. In the case of abiotic_simple, for
  # example, it will return NULL, so we overwrite it manually with a hard-coded
  # default value in VE; this is meant to be temporary and is subjected to
  # discussion
  bulk_density_soil <- config$abiotic$constants$bulk_density_soil
  if (is.null(bulk_density_soil)) {
    bulk_density_soil <- 1175.0
    data_name <- deparse(substitute(volume_basis_data))
    cli::cli_alert_warning(paste0(
      "Soil bulk density is not found in the scenario config file while ",
      "converting {.var {data_name}}. ",
      "Assigning VE default value {.val {bulk_density_soil}}."
    ))
  }

  # convert nutrient per volume to nutrient per mass
  volume_basis_data / bulk_density_soil
}

#' Convert nutrient per volume to area basis
#'
#' @param volume_basis_data Data in volume basis.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of soil nutrient per area.

convert_volume_to_area_basis <- function(volume_basis_data, config) {
  soil_layer_depth <- config$core$constants$microbial_simulation_depth
  volume_basis_data * soil_layer_depth
}


#' Calculate total soil carbon per mass
#'
#' Convert total soil carbon per volume to a mass basis.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil carbon per mass.
#' @export

get_total_soil_c_per_mass <- function(zarr_path, config) {
  total_soil_c_per_volume <- get_total_soil_c_per_volume(zarr_path)
  convert_volume_to_mass_basis(total_soil_c_per_volume, config)
}


#' Calculate total soil carbon per area
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil carbon per area.
#' @export

get_total_soil_c_per_area <- function(zarr_path, config) {
  total_soil_c_per_volume <- get_total_soil_c_per_volume(zarr_path)
  convert_volume_to_area_basis(total_soil_c_per_volume, config)
}


#' Calculate soil nitrogen and phosphorus in microbial pools
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return List of arrays of nitrogen and phosphorus in the microbial pools.

get_soil_np_pool_microbial <- function(zarr_path, config) {
  # get the soil C in the microbial pools
  soil_c_microbial <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = c(
      "soil_c_pool_bacteria",
      "soil_c_pool_arbuscular_mycorrhiza",
      "soil_c_pool_ectomycorrhiza",
      "soil_c_pool_saprotrophic_fungi"
    )
  )

  # get the microbial nutrient stoichiometry
  microbial_groups_path <- config$soil[["microbial_group_definition_path"]]
  if (is.null(microbial_groups_path)) {
    cli::cli_abort("Missing soil microbial_group_definition_path in config.")
  }
  stoich <- readr::read_csv(microbial_groups_path, show_col_types = FALSE) |>
    dplyr::mutate(name = paste0("soil_c_pool_", name))
  # make sure that the names of microbial groups match up
  c_n_ratio <- stoich$c_n_ratio[match(names(soil_c_microbial), stoich$name)]
  c_p_ratio <- stoich$c_p_ratio[match(names(soil_c_microbial), stoich$name)]

  # convert soil C to N and P, and rename arrays by their nutrient type
  soil_n_microbial <-
    purrr::map2(soil_c_microbial, c_n_ratio, \(x, y) {
      x / y
    })
  names(soil_n_microbial) <- stringr::str_replace(
    names(soil_n_microbial),
    "_c_",
    "_n_"
  )
  soil_p_microbial <-
    purrr::map2(soil_c_microbial, c_p_ratio, \(x, y) {
      x / y
    })
  names(soil_p_microbial) <- stringr::str_replace(
    names(soil_p_microbial),
    "_c_",
    "_p_"
  )

  # combine N and P outputs
  c(soil_n_microbial, soil_p_microbial)
}


#' Compute total soil nitrogen per volume
#'
#' Sum nitrogen pools from soil variable arrays.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil nitrogen per volume.
#' @export

get_total_soil_n_per_volume <- function(zarr_path, config) {
  # get the soil N variables
  input_vars <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = c(
      "soil_cnp_pool_lmwc",
      "soil_cnp_pool_maom",
      "soil_cnp_pool_necromass",
      "soil_cnp_pool_pom",
      "soil_n_pool_ammonium",
      "soil_n_pool_nitrate"
    )
  )

  # convert the microbial C to N
  soil_np_pool_microbial <- get_soil_np_pool_microbial(zarr_path, config)

  # summation
  with(
    input_vars,
    soil_cnp_pool_lmwc[,, "N"] +
      soil_cnp_pool_maom[,, "N"] +
      soil_cnp_pool_necromass[,, "N"] +
      soil_cnp_pool_pom[,, "N"] +
      soil_n_pool_ammonium +
      soil_n_pool_nitrate
  ) +
    with(
      soil_np_pool_microbial,
      soil_n_pool_arbuscular_mycorrhiza +
        soil_n_pool_bacteria +
        soil_n_pool_ectomycorrhiza +
        soil_n_pool_saprotrophic_fungi
    )
}

#' Calculate total soil nitrogen per mass
#'
#' Convert total soil nitrogen per volume to a mass basis.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil nitrogen per mass.
#' @export

get_total_soil_n_per_mass <- function(zarr_path, config) {
  total_soil_n_per_volume <- get_total_soil_n_per_volume(zarr_path, config)
  convert_volume_to_mass_basis(total_soil_n_per_volume, config)
}

#' Calculate total soil nitrogen per area
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil nitrogen per area.
#' @export

get_total_soil_n_per_area <- function(zarr_path, config) {
  total_soil_n_per_volume <- get_total_soil_n_per_volume(zarr_path, config)
  convert_volume_to_area_basis(total_soil_n_per_volume, config)
}

#' Compute total soil phosphorus per volume
#'
#' Sum phosphorus pools from soil variable arrays.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil phosphorus per volume.
#' @export

get_total_soil_p_per_volume <- function(zarr_path, config) {
  # get the soil P variables
  input_vars <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = c(
      "soil_cnp_pool_lmwc",
      "soil_cnp_pool_maom",
      "soil_cnp_pool_necromass",
      "soil_cnp_pool_pom",
      "soil_p_pool_labile",
      "soil_p_pool_primary",
      "soil_p_pool_secondary"
    )
  )

  # convert the microbial C to P
  soil_np_pool_microbial <- get_soil_np_pool_microbial(zarr_path, config)

  # summation
  with(
    input_vars,
    soil_cnp_pool_lmwc[,, "P"] +
      soil_cnp_pool_maom[,, "P"] +
      soil_cnp_pool_necromass[,, "P"] +
      soil_cnp_pool_pom[,, "P"] +
      soil_p_pool_labile +
      soil_p_pool_primary +
      soil_p_pool_secondary
  ) +
    with(
      soil_np_pool_microbial,
      soil_p_pool_arbuscular_mycorrhiza +
        soil_p_pool_bacteria +
        soil_p_pool_ectomycorrhiza +
        soil_p_pool_saprotrophic_fungi
    )
}

#' Calculate total soil phosphorus per mass
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil phosphorus per mass.
#' @export

get_total_soil_p_per_mass <- function(zarr_path, config) {
  total_soil_p_per_volume <- get_total_soil_p_per_volume(zarr_path, config)
  convert_volume_to_mass_basis(total_soil_p_per_volume, config)
}

#' Calculate total soil phosphorus per area
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of total soil phosphorus per area.
#' @export

get_total_soil_p_per_area <- function(zarr_path, config) {
  total_soil_p_per_volume <- get_total_soil_p_per_volume(zarr_path, config)
  convert_volume_to_area_basis(total_soil_p_per_volume, config)
}

#' Calculate soil ammonium pool per mass
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of soil ammonium pool per mass.
#' @export

get_soil_n_pool_ammonium_per_mass <- function(zarr_path, config) {
  soil_n_pool_ammonium_per_volume <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = "soil_n_pool_ammonium"
  )
  convert_volume_to_mass_basis(
    soil_n_pool_ammonium_per_volume$soil_n_pool_ammonium,
    config
  )
}

#' Calculate soil nitrate pool per mass
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of soil nitrate pool per mass.
#' @export

get_soil_n_pool_nitrate_per_mass <- function(zarr_path, config) {
  soil_n_pool_nitrate_per_volume <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = "soil_n_pool_nitrate"
  )
  convert_volume_to_mass_basis(
    soil_n_pool_nitrate_per_volume$soil_n_pool_nitrate,
    config
  )
}


#' Calculate soil labile phosphorus pool per mass
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of soil labile phosphorus pool per mass.
#' @export

get_soil_p_pool_labile_per_mass <- function(zarr_path, config) {
  soil_p_pool_labile <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = "soil_p_pool_labile"
  )
  convert_volume_to_mass_basis(
    soil_p_pool_labile$soil_p_pool_labile,
    config
  )
}

#' Calculate inorganic soil nitrogen per volume
#'
#' Sum the ammonium and nitrate pools on a volume basis.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of inorganic soil nitrogen per volume.
#' @export

get_soil_n_pool_inorganic_per_volume <- function(zarr_path, config) {
  soil_n_pool_inorganic_per_volume <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = c("soil_n_pool_nitrate", "soil_n_pool_ammonium")
  )
  with(
    soil_n_pool_inorganic_per_volume,
    soil_n_pool_nitrate + soil_n_pool_ammonium
  )
}

#' Calculate inorganic soil nitrogen per area
#'
#' Convert inorganic soil nitrogen per volume to an area basis.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @param config A list of VE configuration read from the exported full
#' configuration TOML file.
#' @return Array of inorganic soil nitrogen per area.
#' @export

get_soil_n_pool_inorganic_per_area <- function(zarr_path, config) {
  soil_n_pool_inorganic_per_volume <-
    get_soil_n_pool_inorganic_per_volume(
      zarr_path,
      config
    )
  convert_volume_to_area_basis(soil_n_pool_inorganic_per_volume, config)
}

#' Calculate soil respiration in CO2 molar basis
#'
#' Convert soil respiration from kg{C} m-2 day-1 to mol{CO2} m-2 day-1.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' configuration TOML file. Unused; kept for a consistent interface.
#' @return Array of soil respiration in mol CO2 m-2 day-1.
#' @export

get_soil_respiration_CO2_molar <- function(zarr_path) {
  soil_respiration <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = "soil_respiration"
  )
  # 1 mol CO2 per mol C; molar mass of C is 12.011 g/mol
  soil_respiration$soil_respiration * 1000 / 12.011
}


#' Calculate soil respiration in CO2 mass basis
#'
#' Convert soil respiration from kg{C} m-2 day-1 to kg{CO2} m-2 day-1.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @return Array of soil respiration in kg CO2 m-2 day-1.
#' @export

get_soil_respiration_CO2_mass <- function(zarr_path) {
  soil_respiration <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = "soil_respiration"
  )
  # Molar masses: CO2 = 44.009 g/mol, C = 12.011 g/mol
  soil_respiration$soil_respiration * 44.009 / 12.011
}


#' Calculate soil nitrous oxide emission in N2O mass basis
#'
#' Convert soil nitrous oxide emission from kg{N} m-2 day-1 to
#' kg{N2O} m-2 day-1.
#'
#' @param zarr_path Path to a Virtual Ecosystem Zarr output dataset.
#' @return Array of soil nitrous oxide emission in kg N2O m-2 day-1.
#' @export

get_soil_nitrous_oxide_emission_N2O_mass <- function(zarr_path) {
  soil_n2o <- get_data_variables(
    zarr_path,
    group = "outputs",
    variables = "soil_nitrous_oxide_emission"
  )
  # Molar masses: N2O = 44.013 g/mol (2 N), N = 14.007 g/mol
  soil_n2o$soil_nitrous_oxide_emission * 44.013 / (2 * 14.007)
}


#' Calculate productivity from VE realised tissue biomass outputs
#'
#' A named realised tissue biomass per individual is multiplied by cohort
#' individuals, aggregated to cell-level biomass, and converted to an annual
#' area-normalised productivity rate between consecutive simulation timesteps.
#' This rate is returned for every cell and timestep (`output_variable`),
#' alongside a single pooled mean and standard deviation of that rate across
#' all cells and timesteps within the requested `start_date`-`end_date`
#' period, matching the spatial and temporal extent of a validation estimate
#' (e.g. one Maliau-wide annual rate for a given period).
#'
#' The earliest regular timestep for each cell has no preceding regular
#' timestep to calculate a rate from, so its `output_variable` value is `NA`.
#' Initialisation rows are excluded from this calculation.
#'
#' `start_date` and `end_date` are matched by month. Both boundary months must
#' be present in the available interval dates, and only intervals fully within
#' that month range are pooled for the summary mean and standard deviation. If
#' both are `NULL` (the default), the entire simulation period is pooled.
#'
#' @param plants_cohort_data A data frame of VE `plants_cohort_data.csv`
#'   output containing the required columns.
#' @param input_variable Name of the per-individual realised tissue biomass
#'   column. Values must be in kg C, kg N, or kg P.
#' @param output_variable Name for the calculated productivity column.
#' @param cell_area_ha Area represented by each cell in hectares. This must be
#'   supplied explicitly.
#' @param update_interval_in_days The duration of each timestep in days.
#' @param start_date Start of the period to pool the summary mean over.
#'   Matched by month. If `NULL` (default), pooling starts at the earliest
#'   interval with a valid rate.
#' @param end_date End of the period to pool the summary mean over. Matched by
#'   month. If `NULL` (default), pooling ends at the latest available output.
#'
#' @returns A data frame with one row per cell and timestep, containing the
#'   annual area-normalised productivity rate for that interval
#'   (`output_variable`, `NA` for `time_index = 0`), plus columns for the
#'   mean and standard deviation of that rate pooled across all cells and
#'   timesteps within the requested period, and a `selected_period` label.
#'   These three columns are `NA` for timesteps outside the requested period,
#'   so it is clear which timesteps were pooled to calculate them. `units` is
#'   populated for every row. The standard deviation describes variability
#'   across cells and intervals, not prediction uncertainty.
#'
#' @export

calculate_ve_realised_tissue_productivity <- function(
  plants_cohort_data,
  input_variable,
  output_variable,
  cell_area_ha,
  update_interval_in_days,
  start_date = NULL,
  end_date = NULL
) {
  # These columns identify the cohort biomass, individuals, state marker, and
  # timesteps needed to calculate the annual area-normalised change.
  required_columns <- c(
    "cell_id",
    "time",
    "time_index",
    "n_individuals",
    "whole_crown_gpp",
    input_variable
  )

  missing_columns <- setdiff(required_columns, names(plants_cohort_data))
  if (length(missing_columns) > 0) {
    cli::cli_abort(
      "Missing required columns: {.val {missing_columns}}"
    )
  }

  if (
    !is.numeric(cell_area_ha) ||
      length(cell_area_ha) != 1 ||
      !is.finite(cell_area_ha) ||
      cell_area_ha <= 0
  ) {
    cli::cli_abort("cell_area_ha must be one positive finite number.")
  }

  if (
    !is.numeric(update_interval_in_days) ||
      length(update_interval_in_days) != 1 ||
      !is.finite(update_interval_in_days) ||
      update_interval_in_days <= 0
  ) {
    cli::cli_abort(
      "update_interval_in_days must be one positive finite number."
    )
  }

  if (xor(is.null(start_date), is.null(end_date))) {
    cli::cli_abort("start_date and end_date must be supplied together.")
  }

  if (!is.null(start_date)) {
    start_date <- as.Date(start_date)
    end_date <- as.Date(end_date)
    if (
      length(start_date) != 1 ||
        length(end_date) != 1 ||
        is.na(start_date) ||
        is.na(end_date) ||
        start_date > end_date
    ) {
      cli::cli_abort(
        "start_date and end_date must each be one valid ordered date in
        {.val YYYY-MM-DD} format (the day is required to parse the date, but
        is otherwise ignored, since matching is done by month)."
      )
    }
  }

  tissue_element <- toupper(sub(
    ".*_([cCpPnN])_biomass$",
    "\\1",
    input_variable
  ))
  if (!tissue_element %in% c("C", "N", "P")) {
    cli::cli_abort(
      "input_variable must identify a C, N, or P biomass column."
    )
  }
  output_units <- paste0("Mg ", tissue_element, " ha-1 year-1")

  # Convert the source columns to the types used by the calculation.
  cohort_data <- data.frame(
    cell_id = plants_cohort_data$cell_id,
    time = as.Date(plants_cohort_data$time),
    time_index = as.numeric(plants_cohort_data$time_index),
    n_individuals = as.numeric(plants_cohort_data$n_individuals),
    tissue_biomass = as.numeric(plants_cohort_data[[input_variable]]),
    stringsAsFactors = FALSE
  )

  if (anyNA(cohort_data$time)) {
    cli::cli_abort(
      "The time column contains values that cannot be parsed as dates."
    )
  }

  # Some input rows are duplicates without a computed whole_crown_gpp; these
  # are excluded so they are not double-counted in the cell-level aggregate.
  regular_rows <- !is.na(plants_cohort_data$whole_crown_gpp)
  if (!any(regular_rows)) {
    cli::cli_abort(
      "No regular output rows with computed whole_crown_gpp were found."
    )
  }

  # Convert per-individual tissue biomass to cohort-level biomass.
  cohort_data$tissue_biomass_kg <-
    cohort_data$tissue_biomass * cohort_data$n_individuals

  # Aggregate cohorts to cell-level model states.
  cell_tissue_biomass <- aggregate(
    tissue_biomass_kg ~ cell_id + time + time_index,
    data = cohort_data[regular_rows, , drop = FALSE],
    FUN = sum,
    na.rm = TRUE
  )

  # Calculate interval productivity as the simple change since the previous
  # timestep, using plain sequential differences so each step can be
  # verified by inspection. The first timestep (time_index = 0) has no prior
  # state, so its rate is NA.

  # Ensure the data are ordered and columns are numeric
  cell_tissue_biomass$tissue_biomass_kg <- as.numeric(
    cell_tissue_biomass$tissue_biomass_kg
  )

  cell_data <- split(cell_tissue_biomass, cell_tissue_biomass$cell_id)
  cell_tissue_biomass <- lapply(cell_data, function(cell_data) {
    cell_data <- cell_data[order(cell_data$time), , drop = FALSE]
    if (nrow(cell_data) < 2) {
      cli::cli_abort(
        "At least two regular timesteps are required to calculate productivity."
      )
    }
    cell_data$interval_start_time <- c(
      NA,
      head(cell_data$time, -1)
    )
    interval_years <- as.numeric(update_interval_in_days / 365.25)
    biomass_change_kg <- as.numeric(c(NA, diff(cell_data$tissue_biomass_kg)))
    cell_data[[output_variable]] <- as.numeric(
      biomass_change_kg / 1000 / interval_years / cell_area_ha
    )

    return(cell_data)
  })
  cell_tissue_biomass <- do.call(rbind, cell_tissue_biomass)

  # Pool the interval rate across all cells and timesteps within the
  # requested period, matched by month, into a single summary comparable to
  # the validation data's spatial and temporal extent.

  # Ensure time columns are explicitly Date objects before formatting
  cell_tissue_biomass$time <- as.Date(
    cell_tissue_biomass$time,
    origin = "1970-01-01"
  )
  cell_tissue_biomass$interval_start_time <- as.Date(
    cell_tissue_biomass$interval_start_time,
    origin = "1970-01-01"
  )

  combined_times <- unique(c(
    cell_tissue_biomass$interval_start_time,
    cell_tissue_biomass$time
  ))

  available_months <- format(
    combined_times[!is.na(combined_times)],
    "%Y-%m"
  )
  available_months <- available_months[!is.na(available_months)]

  if (is.null(start_date)) {
    start_month <- min(available_months)
    end_month <- max(available_months)
  } else {
    start_month <- format(as.Date(start_date), "%Y-%m")
    end_month <- format(as.Date(end_date), "%Y-%m")
    if (
      !start_month %in% available_months || !end_month %in% available_months
    ) {
      cli::cli_abort(
        "The requested start_date or end_date is outside the available output months."
      )
    }
  }

  period_rows <-
    !is.na(cell_tissue_biomass$interval_start_time) &
    format(cell_tissue_biomass$interval_start_time, "%Y-%m") >= start_month &
    format(cell_tissue_biomass$time, "%Y-%m") <= end_month

  if (!any(period_rows)) {
    cli::cli_abort("No output intervals fall within the requested period.")
  }

  period_values <- as.numeric(cell_tissue_biomass[[output_variable]][
    period_rows
  ])

  result <- cell_tissue_biomass[,
    c("cell_id", "time", "time_index", output_variable),
    drop = FALSE
  ]

  # Force types
  result$cell_id <- as.integer(result$cell_id)
  result[[output_variable]] <- as.numeric(result[[output_variable]])

  # Mark the mean/sd as NA outside the requested period so it is clear which
  # timesteps were pooled to calculate them.
  period_mean <- as.numeric(mean(period_values, na.rm = TRUE))
  period_sd <- if (sum(!is.na(period_values)) > 1) {
    as.numeric(stats::sd(period_values, na.rm = TRUE))
  } else {
    NA_real_
  }

  result[[paste0(output_variable, "_mean")]] <- as.numeric(NA_real_)
  result[[paste0(output_variable, "_mean")]][period_rows] <- period_mean

  result[[paste0(output_variable, "_sd")]] <- as.numeric(NA_real_)
  result[[paste0(output_variable, "_sd")]][period_rows] <- period_sd

  result$selected_period <- as.character(NA_character_)
  result$selected_period[period_rows] <- as.character(paste(
    start_month,
    end_month,
    sep = " to "
  ))
  result$units <- as.character(output_units)

  # Ensure it is a standard data frame and drop any attributes
  result <- as.data.frame(result)

  return(result)
}

#' Standardise VE cohort carbon output
#'
#' Per-individual carbon masses are multiplied by cohort abundance, summed
#' within each cell and timestep, then normalised by cell area and annualised
#' using the timestep duration to give Mg C ha-1 year-1.
#' Rows with NA value for whole_crown_gpp are excluded since these are
#' initialisation rows.
#'
#' @param plants_cohort_data A data frame containing cell_id, time,
#'   time_index, n_individuals, whole_crown_gpp, and the input variable(s).
#' @param input_variable Name of the per-individual carbon mass column,
#'   representing the per-individual carbon mass per timestep.
#' @param output_variable Name for the standardised output column.
#' @param input_mass_unit Mass unit of the input carbon values: "g" or "kg".
#' @param cell_area_ha Area represented by each cell in hectares.
#' @param update_interval_in_days Duration of each timestep in days.
#' @param start_date Start of the summary period, as a date. Both dates
#'   must be supplied together, or both NULL for the entire output period.
#' @param end_date End of the summary period. Selection uses the recorded
#'   timestep's month, including both boundary months. Both boundary months
#'   must be present in the regular output.
#'
#' @returns A data frame with one row per cell and timestep, containing
#'   cell_id, time, time_index, the standardised carbon mass, and units. The
#'   <output_variable>_mean and <output_variable>_sd columns contain the
#'   mean and sample standard deviation pooled across all cell-timestep
#'   values in the selected period. These and selected_period are NA
#'   outside that period. A valid first timestep is retained; SD is NA
#'   when the period contains only one value.
#'
#' @export
standardise_ve_cohort_carbon_output <- function(
  plants_cohort_data,
  input_variable,
  output_variable,
  input_mass_unit,
  cell_area_ha,
  update_interval_in_days,
  start_date = NULL,
  end_date = NULL
) {
  required_columns <- c(
    "cell_id",
    "time",
    "time_index",
    "n_individuals",
    "whole_crown_gpp",
    input_variable
  )
  missing_columns <- setdiff(required_columns, names(plants_cohort_data))
  if (length(missing_columns) > 0) {
    cli::cli_abort("Missing required columns: {.val {missing_columns}}")
  }

  if (
    length(input_mass_unit) != 1 ||
      is.na(input_mass_unit) ||
      !input_mass_unit %in% c("g", "kg")
  ) {
    cli::cli_abort('input_mass_unit must be "g" or "kg".')
  }
  if (
    !is.numeric(cell_area_ha) ||
      length(cell_area_ha) != 1 ||
      !is.finite(cell_area_ha) ||
      cell_area_ha <= 0
  ) {
    cli::cli_abort("cell_area_ha must be one positive finite number.")
  }
  if (
    !is.numeric(update_interval_in_days) ||
      length(update_interval_in_days) != 1 ||
      !is.finite(update_interval_in_days) ||
      update_interval_in_days <= 0
  ) {
    cli::cli_abort(
      "update_interval_in_days must be one positive finite number."
    )
  }
  if (xor(is.null(start_date), is.null(end_date))) {
    cli::cli_abort("start_date and end_date must be supplied together.")
  }
  if (!is.null(start_date)) {
    start_date <- as.Date(start_date)
    end_date <- as.Date(end_date)
    if (
      length(start_date) != 1 ||
        length(end_date) != 1 ||
        is.na(start_date) ||
        is.na(end_date) ||
        start_date > end_date
    ) {
      cli::cli_abort(
        "start_date and end_date must each be one valid ordered date."
      )
    }
  }

  regular_rows <- !is.na(plants_cohort_data$whole_crown_gpp)
  if (!any(regular_rows)) {
    cli::cli_abort(
      "No regular output rows with computed whole_crown_gpp were found."
    )
  }
  cohort_data <- as.data.frame(plants_cohort_data)[
    regular_rows,
    required_columns,
    drop = FALSE
  ]
  cohort_data$time <- as.Date(cohort_data$time)
  if (
    anyNA(cohort_data$cell_id) ||
      anyNA(cohort_data$time) ||
      anyNA(cohort_data$time_index)
  ) {
    cli::cli_abort("Cell and timestep identifiers must not be missing.")
  }
  if (
    !is.numeric(cohort_data[[input_variable]]) ||
      any(!is.finite(cohort_data[[input_variable]])) ||
      !is.numeric(cohort_data$n_individuals) ||
      any(!is.finite(cohort_data$n_individuals)) ||
      any(cohort_data$n_individuals < 0)
  ) {
    cli::cli_abort(
      "Carbon values and abundances must be finite numbers;
      abundances must be non-negative."
    )
  }

  cohort_data$cohort_carbon_mass <- cohort_data[[input_variable]] *
    cohort_data$n_individuals
  result <- aggregate(
    cohort_carbon_mass ~ cell_id + time + time_index,
    data = cohort_data,
    FUN = sum
  )
  result <- result[order(result$cell_id, result$time), , drop = FALSE]
  mass_per_mg <- if (input_mass_unit == "g") 1e6 else 1e3
  result[[output_variable]] <- result$cohort_carbon_mass /
    mass_per_mg /
    cell_area_ha *
    (365.25 / update_interval_in_days)
  result$cohort_carbon_mass <- NULL

  output_months <- format(result$time, "%Y-%m")
  if (is.null(start_date)) {
    start_month <- min(output_months)
    end_month <- max(output_months)
  } else {
    start_month <- format(start_date, "%Y-%m")
    end_month <- format(end_date, "%Y-%m")
    if (!start_month %in% output_months || !end_month %in% output_months) {
      cli::cli_abort(
        "The requested start_date or end_date is outside the available output months."
      )
    }
  }
  period_rows <- output_months >= start_month & output_months <= end_month
  period_values <- result[[output_variable]][period_rows]
  result[[paste0(output_variable, "_mean")]] <- NA_real_
  result[[paste0(output_variable, "_mean")]][period_rows] <- mean(period_values)
  result[[paste0(output_variable, "_sd")]] <- NA_real_
  result[[paste0(output_variable, "_sd")]][period_rows] <-
    stats::sd(period_values)
  result$selected_period <- NA_character_
  result$selected_period[period_rows] <- paste(
    start_month,
    end_month,
    sep = " to "
  )
  result$units <- "Mg C ha-1 year-1"
  rownames(result) <- NULL
  return(result)
}
