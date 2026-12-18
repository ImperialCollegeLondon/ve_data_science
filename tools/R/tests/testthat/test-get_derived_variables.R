#| ---
#| title: Tests for derived Virtual Ecosystem variables
#|
#| description: |
#|     Unit tests for get_derived_variables() and related functions. Tests
#|     cover soil carbon, nitrogen, and phosphorus calculations and unit
#|     conversions, stoichiometric calculations for microbial pools, and
#|     animal functional-group density arrays by time step, cell ID, and
#|     x-y grid position.
#|
#| virtual_ecosystem_module: All
#|
#| author:
#|   - Hao Ran Lai
#|   - Nicholas Wei Cheng Tan
#|
#| status: final
#|
#| source_files:
#|   - name: get_ve_variables.R
#|     path: tools/R/R/
#|     description: |
#|       Functions to retrieve and calculate derived Virtual Ecosystem variables
#|       from Zarr output datasets
#|
#| input_files:
#|   - name: mock_data.zarr
#|     path: tests/testthat/ (temporary)
#|     description: |
#|       Temporary mock Zarr dataset with soil pool arrays,
#|       created by setup script
#|   - name: mock_config.TOML
#|     path: tests/testthat/ (temporary)
#|     description: |
#|       Temporary mock VE config file with stoichiometric
#|       ratios, created by setup script
#|
#| package_dependencies:
#|     - testthat
#|     - pizzarr
#|     - purrr
#|
#| usage_notes: |
#|     Run via: testthat::test_dir("tools/R/tests/testthat")
#|     Requires setup.R to be executed first to define create_mock_zarr(),
#|     create_mock_cfg(), and source helper functions (this is automatic upon
#|     running testthat::test_dir("tools/R/tests/testthat"). All temporary files
#|     are cleaned up after tests complete.
#| ---

test_that("get_derived_variables returns the expected top-level names", {
  # Create temporary mock Zarr and config file
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  result <- get_derived_variables(mock_zarr, mock_config, group = "outputs")

  expect_type(result, "list")
  expect_named(result)
  # Only check invariants so adding a derived variable needs no test edit
  expect_true(all(nzchar(names(result))))
  expect_false(anyDuplicated(names(result)) > 0)
})

test_that("get_derived_variables returns a flat list of arrays", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)

  result <- get_derived_variables(mock_zarr, mock_config, group = "outputs")

  expect_true(all(vapply(result, is.array, logical(1))))
  expect_false(any(vapply(result, is.list, logical(1))))
})

test_that("get_total_soil_c_per_volume sums all carbon pools", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  result <- get_total_soil_c_per_volume(mock_zarr)
  # Total C values should sums from all 8 pools in the mock data
  expect_equal(result[1, 1], sum(1:8))
})

test_that("get_total_soil_c_per_volume preserves spatiotemporal dimensions", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  result <- get_total_soil_c_per_volume(mock_zarr)
  # Output dims: [cell_id × time_index]
  expect_equal(dim(result), c(length(time_index), length(cell_id)))
})

test_that("get_total_soil_c_per_mass converts volume to mass and get_total_soil_c_per_area to area basis correctly.", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  result_volume_basis <- get_total_soil_c_per_volume(mock_zarr)
  result_mass_basis <- get_total_soil_c_per_mass(mock_zarr, config = config)
  result_area_basis <- get_total_soil_c_per_area(mock_zarr, config = config)

  # Extract conversion factors from config
  bulk_density_VE <- config$abiotic$constants$bulk_density_soil
  soil_layer_depth <- config$core$constants$microbial_simulation_depth
  # Verify unit conversions: mass = volume / bulk_density; area = volume * depth
  expect_equal(result_volume_basis / bulk_density_VE, result_mass_basis)
  expect_equal(result_volume_basis * soil_layer_depth, result_area_basis)
})

test_that("get_soil_np_pool_microbial converts C to N and P pools correctly.", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  # Extract C microbial pools
  soil_c_microbial <- get_data_variables(
    mock_zarr,
    group = "outputs",
    variables = c(
      "soil_c_pool_bacteria",
      "soil_c_pool_arbuscular_mycorrhiza",
      "soil_c_pool_ectomycorrhiza",
      "soil_c_pool_saprotrophic_fungi"
    )
  )
  # Extract stoichiometric ratios (C:N and C:P) for each microbial group
  stoich <- readr::read_csv(
    config$soil[["microbial_group_definition_path"]],
    show_col_types = FALSE
  )
  result <- get_soil_np_pool_microbial(mock_zarr, config = config)
  # Verify N pools: N = C / C:N ratio
  expect_equal(
    result$soil_n_pool_bacteria[1, 1],
    soil_c_microbial$soil_c_pool_bacteria[1, 1] /
      stoich$c_n_ratio[stoich$name == "bacteria"]
  )
  # Verify P pools: P = C / C:P ratio
  expect_equal(
    result$soil_p_pool_bacteria[1, 1],
    soil_c_microbial$soil_c_pool_bacteria[1, 1] /
      stoich$c_p_ratio[stoich$name == "bacteria"]
  )
  # Repeat verification for remaining microbial groups
  expect_equal(
    result$soil_n_pool_arbuscular_mycorrhiza[1, 1],
    soil_c_microbial$soil_c_pool_arbuscular_mycorrhiza[1, 1] /
      stoich$c_n_ratio[stoich$name == "arbuscular_mycorrhiza"]
  )
  expect_equal(
    result$soil_p_pool_arbuscular_mycorrhiza[1, 1],
    soil_c_microbial$soil_c_pool_arbuscular_mycorrhiza[1, 1] /
      stoich$c_p_ratio[stoich$name == "arbuscular_mycorrhiza"]
  )
  expect_equal(
    result$soil_n_pool_ectomycorrhiza[1, 1],
    soil_c_microbial$soil_c_pool_ectomycorrhiza[1, 1] /
      stoich$c_n_ratio[stoich$name == "ectomycorrhiza"]
  )
  expect_equal(
    result$soil_p_pool_ectomycorrhiza[1, 1],
    soil_c_microbial$soil_c_pool_ectomycorrhiza[1, 1] /
      stoich$c_p_ratio[stoich$name == "ectomycorrhiza"]
  )
  expect_equal(
    result$soil_n_pool_saprotrophic_fungi[1, 1],
    soil_c_microbial$soil_c_pool_saprotrophic_fungi[1, 1] /
      stoich$c_n_ratio[stoich$name == "saprotrophic_fungi"]
  )
  expect_equal(
    result$soil_p_pool_saprotrophic_fungi[1, 1],
    soil_c_microbial$soil_c_pool_saprotrophic_fungi[1, 1] /
      stoich$c_p_ratio[stoich$name == "saprotrophic_fungi"]
  )
})

test_that("microbial pools accept definitions from a CSV file", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  config <- toml::read_toml(create_mock_cfg(dir))
  groups <- readr::read_csv(
    config$soil[["microbial_group_definition_path"]],
    show_col_types = FALSE
  )
  csv_path <- file.path(dir, "microbial_groups.csv")
  readr::write_csv(groups[nrow(groups):1, ], csv_path)
  config$soil$microbial_group_definition_path <- csv_path
  config$soil$microbial_group_definition_unused <- "not-a-path"
  config$soil$microbial_group_definition <- "not-a-path"

  result <- get_soil_np_pool_microbial(mock_zarr, config)
  expect_equal(result$soil_n_pool_saprotrophic_fungi[1, 1], 8 / 7)
  expect_equal(result$soil_p_pool_saprotrophic_fungi[1, 1], 8 / 21)
  expect_equal(result$soil_n_pool_ectomycorrhiza[1, 1], 7 / 9)
  expect_equal(result$soil_p_pool_ectomycorrhiza[1, 1], 7 / 31)
  expect_equal(result$soil_n_pool_arbuscular_mycorrhiza[1, 1], 5 / 11)
  expect_equal(result$soil_p_pool_arbuscular_mycorrhiza[1, 1], 5 / 41)
  expect_equal(result$soil_n_pool_bacteria[1, 1], 6 / 13)
  expect_equal(result$soil_p_pool_bacteria[1, 1], 6 / 51)

  config$soil$microbial_group_definition_path <- NULL
  expect_error(
    get_soil_np_pool_microbial(mock_zarr, config),
    "Missing soil microbial_group_definition_path"
  )
})

test_that("get_total_soil_n_per_volume sums all nitrogen pools", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  # Match C:N ratios to the order of the mock C pools.
  stoich <- readr::read_csv(
    config$soil[["microbial_group_definition_path"]],
    show_col_types = FALSE
  )
  c_n_ratio <- stoich$c_n_ratio[c(3, 4, 2, 1)]
  result <- get_total_soil_n_per_volume(mock_zarr, config = config)
  # Mock data pools: organic N (element slice "N") +
  # microbial N (C pools 5:8 divided by C:N) + inorganic N (9:10)
  organic_n <- sum(c(
    mock_arrays$soil_cnp_pool_lmwc[1, 1, "N"],
    mock_arrays$soil_cnp_pool_maom[1, 1, "N"],
    mock_arrays$soil_cnp_pool_necromass[1, 1, "N"],
    mock_arrays$soil_cnp_pool_pom[1, 1, "N"]
  ))
  expect_equal(result[1, 1], organic_n + sum((5:8) / c_n_ratio) + sum(9:10))
})

test_that("get_total_soil_n_per_volume preserves spatiotemporal dimensions", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  result <- get_total_soil_n_per_volume(mock_zarr, config = config)
  expect_equal(dim(result), c(length(time_index), length(cell_id)))
})

test_that("join_ve_outputs_per_row matches temporal-only rows when time_end is missing", {
  ve_data <- tibble::tibble(
    var_canonical = rep("soil_p_pool_labile_per_mass", 3),
    date = as.POSIXct(
      c("2016-09-30 00:00:00", "2016-10-01 00:00:00", "2016-10-02 00:00:00"),
      tz = "UTC"
    ),
    value = c(1, 2, 3),
    lat_min = 0,
    lat_max = 1,
    lon_min = 0,
    lon_max = 1
  )

  result <- join_ve_outputs_per_row(
    ve_data = ve_data,
    var_canonical = "soil_p_pool_labile_per_mass",
    time_start = as.POSIXct("2016-09-30 00:00:00", tz = "UTC"),
    time_end = NA,
    latitude = 0.5,
    longitude = 0.5,
    spatiotemporal_join_class = "spatial_outside_temporal_within"
  )

  expect_false(any(is.na(result)))
  expect_equal(result[["value_VE_q05"]], 1)
  expect_equal(result[["value_VE_q50"]], 1)
  expect_equal(result[["value_VE_q95"]], 1)
})

test_that("get_total_soil_n_per_mass converts volume to mass and get_total_soil_n_per_area to area basis correctly.", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  result_volume_basis <- get_total_soil_n_per_volume(mock_zarr, config = config)
  result_mass_basis <- get_total_soil_n_per_mass(mock_zarr, config = config)
  result_area_basis <- get_total_soil_n_per_area(mock_zarr, config = config)

  bulk_density_VE <- config$abiotic$constants$bulk_density_soil
  soil_layer_depth <- config$core$constants$microbial_simulation_depth
  expect_equal(result_volume_basis / bulk_density_VE, result_mass_basis)
  expect_equal(result_volume_basis * soil_layer_depth, result_area_basis)
})

# Repeat soil N tests on soil P
test_that("get_total_soil_p_per_volume sums all phosphorous pools", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  stoich <- readr::read_csv(
    config$soil[["microbial_group_definition_path"]],
    show_col_types = FALSE
  )
  c_p_ratio <- stoich$c_p_ratio[c(3, 4, 2, 1)]
  result <- get_total_soil_p_per_volume(mock_zarr, config = config)
  organic_p <- sum(c(
    mock_arrays$soil_cnp_pool_lmwc[1, 1, "P"],
    mock_arrays$soil_cnp_pool_maom[1, 1, "P"],
    mock_arrays$soil_cnp_pool_necromass[1, 1, "P"],
    mock_arrays$soil_cnp_pool_pom[1, 1, "P"]
  ))
  expect_equal(result[1, 1], organic_p + sum((5:8) / c_p_ratio) + sum(11:13))
})

test_that("get_total_soil_p_per_volume preserves spatiotemporal dimensions", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  result <- get_total_soil_p_per_volume(mock_zarr, config = config)
  expect_equal(dim(result), c(length(time_index), length(cell_id)))
})

test_that("get_total_soil_p_per_mass converts volume to mass and get_total_soil_p_per_area to area basis correctly.", {
  dir <- withr::local_tempdir()
  mock_zarr <- create_mock_zarr(dir)
  mock_config <- create_mock_cfg(dir)
  config <- toml::read_toml(mock_config)

  result_volume_basis <- get_total_soil_p_per_volume(mock_zarr, config = config)
  result_mass_basis <- get_total_soil_p_per_mass(mock_zarr, config = config)
  result_area_basis <- get_total_soil_p_per_area(mock_zarr, config = config)

  bulk_density_VE <- config$abiotic$constants$bulk_density_soil
  soil_layer_depth <- config$core$constants$microbial_simulation_depth
  expect_equal(result_volume_basis / bulk_density_VE, result_mass_basis)
  expect_equal(result_volume_basis * soil_layer_depth, result_area_basis)
})

test_that("build_fg_density_arrays zero-fills missing steps for landscape density", {
  density_df <- data.frame(
    functional_group = "termites",
    time_index = c(0L, 2L),
    population_density = c(5, 3)
  )

  result <- build_fg_density_arrays(
    density_df,
    density_scope = "landscape",
    time_index = 0:3
  )

  expect_named(result, "density_termites_L5")
  expect_equal(dim(result[[1]]), c(1L, 4L))
  expect_equal(as.vector(result[[1]]), c(5, 0, 3, 0))
  expect_named(dimnames(result[[1]]), c("spatial_scope", "time_index"))
})

test_that("build_fg_density_arrays builds time_index by cell_id arrays for cell scope", {
  density_df <- data.frame(
    functional_group = c("termites", "termites", "ants"),
    time_index = c(0L, 1L, 1L),
    cell_id = c(2L, 0L, 1L),
    population_density = c(4, 6, 8)
  )

  result <- build_fg_density_arrays(
    density_df,
    density_scope = "cell",
    time_index = 0:2,
    cell_id = 0:2
  )

  expect_named(result, c("cell_density_ants_L5", "cell_density_termites_L5"))
  termites <- result$cell_density_termites_L5
  expect_named(dimnames(termites), c("time_index", "cell_id"))
  expect_equal(dim(termites), c(3L, 3L))
  expect_equal(termites["0", "2"], 4)
  expect_equal(termites["1", "0"], 6)
  expect_equal(sum(termites), 10)
})

test_that("build_fg_density_arrays warns about steps outside the simulation", {
  density_df <- data.frame(
    functional_group = "termites",
    time_index = c(0L, 9L),
    population_density = c(1, 2)
  )

  expect_warning(
    result <- build_fg_density_arrays(
      density_df,
      density_scope = "landscape",
      time_index = 0:1
    ),
    "not in the"
  )
  expect_equal(sum(result[[1]]), 1)
})

test_that("cell_density_to_xy_array places cells on the x/y grid", {
  # 2 x 2 grid with VE ordering: x increases fastest, y decreases by row
  x <- c(`0` = 100, `1` = 200, `2` = 100, `3` = 200)
  y <- c(`0` = 400, `1` = 400, `2` = 300, `3` = 300)
  cell_array <- array(
    c(1, 2, 3, 4, 10, 20, 30, 40),
    dim = c(2L, 4L),
    dimnames = list(time_index = c("0", "1"), cell_id = c("0", "1", "2", "3"))
  )

  result <- cell_density_to_xy_array(
    list(cell_density_termites_L5 = cell_array),
    x = x,
    y = y
  )

  expect_named(dimnames(result), c("x", "y", "time_index", "FG"))
  expect_equal(dimnames(result)$FG, "termites")
  expect_equal(dimnames(result)$y, c("300", "400"))
  # cell 1 is at x = 200, y = 400
  expect_equal(result["200", "400", "0", "termites"], cell_array["0", "1"])
  # cell 2 is at x = 100, y = 300
  expect_equal(result["100", "300", "1", "termites"], cell_array["1", "2"])
  expect_equal(sum(result), sum(cell_array))
})
