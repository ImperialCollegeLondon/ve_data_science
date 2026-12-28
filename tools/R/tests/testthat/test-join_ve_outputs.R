#| ---
#| title: Tests for joining Virtual Ecosystem outputs to observations
#|
#| description: |
#|     Unit tests for temporal and spatial matching in
#|     join_ve_outputs_per_row(). Verifies that observations are matched to VE
#|     outputs by time and location, including per-cell animal density, and
#|     that matched values are aggregated over the observation window.
#|
#| virtual_ecosystem_module: All
#|
#| author:
#|   - Hao Ran Lai
#|   - Nicholas Wei Cheng Tan
#|
#| status: final
#|
#| package_dependencies:
#|     - testthat
#|     - dplyr
#|     - lubridate
#| ---

test_that("join_ve_outputs_per_row matches point observation to nearest timestamp", {
  # Simulate VE data with two output timesteps
  ve_data <- tibble::tibble(
    var_canonical = c("soil_carbon", "soil_carbon"),
    date = as.POSIXct(c("2016-09-01", "2016-10-01"), tz = "UTC"),
    lat_min = c(4.0, 4.0),
    lat_max = c(5.0, 5.0),
    lon_min = c(117.0, 117.0),
    lon_max = c(118.0, 118.0),
    value = c(100, 110)
  )

  # Point observation on 2016-09-15 (closer to 2016-09-01 than 2016-10-01)
  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15 12:00:00", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 4.5,
    longitude = 117.5,
    spatiotemporal_join_class = "spatial_within_temporal_within"
  )

  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 100))
  expect_equal(result["value_VE_q05"], c(value_VE_q05 = 100))
  expect_equal(result["value_VE_q95"], c(value_VE_q95 = 100))
  expect_equal(result["value_VE_med_neg1"], c(value_VE_med_neg1 = 100))
  expect_equal(result["value_VE_mean"], c(value_VE_mean = 100))
})

test_that("join_ve_outputs_per_row computes value_VE_med_neg1 as the beta = -1 median", {
  # beta_median() with beta = -1 weights values by 1 / value, so smaller
  # values get relatively more weight than in the ordinary median.
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = 4.0,
    lat_max = 5.0,
    lon_min = 117.0,
    lon_max = 118.0,
    value = c(1, 2, 10, 20, 100)
  )

  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-01", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 4.5,
    longitude = 117.5,
    spatiotemporal_join_class = "spatial_within_temporal_within"
  )

  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 10))
  expect_equal(result["value_VE_med_neg1"], c(value_VE_med_neg1 = 1))
  expect_equal(
    result["value_VE_mean"],
    c(value_VE_mean = mean(c(1, 2, 10, 20, 100)))
  )
})

test_that("join_ve_outputs warns about unavailable beta-medians once", {
  join_env <- new.env(parent = globalenv())
  source(here::here("tools/R/R/valdb_join_ve.R"), local = join_env)
  join_env$read_scenario_definition <- function(...) {
    list(
      grid_res = 100,
      start_date = as.Date("2016-09-01"),
      spatial_bounds = c(-1, -1, 1, 1),
      temporal_bounds = as.Date(c("2016-08-31", "2016-09-10"))
    )
  }
  join_env$get_data_variables <- function(zarr_path, group, variables) {
    if ("x" %in% variables) {
      return(list(
        x = array(500000, dim = 1, dimnames = list(cell_id = "1")),
        y = array(500000, dim = 1, dimnames = list(cell_id = "1"))
      ))
    }
    list(
      timestamp = array(
        c(0, 1),
        dim = 2,
        dimnames = list(time_index = c("0", "1"))
      )
    )
  }
  join_env$get_derived_variables <- function(...) {
    list(
      soil_carbon = array(
        c(0, 1),
        dim = c(2, 1),
        dimnames = list(time_index = c("0", "1"), cell_id = "1")
      )
    )
  }
  local_mocked_bindings(
    zarr_open = function(...) {
      list(get_item = function(...) {
        list(get_store = function() list(listdir = function(...) character()))
      })
    },
    .package = "pizzarr"
  )

  db <- tibble::tibble(
    var_canonical = c("soil_carbon", "soil_carbon", "soil_carbon", "missing"),
    time_start = as.POSIXct(
      c("2016-09-01", "2016-09-01", "2016-09-02", "2016-09-01"),
      tz = "UTC"
    ),
    time_end = as.POSIXct(
      c("2016-09-02", "2016-09-02", NA, NA),
      tz = "UTC"
    ),
    latitude = 10,
    longitude = 10
  )

  expect_warning(
    result <- join_env$join_ve_outputs(db, "unused", "unused"),
    "2 matched rows without a beta-median prediction"
  )
  expect_equal(result$value_VE_med_neg1, c(NA_real_, NA_real_, 1, NA_real_))
  expect_equal(result$value_VE_q50, c(0.5, 0.5, 1, NA_real_))
  expect_identical(
    names(result),
    c(
      names(db),
      "latitude_min",
      "latitude_max",
      "longitude_min",
      "longitude_max",
      "spatial_join_class",
      "temporal_join_class",
      "spatiotemporal_join_class",
      "value_VE_q05",
      "value_VE_q50",
      "value_VE_q95",
      "value_VE_med_neg1",
      "value_VE_mean",
      "value_VE_n"
    )
  )
  expect_equal(result$value_VE_n, c(2L, 2L, 1L, 0L))
  expect_identical(typeof(result$value_VE_n), "integer")

  parquet_path <- tempfile(fileext = ".parquet")
  on.exit(unlink(parquet_path), add = TRUE)
  arrow::write_parquet(result, parquet_path)
  parquet_result <- arrow::read_parquet(parquet_path)
  expect_identical(names(parquet_result), names(result))
  expect_identical(parquet_result$value_VE_n, result$value_VE_n)
  expect_identical(typeof(parquet_result$value_VE_n), "integer")

  expect_warning(
    join_env$join_ve_outputs(db[1, ], "unused", "unused"),
    "1 matched row without a beta-median prediction"
  )
  expect_no_warning(join_env$join_ve_outputs(db[3:4, ], "unused", "unused"))
  expect_true(is.na(join_env$beta_median(c(-1, 1), beta = -1)))
})

test_that("join_ve_outputs_per_row matches interval to nearest start and end timestamps", {
  # Simulate VE data with monthly outputs
  ve_data <- tibble::tibble(
    var_canonical = c("soil_carbon", "soil_carbon", "soil_carbon"),
    date = as.POSIXct(c("2016-08-01", "2016-09-01", "2016-10-01"), tz = "UTC"),
    lat_min = c(4.0, 4.0, 4.0),
    lat_max = c(5.0, 5.0, 5.0),
    lon_min = c(117.0, 117.0, 117.0),
    lon_max = c(118.0, 118.0, 118.0),
    value = c(90, 100, 110)
  )

  # Interval observation from 2016-09-10 to 2016-09-25
  # start (2016-09-10) is closest to 2016-09-01
  # end (2016-09-25) is closest to 2016-10-01
  # So aggregate over [2016-09-01, 2016-10-01], which is values 100 and 110
  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-10", tz = "UTC"),
    time_end = as.POSIXct("2016-09-25", tz = "UTC"),
    latitude = 4.5,
    longitude = 117.5,
    spatiotemporal_join_class = "spatial_within_temporal_within"
  )

  # Quantiles should be computed from [100, 110]
  expect_equal(result["value_VE_q05"], c(value_VE_q05 = 100), tolerance = 1)
  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 105), tolerance = 1)
  expect_equal(result["value_VE_q95"], c(value_VE_q95 = 110), tolerance = 1)
})

test_that("join_ve_outputs_per_row respects spatial bounds for spatial_within", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = c(4.0),
    lat_max = c(5.0),
    lon_min = c(117.0),
    lon_max = c(118.0),
    value = 100
  )

  # Observation outside spatial bounds
  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 3.5, # outside [4.0, 5.0]
    longitude = 117.5,
    spatiotemporal_join_class = "spatial_within_temporal_within"
  )

  expect_true(all(is.na(result[names(result) != "value_VE_n"])))
  expect_equal(result["value_VE_n"], c(value_VE_n = 0))
})

test_that("join_ve_outputs_per_row ignores spatial bounds for spatial_outside", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = c(4.0),
    lat_max = c(5.0),
    lon_min = c(117.0),
    lon_max = c(118.0),
    value = 100
  )

  # Observation outside spatial bounds, but spatial_outside class ignores them
  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 3.5, # outside [4.0, 5.0]
    longitude = 117.5,
    spatiotemporal_join_class = "spatial_outside_temporal_within"
  )

  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 100))
})

test_that("join_ve_outputs_per_row matches landscape density without coordinates", {
  ve_data <- tibble::tibble(
    var_canonical = "density_carnivorous_aquatic_mammal_L5",
    spatial_scope = "landscape",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    value = 100
  )

  result <-
    join_ve_outputs_per_row(
      ve_data = ve_data,
      var_canonical = "density_carnivorous_aquatic_mammal_L5",
      time_start = as.POSIXct("2016-09-15", tz = "UTC"),
      time_end = as.POSIXct(NA, tz = "UTC"),
      latitude = NA_real_,
      longitude = NA_real_,
      spatiotemporal_join_class = "spatial_within_temporal_within"
    )

  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 100))
})

test_that("join_ve_outputs_per_row filters cell density to the observation cell", {
  cell_density <- build_fg_density_arrays(
    data.frame(
      functional_group = "termites",
      time_index = c(0L, 0L),
      cell_id = c(0L, 1L),
      population_density = c(10, 20)
    ),
    density_scope = "cell",
    time_index = 0:1,
    cell_id = 0:1
  )
  ve_data <-
    reshape2::melt(cell_density$cell_density_termites_L5) |>
    dplyr::mutate(
      var_canonical = "cell_density_termites_L5",
      date = as.POSIXct("2016-09-01", tz = "UTC") + time_index * 86400 * 30,
      lat_min = cell_id * 0.1,
      lat_max = cell_id * 0.1 + 0.1,
      lon_min = 117,
      lon_max = 117.1
    )

  match_cell <- function(latitude, date) {
    join_ve_outputs_per_row(
      ve_data = ve_data,
      var_canonical = "cell_density_termites_L5",
      time_start = as.POSIXct(date, tz = "UTC"),
      time_end = as.POSIXct(NA, tz = "UTC"),
      latitude = latitude,
      longitude = 117.05,
      spatiotemporal_join_class = "spatial_within_temporal_within"
    )
  }

  expect_equal(
    match_cell(0.15, "2016-09-01")["value_VE_q50"],
    c(value_VE_q50 = 20)
  )
  # an absent time step reads as zero density rather than a neighbouring step
  expect_equal(
    match_cell(0.15, "2016-10-01")["value_VE_q50"],
    c(value_VE_q50 = 0)
  )
})

test_that("join_ve_outputs_per_row returns NA for unimplemented spatiotemporal classes", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = c(4.0),
    lat_max = c(5.0),
    lon_min = c(117.0),
    lon_max = c(118.0),
    value = 100
  )

  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 4.5,
    longitude = 117.5,
    spatiotemporal_join_class = "spatial_within_temporal_outside"
  )

  expect_true(all(is.na(result[names(result) != "value_VE_n"])))
  expect_equal(result["value_VE_n"], c(value_VE_n = 0))
})

test_that("join_ve_outputs_per_row aggregates cells overlapping a bounding box", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = c(4.0, 4.0, 4.0),
    lat_max = c(5.0, 5.0, 5.0),
    lon_min = c(117.0, 118.0, 119.0),
    lon_max = c(118.0, 119.0, 120.0),
    value = c(100, 200, 300)
  )

  # Box spans the first two cells only
  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 4.5,
    longitude = 118.0,
    spatiotemporal_join_class = "spatial_partial_temporal_within",
    latitude_min = 4.2,
    latitude_max = 4.8,
    longitude_min = 117.5,
    longitude_max = 118.5
  )

  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 150))
  expect_equal(result["value_VE_n"], c(value_VE_n = 2))
})

test_that("classify_spatial_bounds separates missing from outside", {
  bounds <- c(117, 4, 118, 5)
  expect_equal(
    classify_spatial_bounds(
      latitude_min = c(4.5, 4.5, 6, NA),
      latitude_max = c(4.5, 4.6, 7, NA),
      longitude_min = c(117.5, 117.9, 117.5, NA),
      longitude_max = c(117.5, 118.5, 117.5, NA),
      bounds_spatial = bounds
    ),
    c("within", "partial", "outside", "missing")
  )
})

test_that("missing coordinates never produce VE quantiles", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = 4,
    lat_max = 5,
    lon_min = 117,
    lon_max = 118,
    value = 100
  )
  points <- fill_point_extent(tibble::tibble(
    latitude = c(NA_real_, 4.5),
    longitude = c(NA_real_, NA_real_)
  ))
  classes <- classify_spatial_bounds(
    points$latitude_min,
    points$latitude_max,
    points$longitude_min,
    points$longitude_max,
    c(117, 4, 118, 5)
  )
  expect_equal(classes, c("missing", "missing"))

  for (temporal in c("within", "partial", "outside", "NA")) {
    result <- join_ve_outputs_per_row(
      ve_data = ve_data,
      var_canonical = "soil_carbon",
      time_start = as.POSIXct("2016-09-15", tz = "UTC"),
      time_end = as.POSIXct(NA, tz = "UTC"),
      latitude = NA_real_,
      longitude = NA_real_,
      spatiotemporal_join_class = paste0("spatial_missing_temporal_", temporal)
    )
    expect_true(all(is.na(result[names(result) != "value_VE_n"])))
    expect_equal(result["value_VE_n"], c(value_VE_n = 0))
  }

  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct(NA, tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = NA_real_,
    longitude = NA_real_,
    spatiotemporal_join_class = "spatial_missing_temporal_NA"
  )
  expect_true(all(is.na(result[names(result) != "value_VE_n"])))
  expect_equal(result["value_VE_n"], c(value_VE_n = 0))
})

test_that("a complete bounding box does not need a point coordinate", {
  expect_equal(
    classify_spatial_bounds(4.2, 4.8, 117.2, 117.8, c(117, 4, 118, 5)),
    "within"
  )
  result <- join_ve_outputs_per_row(
    ve_data = tibble::tibble(
      var_canonical = "soil_carbon",
      date = as.POSIXct("2016-09-01", tz = "UTC"),
      lat_min = 4,
      lat_max = 5,
      lon_min = 117,
      lon_max = 118,
      value = 100
    ),
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = NA_real_,
    longitude = NA_real_,
    spatiotemporal_join_class = "spatial_within_temporal_within",
    latitude_min = 4.2,
    latitude_max = 4.8,
    longitude_min = 117.2,
    longitude_max = 117.8
  )
  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 100))
})

test_that("join_ve_outputs_per_row aggregates cells overlapping a bounding box", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = c(4.0, 4.0, 4.0),
    lat_max = c(5.0, 5.0, 5.0),
    lon_min = c(117.0, 118.0, 119.0),
    lon_max = c(118.0, 119.0, 120.0),
    value = c(100, 200, 300)
  )

  # Box spans the first two cells only
  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = 4.5,
    longitude = 118.0,
    spatiotemporal_join_class = "spatial_partial_temporal_within",
    latitude_min = 4.2,
    latitude_max = 4.8,
    longitude_min = 117.5,
    longitude_max = 118.5
  )

  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 150))
})

test_that("classify_spatial_bounds separates missing from outside", {
  bounds <- c(117, 4, 118, 5)
  expect_equal(
    classify_spatial_bounds(
      latitude_min = c(4.5, 4.5, 6, NA),
      latitude_max = c(4.5, 4.6, 7, NA),
      longitude_min = c(117.5, 117.9, 117.5, NA),
      longitude_max = c(117.5, 118.5, 117.5, NA),
      bounds_spatial = bounds
    ),
    c("within", "partial", "outside", "missing")
  )
})

test_that("missing coordinates never produce VE quantiles", {
  ve_data <- tibble::tibble(
    var_canonical = "soil_carbon",
    date = as.POSIXct("2016-09-01", tz = "UTC"),
    lat_min = 4,
    lat_max = 5,
    lon_min = 117,
    lon_max = 118,
    value = 100
  )
  points <- fill_point_extent(tibble::tibble(
    latitude = c(NA_real_, 4.5),
    longitude = c(NA_real_, NA_real_)
  ))
  classes <- classify_spatial_bounds(
    points$latitude_min,
    points$latitude_max,
    points$longitude_min,
    points$longitude_max,
    c(117, 4, 118, 5)
  )
  expect_equal(classes, c("missing", "missing"))

  for (temporal in c("within", "partial", "outside", "NA")) {
    result <- join_ve_outputs_per_row(
      ve_data = ve_data,
      var_canonical = "soil_carbon",
      time_start = as.POSIXct("2016-09-15", tz = "UTC"),
      time_end = as.POSIXct(NA, tz = "UTC"),
      latitude = NA_real_,
      longitude = NA_real_,
      spatiotemporal_join_class = paste0("spatial_missing_temporal_", temporal)
    )
    expect_true(all(is.na(result[names(result) != "value_VE_n"])))
    expect_equal(result[["value_VE_n"]], 0L)
  }

  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_carbon",
    time_start = as.POSIXct(NA, tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = NA_real_,
    longitude = NA_real_,
    spatiotemporal_join_class = "spatial_missing_temporal_NA"
  )
  expect_true(all(is.na(result[names(result) != "value_VE_n"])))
  expect_equal(result[["value_VE_n"]], 0L)
})

test_that("a complete bounding box does not need a point coordinate", {
  expect_equal(
    classify_spatial_bounds(4.2, 4.8, 117.2, 117.8, c(117, 4, 118, 5)),
    "within"
  )
  result <- join_ve_outputs_per_row(
    ve_data = tibble::tibble(
      var_canonical = "soil_carbon",
      date = as.POSIXct("2016-09-01", tz = "UTC"),
      lat_min = 4,
      lat_max = 5,
      lon_min = 117,
      lon_max = 118,
      value = 100
    ),
    var_canonical = "soil_carbon",
    time_start = as.POSIXct("2016-09-15", tz = "UTC"),
    time_end = as.POSIXct(NA, tz = "UTC"),
    latitude = NA_real_,
    longitude = NA_real_,
    spatiotemporal_join_class = "spatial_within_temporal_within",
    latitude_min = 4.2,
    latitude_max = 4.8,
    longitude_min = 117.2,
    longitude_max = 117.8
  )
  expect_equal(result["value_VE_q50"], c(value_VE_q50 = 100))
})
