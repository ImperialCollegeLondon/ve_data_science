# SAFE sampling-unit validation weights

Hao Ran Lai
2026-12-11

## Purpose

This side report applies the current validation-weight workflow to every
SAFE sampling block in `data/primary/site/gazetteer.geojson`. It checks
whether the weights separate land-use types in a way that supports the
ecological questions about Maliau, logged forest, forest fragments, and
oil palm raised in PR \#865.

The report treats the 17 `SAFE Sampling block` polygons as sampling
units. It profiles each polygon and uses its centroid to test membership
of the `maliau_2` grid. The gazetteer does not contain a land-use field,
so land-use groups are derived from the established block identifiers
(`A`–`F`, `LFE`, `LF1`–`LF3`, `OG1`–`OG3`, `OP1`–`OP3`, and `VJR`).

``` r
library(mapme.biodiversity)
library(RcppTOML)
library(sf)
library(tidyverse)

source(here::here("tools/R/R/validation_weight.R"))
```

## Sampling units

``` r
gazetteer <- st_read(
  here::here("data/primary/site/gazetteer.geojson"),
  quiet = TRUE
)

sampling_blocks <- gazetteer |>
  filter(type == "SAFE Sampling block") |>
  mutate(
    block = str_remove(location, "^BL_"),
    land_use = case_when(
      block %in% LETTERS[1:6] ~ "Forest fragment",
      block == "LFE" ~ "Logged forest edge",
      str_detect(block, "^LF[0-9]+$") ~ "Logged forest",
      str_detect(block, "^OG[0-9]+$") | block == "VJR" ~
        "Old-growth forest",
      str_detect(block, "^OP[0-9]+$") ~ "Oil palm",
      TRUE ~ NA_character_
    )
  )

stopifnot(
  !anyNA(sampling_blocks$land_use),
  !anyNA(sampling_blocks$centroid_x),
  !anyNA(sampling_blocks$centroid_y)
)

sampling_centroids <- sampling_blocks |>
  st_drop_geometry() |>
  select(location, centroid_x, centroid_y) |>
  st_as_sf(coords = c("centroid_x", "centroid_y"), crs = 4326)

sampling_blocks |>
  st_drop_geometry() |>
  count(land_use, name = "sampling_units")
```

```text
            land_use sampling_units
1    Forest fragment              6
2      Logged forest              3
3 Logged forest edge              1
4           Oil palm              3
5  Old-growth forest              4
```

## Environmental profiles

The profiles use the same four candidate covariates, equal covariate
weights, and fixed northern-Borneo normalisation bounds as
`weigh_validation_database.R`: elevation, human footprint, monthly
precipitation, and topsoil organic carbon. Gazetteer blocks have no
observation windows, so the shared profiling helper uses its default
2010–2020 period. The calculation reuses local raster caches and the
existing profiling functions.

``` r
soilgrids_path <- prepare_local_validation_soilgrids(sampling_blocks)
profile_grids <- read_validation_profile_grids(
  soilgrids_path = soilgrids_path
)

sampling_portfolio <- profile_validation_environment(
  sampling_blocks,
  time_zone = "Asia/Kuching",
  mapme.outdir = here::here("data/primary/validation"),
  verbose = TRUE,
  grid_rasters = profile_grids,
  soilgrids_path = soilgrids_path
)

sampling_profiles <- sampling_portfolio |>
  portfolio_long(drop_geoms = TRUE) |>
  summarise_validation_profiles(location, block, land_use)

maliau_profiles <- read_csv(
  here::here("data/derived/validation/maliau_portfolio.csv"),
  show_col_types = FALSE
) |>
  summarise_validation_profiles()
```

## Profile diagnostics

First, the report checks that every profile is complete and records how
often a sampling-unit value falls outside the fixed regional bounds.
Values outside the bounds are clamped by the existing workflow, so those
covariates contribute their maximum possible dissimilarity.

``` r
covariates <- names(regional_validation_profile_bounds)

missing_profiles <- sampling_profiles |>
  mutate(missing_covariates = rowSums(is.na(pick(all_of(covariates))))) |>
  filter(missing_covariates > 0) |>
  select(location, land_use, missing_covariates)

outside_bounds <- map_dfr(
  covariates,
  \(covariate) {
    limits <- regional_validation_profile_bounds[[covariate]]
    tibble(
      covariate = covariate,
      below_lower = sum(
        sampling_profiles[[covariate]] < limits[1],
        na.rm = TRUE
      ),
      above_upper = sum(
        sampling_profiles[[covariate]] > limits[2],
        na.rm = TRUE
      )
    )
  }
)

list(
  missing_sampling_units = missing_profiles,
  values_outside_bounds = outside_bounds
)
```

```text
$missing_sampling_units
# A tibble: 0 × 3
# ℹ 3 variables: location <chr>, land_use <chr>, missing_covariates <dbl>
```

```text
$values_outside_bounds
# A tibble: 4 × 3
  covariate           below_lower above_upper
  <chr>                     <int>       <int>
1 elevation_mean                0           0
2 humanfootprint_mean           0           0
3 worldclim_prec_mean           0           0
4 soc_0_5cm_mean_mean           0           0
```

``` r
stopifnot(nrow(missing_profiles) == 0L)
```

## SAFE weight distribution

Sampling blocks whose centroids are inside or on the `maliau_2` grid
receive weight 1. Other blocks receive one minus the mean Gower distance
from their polygon profile to all `maliau_2` grid-cell profiles, exactly
as in `weigh_validation_database.R`.

``` r
scenario <- "maliau_2"
scenario_definition <-
  parseTOML(here::here(
    "data/derived/site/maliau/maliau_grid_definition.toml"
  ))$Scenario[[scenario]]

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

inside_grid <- sampling_centroids |>
  st_transform(st_crs(maliau_boundary)) |>
  st_intersects(maliau_boundary, sparse = FALSE) |>
  as.vector()

sampling_weights <- sampling_profiles |>
  bind_cols(calculate_validation_weights(
    profiles = sampling_profiles,
    reference = maliau_profiles,
    inside_grid = inside_grid
  )) |>
  mutate(
    land_use = factor(
      land_use,
      levels = c(
        "Old-growth forest",
        "Logged forest",
        "Logged forest edge",
        "Forest fragment",
        "Oil palm"
      )
    )
  )

weight_summary <- sampling_weights |>
  group_by(land_use) |>
  summarise(
    n = n(),
    inside_grid = sum(inside_grid),
    minimum = min(weight),
    median = median(weight),
    maximum = max(weight),
    .groups = "drop"
  )

weight_summary
```

```text
# A tibble: 5 × 6
  land_use               n inside_grid minimum median maximum
  <fct>              <int>       <int>   <dbl>  <dbl>   <dbl>
1 Old-growth forest      4           1   0.911  0.957   1    
2 Logged forest          3           0   0.923  0.927   0.927
3 Logged forest edge     1           0   0.942  0.942   0.942
4 Forest fragment        6           0   0.917  0.923   0.940
5 Oil palm               3           0   0.930  0.930   0.947
```

``` r
land_use_labels <- weight_summary |>
  mutate(label = paste0(land_use, " (n=", n, ")")) |>
  select(land_use, label)

sampling_weights |>
  left_join(land_use_labels, by = "land_use") |>
  ggplot(aes(label, weight, fill = land_use)) +
  geom_boxplot(width = 0.65, outlier.shape = NA, alpha = 0.7) +
  geom_point(
    position = position_jitter(width = 0.12, seed = 1),
    size = 2,
    alpha = 0.8
  ) +
  scale_y_continuous(limits = c(0, 1)) +
  labs(
    x = "Land-use type",
    y = "Validation weight",
    fill = NULL
  ) +
  theme_bw() +
  theme(
    legend.position = "none",
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(angle = 25, hjust = 1)
  )
```

<div id="fig-safe-weights">

![](fig-safe-weights-1.png)

Figure 1: Validation weights for SAFE sampling blocks by land-use type.

</div>

## Interpretation

The distribution tests whether the current, fixed environmental profile
can separate different SAFE land uses from the `maliau_2` reference. In
particular, compare oil-palm weights with old-growth weights rather than
judging either group against an unvalidated exclusion threshold.

The boxplot cannot establish that a sampling block is representative of
Maliau. It only describes similarity across the four selected rasters.
It does not test whether datasets sample comparable study systems,
dates, treatments, or processes. It also cannot reveal information
omitted from the selected covariates, including within-block variation
and categorical land-use effects.

The weight rule still has several open choices: the covariate set,
regional normalisation bounds, covariate weights, spatial decay,
temporal distance, and whether inside-grid units should always receive
weight 1. Low-match observations should therefore not be excluded from
validation solely because of this plot.
