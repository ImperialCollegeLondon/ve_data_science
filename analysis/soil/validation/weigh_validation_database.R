#| ---
#| title: Weigh soil validation observations
#|
#| description: |
#|     This R script calculates environmental similarity weights for soil
#|     validation profiles against the maliau_2 reference distribution. Each
#|     profile is compared with every Maliau grid-cell profile using a weighted
#|     Gower distance scaled by fixed global covariate bounds.
#|
#|     The weight is habitat applicability: one minus the distance to the
#|     nearest Maliau profile. Mean similarity to all Maliau profiles is kept as
#|     a representativeness diagnostic. Locations inside or on the maliau_2 grid
#|     receive a weight of 1.
#|
#| virtual_ecosystem_module: Soil
#|
#| author: Hao Ran Lai
#|
#| status: wip
#|
#| input_files:
#|   - name: maliau_portfolio.csv
#|     path: data/derived/validation/maliau_portfolio.csv
#|     description: Maliau grid-cell environmental profiles in long format.
#|   - name: soil_validation_portfolio.csv
#|     path: data/derived/soil/validation/soil_validation_portfolio.csv
#|     description: Validation environmental profiles in long format.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau/maliau_grid_definition.toml
#|     description: Scenario bounds and CRS.
#|
#| output_files:
#|   - name: soil_validation_weights.csv
#|     path: data/derived/soil/validation/soil_validation_weights.csv
#|     description: |
#|       Similarity diagnostics and weights for each validation location-date
#|       window.
#|
#| source_files:
#|
#| package_dependencies:
#|   - cluster
#|   - cli
#|   - dplyr
#|   - RcppTOML
#|   - readr
#|   - sf
#|   - tidyr
#|
#| usage_notes: |
#|     Run after analysis/site/profile_maliau_2.R and
#|     profile_validation_database.R. Join the output to the validation database
#|     by longitude, latitude, time_start, and time_end. Spatial-distance decay
#|     and land-use penalties are not yet applied (see issue #816 and #853).
#|
#|     Spatial decay is deferred. The preferred design keeps it out of the
#|     Gower distance: a bounded kernel s(d) = 1 / (1 + (d / d0)^2) on the
#|     great-circle distance to the Maliau boundary, multiplied with
#|     applicability. The decay scale d0 is to be estimated from how
#|     prediction accuracy declines with distance. Estimate it before
#|     calibration (e.g. from an uncalibrated run) to avoid circularity.
#| ---

library(tidyverse)
library(RcppTOML)
library(sf)


# Input and output paths ----------------------------------------------------

scenario <- "maliau_2"
maliau_profile_path <- "data/derived/validation/maliau_portfolio.csv"
validation_profile_path <-
  "data/derived/soil/validation/soil_validation_portfolio.csv"
scenario_definition_path <-
  "data/derived/site/maliau/maliau_grid_definition.toml"
validation_weight_path <-
  "data/derived/soil/validation/soil_validation_weights.csv"


# Global profile bounds and covariate weights -------------------------------

# Gower distance divides each covariate difference by the covariate range.
# cluster::daisy() takes that range from the supplied data, so fixed global
# bounds are added as anchor rows to keep distances comparable across
# validation databases. Precipitation and SOC have no published global range;
# their empirical global maxima are rounded up.
# NOTE: Global bounds shrink distances because Maliau and the validation sites
# span a small part of each range, so most applicability values are close to 1.
# The choice of global_profile_bounds remains open for discussion (issue #816).
global_profile_bounds <- tibble(
  elevation_mean = c(-512, 8768), # m; NASADEM estimated min and max
  humanfootprint_mean = c(0, 50), # index range (Mu et al. 2022)
  worldclim_prec_mean = c(0, 3500), # mm month-1; 2010-2020 global max 3339
  soc_0_5cm_mean_mean = c(0, 500) # g kg-1; SoilGrids ~4 km global max 466
)

# Equal weights for now; change these to weight covariates or covariate groups.
covariate_weights <- c(
  elevation_mean = 1,
  humanfootprint_mean = 1,
  worldclim_prec_mean = 1,
  soc_0_5cm_mean_mean = 1
)


# Summarise one profile per asset -------------------------------------------

# Temporal indicators are averaged over each asset's observation window.
summarise_profiles <- function(profiles, ...) {
  profiles |>
    group_by(assetid, ..., variable) |>
    summarise(value = mean(value, na.rm = TRUE), .groups = "drop") |>
    mutate(value = if_else(is.nan(value), NA_real_, value)) |>
    pivot_wider(names_from = variable, values_from = value)
}

maliau_profiles <-
  read_csv(maliau_profile_path, show_col_types = FALSE) |>
  summarise_profiles()

validation_profiles <-
  read_csv(validation_profile_path, show_col_types = FALSE) |>
  summarise_profiles(longitude, latitude, time_start, time_end)

covariates <- names(global_profile_bounds)
maliau_matrix <- as.matrix(maliau_profiles[covariates])
validation_matrix <- as.matrix(validation_profiles[covariates])

# Values outside the bounds would silently widen the daisy() range.
outside_bounds <- map2_lgl(
  as.data.frame(rbind(maliau_matrix, validation_matrix)),
  global_profile_bounds,
  \(values, bounds) any(values < bounds[1] | values > bounds[2], na.rm = TRUE)
)
if (any(outside_bounds)) {
  cli::cli_abort(
    "Profiles fall outside {.var global_profile_bounds}: {.field {names(which(outside_bounds))}}"
  )
}


# Calculate environmental similarity ----------------------------------------

# Returns a reference-by-profile distance matrix. Covariates missing from a
# profile are dropped and the remaining weights rescaled.
gower_distance <- function(profiles, reference, bounds, weights) {
  combined <- rbind(
    as.data.frame(bounds),
    as.data.frame(reference),
    as.data.frame(profiles)
  )
  distances <- as.matrix(
    cluster::daisy(combined, metric = "gower", weights = weights[names(bounds)])
  )
  reference_rows <- nrow(bounds) + seq_len(nrow(reference))
  profile_rows <- nrow(bounds) + nrow(reference) + seq_len(nrow(profiles))
  distances[reference_rows, profile_rows, drop = FALSE]
}

calculate_similarity <- function(profiles, reference, bounds, weights) {
  distances <- gower_distance(profiles, reference, bounds, weights)
  tibble(
    applicability = 1 - apply(distances, 2, min),
    representativeness = 1 - colMeans(distances)
  )
}

# Every Maliau cell matches itself, so applicability must be exactly 1.
maliau_check <- calculate_similarity(
  maliau_matrix,
  maliau_matrix,
  global_profile_bounds,
  covariate_weights
)
stopifnot(
  all(maliau_check$applicability == 1),
  all(
    maliau_check$representativeness > 0 & maliau_check$representativeness <= 1
  )
)

validation_similarity <- calculate_similarity(
  validation_matrix,
  maliau_matrix,
  global_profile_bounds,
  covariate_weights
)


# Locate observations inside the scenario grid ------------------------------

scenario_definition <- parseTOML(scenario_definition_path)$Scenario[[scenario]]
maliau_boundary <- st_as_sfc(
  st_bbox(
    c(
      xmin = scenario_definition$ll_x,
      ymin = scenario_definition$ll_y,
      xmax = scenario_definition$ur_x,
      ymax = scenario_definition$ur_y
    ),
    crs = st_crs(scenario_definition$epsg_code)
  )
)

inside_grid <-
  validation_profiles |>
  st_as_sf(coords = c("longitude", "latitude"), crs = 4326) |>
  st_transform(st_crs(maliau_boundary)) |>
  st_intersects(maliau_boundary, sparse = FALSE) |>
  as.vector()


# Combine weights -----------------------------------------------------------

# TODO: Multiply by a spatial_similarity column once d0 is estimated (#816).
# Distance to the boundary is 0 on the grid, so the inside_grid rule holds.

validation_weights <-
  validation_profiles |>
  select(longitude, latitude, time_start, time_end) |>
  bind_cols(validation_similarity) |>
  mutate(
    inside_grid = inside_grid,
    weight = if_else(inside_grid, 1, applicability)
  )

stopifnot(
  all(
    validation_weights$weight >= 0 & validation_weights$weight <= 1,
    na.rm = TRUE
  )
)


# Save validation weights ---------------------------------------------------

write_csv(validation_weights, validation_weight_path)
