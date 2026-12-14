# Gazetteer validation weights

Hao Ran Lai
2026-12-14

## Purpose

This side report applies the current validation-weight workflow to every
point and polygon in `data/primary/site/gazetteer.geojson`. It checks
whether the weights separate land-use types represented in the gazetteer
and the `maliau_2` reference. Line features are excluded because the
profiling workflow does not support them.

Land-use labels come from the `Habitat` and `Logging` fields in
`data/primary/site/Fractal_point_nesting.xlsx`, joined by the site
prefix in each gazetteer location. Never-logged and twice-logged forests
are labelled separately; low-intensity and variable logging are excluded
from the matched categories. Features without a selected workbook match
remain included as `Unmatched`. Missing centroid coordinates use a
point-on-surface fallback for grid-membership checks.

``` r
library(mapme.biodiversity)
library(RcppTOML)
library(sf)
library(tidyverse)
library(readxl)

source(here::here("tools/R/R/validation_weight.R"))
```

## Gazetteer features

``` r
gazetteer <- st_read(
  here::here("data/primary/site/gazetteer.geojson"),
  quiet = TRUE
)

nested_sites <- read_excel(
  here::here("data/primary/site/Fractal_point_nesting.xlsx"),
  sheet = "Fractal_point_nesting",
  skip = 5,
  .name_repair = "minimal"
)

site_land_uses <- nested_sites |>
  distinct(Site, Habitat, Logging) |>
  mutate(
    land_use = case_when(
      Habitat == "Forest" & Logging == "Never" ~ "Forest",
      Habitat == "Forest" & Logging == "Twice" ~ "Logged forest",
      Habitat == "OilPalm" ~ "Oil palm",
      .default = "Unmatched"
    )
  )

sampling_units <- gazetteer |>
  filter(st_geometry_type(gazetteer) != "LINESTRING") |>
  mutate(
    site = str_match(
      location,
      "^(?:BL_)?(LFE|LF[0-9]+|OG[0-9]+|OP[0-9]+|VJR|[A-F])(?:_|-|[0-9]|$)"
    )[, 2]
  ) |>
  left_join(site_land_uses, by = c("site" = "Site")) |>
  mutate(land_use = replace_na(land_use, "Unmatched"))

missing_centroids <- is.na(sampling_units$centroid_x) |
  is.na(sampling_units$centroid_y)
centroid_fallback <- st_coordinates(
  st_point_on_surface(sampling_units[missing_centroids, ])
)

sampling_centroids <- sampling_units |>
  st_drop_geometry() |>
  mutate(
    centroid_x = replace(
      centroid_x,
      missing_centroids,
      centroid_fallback[, "X"]
    ),
    centroid_y = replace(
      centroid_y,
      missing_centroids,
      centroid_fallback[, "Y"]
    )
  ) |>
  select(location, centroid_x, centroid_y) |>
  st_as_sf(coords = c("centroid_x", "centroid_y"), crs = 4326)

stopifnot(
  !anyNA(sampling_centroids$centroid_x),
  !anyNA(sampling_centroids$centroid_y)
)

sampling_units |>
  st_drop_geometry() |>
  count(land_use, name = "sampling_units")
```

```text
       land_use sampling_units
1        Forest            370
2 Logged forest           1824
3      Oil palm            633
4     Unmatched           2298
```

## Environmental profiles

The profiles use the same four candidate covariates and fixed
northern-Borneo normalisation bounds as `weigh_validation_database.R`:
elevation, human footprint, monthly precipitation, and topsoil organic
carbon. This report compares equal covariate weights with a scenario
that gives human footprint weight 10. Gazetteer features have no
observation windows, so the report profiles them over a fixed 2010–2020
period. The calculation reuses local raster caches and the existing
profiling functions. Precipitation is extracted in bulk where mapme does
not need to split features. The completed gazetteer portfolio is saved
to `data/derived/validation/gazetteer_portfolio.rds` with a signature of
its inputs. It is reused only when the geometry, profiling settings, an
md5 of `tools/R/R/validation_weight.R` (the only helper file the
profiling uses), and cached raster file metadata all match. Raster
freshness is checked by file size and modification time, not by reading
every raster pixel. The SoilGrids crop that profiling generates is
excluded because it is derived from the hashed inputs. Other edits to
the chunk code are not tracked; delete the `.rds` file to force a
rebuild after such edits. Land-use labels are applied after profiling.

``` r
profile_input <- sampling_units |> select(location)
profile_settings <- list(
  point_radius_m = 5,
  time_zone = "Asia/Kuching",
  years = 2010:2020
)
resource_dir <- here::here("data/primary/validation")
cache_path <- here::here("data/derived/validation/gazetteer_portfolio.rds")
helper_path <- here::here("tools/R/R/validation_weight.R")

# Invalidate the portfolio when inputs, helper code, or raster caches change.
profile_signature <- function() {
  raster_dirs <- file.path(
    resource_dir,
    c("nasa_srtm", "humanfootprint", "worldclim_precipitation", "soilgrids")
  )
  raster_files <- sort(unlist(lapply(
    raster_dirs,
    list.files,
    recursive = TRUE,
    full.names = TRUE
  )))
  # Profiling (re)writes the SoilGrids crop; including it would make the
  # pre- and post-profiling signatures differ and the cache never match.
  raster_files <- raster_files[!grepl("_validation_crop", raster_files)]
  raster_info <- file.info(raster_files)[, c("size", "mtime"), drop = FALSE]
  if (anyNA(raster_info)) {
    stop("Cannot inspect all cached raster files.")
  }
  list(
    input = profile_input,
    settings = profile_settings,
    helper = unname(tools::md5sum(helper_path)),
    rasters = raster_info
  )
}

saved_portfolio <- if (file.exists(cache_path)) readRDS(cache_path)
# Reuse the expensive profile only when its inputs still match.
if (identical(saved_portfolio$signature, profile_signature())) {
  sampling_portfolio <- saved_portfolio$portfolio
  cat("Reusing gazetteer portfolio:", cache_path, "\n")
} else {
  cat("Profiling gazetteer features; no matching portfolio was found.\n")
  soilgrids_path <- prepare_local_validation_soilgrids(
    profile_input,
    source_path = file.path(resource_dir, "soilgrids", "soc_0-5cm_mean.vrt"),
    destination_path = file.path(
      resource_dir,
      "soilgrids",
      "soc_0-5cm_mean_validation_crop.tif"
    ),
    point_radius_m = profile_settings$point_radius_m
  )
  profile_grids <- read_validation_profile_grids(
    mapme.outdir = resource_dir,
    soilgrids_path = soilgrids_path
  )

  sampling_portfolio <- profile_validation_environment(
    profile_input,
    point_radius_m = profile_settings$point_radius_m,
    time_zone = profile_settings$time_zone,
    years = profile_settings$years,
    mapme.outdir = resource_dir,
    verbose = TRUE,
    grid_rasters = profile_grids,
    soilgrids_path = soilgrids_path
  )

  if (is.null(soilgrids_path) || is.null(profile_grids)) {
    stop("Cannot save the portfolio without all local raster caches.")
  }
  dir.create(dirname(cache_path), recursive = TRUE, showWarnings = FALSE)
  # Store the signature with the result so later renders can validate reuse.
  saveRDS(
    list(signature = profile_signature(), portfolio = sampling_portfolio),
    cache_path
  )
}
```

```text
Reusing gazetteer portfolio: C:/Users/User/Documents/ve_data_science/data/derived/validation/gazetteer_portfolio.rds 
```

``` r
stopifnot(nrow(sampling_portfolio) == nrow(sampling_units))
sampling_portfolio$site <- sampling_units$site
sampling_portfolio$land_use <- sampling_units$land_use
```

``` r
sampling_profiles <- sampling_portfolio |>
  portfolio_long(drop_geoms = TRUE) |>
  summarise_validation_profiles(location, site, land_use)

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

## Weight scenarios

Features whose recorded or fallback points are inside or on the
`maliau_2` grid receive weight 1. Other features receive one minus the
mean Gower distance from their profile to all `maliau_2` grid-cell
profiles. Both scenarios use the same profiles, grid-membership rule,
reference grid, and unchanged normalisation bounds. Only the
human-footprint covariate weight changes.

``` r
weight_scenarios <- list(
  Equal = validation_covariate_weights,
  "HFP x10" = replace(
    validation_covariate_weights,
    "humanfootprint_mean",
    10
  )
)

scenario <- "maliau_2"
scenario_definition <- parseTOML(
  here::here("data/derived/site/maliau/maliau_grid_definition.toml")
)$Scenario[[scenario]]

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

sampling_weights <- map_dfr(
  names(weight_scenarios),
  \(weight_scenario) {
    sampling_profiles |>
      bind_cols(calculate_validation_weights(
        profiles = sampling_profiles,
        reference = maliau_profiles,
        inside_grid = inside_grid,
        weights = weight_scenarios[[weight_scenario]]
      )) |>
      mutate(weight_scenario = weight_scenario)
  }
) |>
  mutate(
    weight_scenario = factor(
      weight_scenario,
      levels = names(weight_scenarios)
    ),
    land_use = factor(
      land_use,
      levels = c("Forest", "Logged forest", "Oil palm", "Unmatched")
    )
  )

mean_distance_summary <- sampling_weights |>
  mutate(land_use = as.character(land_use)) |>
  bind_rows(
    sampling_weights |>
      mutate(land_use = "Overall")
  ) |>
  group_by(weight_scenario, land_use) |>
  summarise(
    n = n(),
    mean_distance = mean(mean_distance),
    median_distance = median(mean_distance),
    .groups = "drop"
  )

weight_summary <- sampling_weights |>
  group_by(weight_scenario, land_use) |>
  summarise(
    n = n(),
    inside_grid = sum(inside_grid),
    minimum = min(weight),
    median = median(weight),
    maximum = max(weight),
    mean = mean(weight),
    .groups = "drop"
  )

scenario_changes <- sampling_weights |>
  select(location, land_use, weight_scenario, mean_distance, weight) |>
  pivot_wider(
    names_from = weight_scenario,
    values_from = c(mean_distance, weight)
  ) |>
  mutate(
    land_use = as.character(land_use),
    distance_change = `mean_distance_HFP x10` - mean_distance_Equal,
    weight_change = `weight_HFP x10` - weight_Equal
  )

change_summary <- scenario_changes |>
  bind_rows(scenario_changes |> mutate(land_use = "Overall")) |>
  group_by(land_use) |>
  summarise(
    n = n(),
    mean_distance_change = mean(distance_change),
    median_distance_change = median(distance_change),
    mean_weight_change = mean(weight_change),
    median_weight_change = median(weight_change),
    .groups = "drop"
  )

oil_palm_site_summary <- scenario_changes |>
  left_join(
    sampling_profiles |> select(location, site),
    by = "location"
  ) |>
  filter(land_use == "Oil palm") |>
  group_by(site) |>
  summarise(
    n = n(),
    equal_distance = mean(mean_distance_Equal),
    weighted_distance = mean(`mean_distance_HFP x10`),
    distance_change = mean(distance_change),
    weighted_median = median(`weight_HFP x10`),
    .groups = "drop"
  ) |>
  arrange(weighted_distance)

list(
  mean_gower_distance = mean_distance_summary,
  weights = weight_summary,
  scenario_changes = change_summary,
  oil_palm_sites = oil_palm_site_summary
)
```

```text
$mean_gower_distance
# A tibble: 10 × 5
   weight_scenario land_use          n mean_distance median_distance
   <fct>           <chr>         <int>         <dbl>           <dbl>
 1 Equal           Forest          370        0.0395          0.0395
 2 Equal           Logged forest  1824        0.0713          0.0713
 3 Equal           Oil palm        633        0.0690          0.0690
 4 Equal           Overall        5125        0.0711          0.0711
 5 Equal           Unmatched      2298        0.0765          0.0765
 6 HFP x10         Forest          370        0.0150          0.0150
 7 HFP x10         Logged forest  1824        0.0816          0.0816
 8 HFP x10         Oil palm        633        0.111           0.111 
 9 HFP x10         Overall        5125        0.0892          0.0892
10 HFP x10         Unmatched      2298        0.101           0.101 
```

```text
$weights
# A tibble: 8 × 8
  weight_scenario land_use          n inside_grid minimum median maximum  mean
  <fct>           <fct>         <int>       <int>   <dbl>  <dbl>   <dbl> <dbl>
1 Equal           Forest          370         179   0.924  0.976   1     0.975
2 Equal           Logged forest  1824           0   0.893  0.931   0.949 0.929
3 Equal           Oil palm        633           0   0.841  0.940   0.953 0.931
4 Equal           Unmatched      2298           0   0.768  0.928   0.978 0.923
5 HFP x10         Forest          370         179   0.974  0.990   1     0.991
6 HFP x10         Logged forest  1824           0   0.885  0.919   0.941 0.918
7 HFP x10         Oil palm        633           0   0.703  0.908   0.922 0.889
8 HFP x10         Unmatched      2298           0   0.460  0.910   0.990 0.899
```

```text
$scenario_changes
# A tibble: 5 × 6
  land_use      n mean_distance_change median_distance_change mean_weight_change
  <chr>     <int>                <dbl>                  <dbl>              <dbl>
1 Forest      370              -0.0245                -0.0237             0.0159
2 Logged f…  1824               0.0102                 0.0111            -0.0102
3 Oil palm    633               0.0418                 0.0314            -0.0418
4 Overall    5125               0.0182                 0.0154            -0.0188
5 Unmatched  2298               0.0248                 0.0194            -0.0248
# ℹ 1 more variable: median_weight_change <dbl>
```

```text
$oil_palm_sites
# A tibble: 3 × 6
  site      n equal_distance weighted_distance distance_change weighted_median
  <chr> <int>          <dbl>             <dbl>           <dbl>           <dbl>
1 OP1     215         0.0543            0.0848          0.0305           0.915
2 OP2     209         0.0782            0.109           0.0307           0.907
3 OP3     209         0.0749            0.139           0.0644           0.898
```

``` r
land_use_labels <- weight_summary |>
  distinct(land_use, n) |>
  mutate(label = paste0(land_use, " (n=", n, ")"))

sampling_weights |>
  left_join(land_use_labels, by = "land_use", relationship = "many-to-one") |>
  ggplot(aes(label, weight, fill = land_use)) +
  geom_boxplot(width = 0.65, outlier.shape = NA, alpha = 0.7) +
  geom_point(
    position = position_jitter(width = 0.12, height = 0, seed = 1),
    size = 1.5,
    alpha = 0.65
  ) +
  facet_wrap(~weight_scenario) +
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

Figure 1: Validation-weight distributions by land use and
covariate-weight scenario.

</div>

## Covariate diagnostics

The covariate diagnostics use the same clamped profiles and fixed ranges
as the weights. Each covariate distance is averaged across all
`maliau_2` reference profiles. Weighted contributions divide that
distance by the scenario’s total weight; their sum equals the mean Gower
distance for each sampling unit.

``` r
clamped_sampling <- clamp_validation_profiles(
  as.matrix(sampling_profiles[covariates]),
  regional_validation_profile_bounds
)
clamped_reference <- clamp_validation_profiles(
  as.matrix(maliau_profiles[covariates]),
  regional_validation_profile_bounds
)

mean_absolute_reference_distance <- function(values, reference) {
  reference <- sort(reference)
  cumulative_sum <- cumsum(reference)
  lower_count <- findInterval(values, reference)
  lower_sum <- c(0, cumulative_sum)[lower_count + 1]
  reference_sum <- cumulative_sum[length(reference)]
  reference_count <- length(reference)

  (
    values * lower_count - lower_sum +
      reference_sum - lower_sum -
      values * (reference_count - lower_count)
  ) / reference_count
}

covariate_distances <- map_dfr(
  covariates,
  \(covariate) {
    range_width <- diff(regional_validation_profile_bounds[[covariate]])
    tibble(
      location = sampling_profiles$location,
      land_use = factor(
        sampling_profiles$land_use,
        levels = c("Forest", "Logged forest", "Oil palm", "Unmatched")
      ),
      covariate = covariate,
      normalized_distance = mean_absolute_reference_distance(
        clamped_sampling[, covariate],
        clamped_reference[, covariate]
      ) / range_width
    )
  }
)

weighted_covariate_distances <- map_dfr(
  names(weight_scenarios),
  \(weight_scenario) {
    scenario_weights <- weight_scenarios[[weight_scenario]]
    covariate_distances |>
      mutate(
        weight_scenario = weight_scenario,
        weighted_contribution = normalized_distance *
          scenario_weights[covariate] / sum(scenario_weights)
      )
  }
) |>
  mutate(
    weight_scenario = factor(
      weight_scenario,
      levels = names(weight_scenarios)
    )
  )

covariate_contribution_summary <- weighted_covariate_distances |>
  filter(land_use == "Oil palm") |>
  group_by(weight_scenario, covariate) |>
  summarise(
    mean_normalized_distance = mean(normalized_distance),
    mean_weighted_contribution = mean(weighted_contribution),
    .groups = "drop"
  )

humanfootprint_summary <- sampling_profiles |>
  group_by(land_use) |>
  summarise(
    median_hfp = median(humanfootprint_mean),
    p10_hfp = quantile(humanfootprint_mean, 0.1),
    p90_hfp = quantile(humanfootprint_mean, 0.9),
    .groups = "drop"
  )

list(
  human_footprint_by_land_use = humanfootprint_summary,
  oil_palm_covariate_contributions = covariate_contribution_summary
)
```

```text
$human_footprint_by_land_use
# A tibble: 4 × 4
  land_use      median_hfp p10_hfp p90_hfp
  <chr>              <dbl>   <dbl>   <dbl>
1 Forest              1.35    1.23    1.62
2 Logged forest       3.96    3.71    4.34
3 Oil palm            4.45    4.38    7.29
4 Unmatched           4.26    1.44    7.76
```

```text
$oil_palm_covariate_contributions
# A tibble: 8 × 4
  weight_scenario covariate        mean_normalized_dist…¹ mean_weighted_contri…²
  <fct>           <chr>                             <dbl>                  <dbl>
1 Equal           elevation_mean                   0.0735                0.0184 
2 Equal           humanfootprint_…                 0.129                 0.0323 
3 Equal           soc_0_5cm_mean_…                 0.0518                0.0130 
4 Equal           worldclim_prec_…                 0.0213                0.00531
5 HFP x10         elevation_mean                   0.0735                0.00565
6 HFP x10         humanfootprint_…                 0.129                 0.0995 
7 HFP x10         soc_0_5cm_mean_…                 0.0518                0.00399
8 HFP x10         worldclim_prec_…                 0.0213                0.00163
# ℹ abbreviated names: ¹​mean_normalized_distance, ²​mean_weighted_contribution
```

``` r
covariate_contribution_summary |>
  mutate(
    covariate = recode(
      covariate,
      elevation_mean = "Elevation",
      humanfootprint_mean = "Human footprint",
      worldclim_prec_mean = "Precipitation",
      soc_0_5cm_mean_mean = "Soil carbon"
    )
  ) |>
  ggplot(aes(covariate, mean_weighted_contribution, fill = weight_scenario)) +
  geom_col(position = position_dodge(width = 0.7), width = 0.65) +
  labs(
    x = NULL,
    y = "Mean weighted contribution",
    fill = "Scenario"
  ) +
  theme_bw() +
  theme(
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(angle = 20, hjust = 1)
  )
```

<div id="fig-covariate-contributions">

![](fig-covariate-contributions-1.png)

Figure 2: Mean covariate contributions to Gower distance for oil-palm
profiles.

</div>

## Environmental ordination

A principal coordinates analysis (PCoA) places site-level gazetteer
profiles and `maliau_2` grid cells in one environmental space. It uses
the same clamped profiles, fixed ranges, and covariate weights as the
validation weights. Site means reduce duplicated raster values before
ordination; the full feature-level weight comparison above remains
unchanged. With only numeric covariates, Gower distance is a
range-scaled Manhattan distance. Its square root is Euclidean, so the
ordination uses `sqrt(gower)` to avoid negative eigenvalues.

``` r
ordination_sampling_profiles <- sampling_profiles |>
  filter(!is.na(site), land_use != "Unmatched") |>
  group_by(site, land_use) |>
  summarise(
    across(all_of(covariates), mean),
    sampling_units = n(),
    .groups = "drop"
  )

ordination_results <- map(
  names(weight_scenarios),
  \(weight_scenario) {
    scenario_profiles <- ordination_sampling_profiles |>
      bind_cols(calculate_mean_profile_distance(
        as.matrix(ordination_sampling_profiles[covariates]),
        as.matrix(maliau_profiles[covariates]),
        weights = weight_scenarios[[weight_scenario]]
      )) |>
      mutate(
        weight_scenario = weight_scenario,
        source = "Gazetteer site mean"
      )
    ordination_profiles <- bind_rows(
      scenario_profiles,
      maliau_profiles |>
        mutate(
          weight_scenario = weight_scenario,
          source = "maliau_2 grid"
        )
    )
    is_reference <- ordination_profiles$source == "maliau_2 grid"

    gower_distance <- ordination_profiles |>
      select(all_of(covariates)) |>
      as.matrix() |>
      clamp_validation_profiles(regional_validation_profile_bounds) |>
      proxy::dist(
        method = "Gower",
        weights = weight_scenarios[[weight_scenario]][covariates],
        ranges = map_dbl(
          regional_validation_profile_bounds,
          \(x) diff(range(x))
        )
      )

    pcoa <- cmdscale(sqrt(gower_distance), k = 2, eig = TRUE)
    axis_percent <- round(
      100 * pcoa$eig[1:2] / sum(pmax(pcoa$eig, 0)),
      1
    )
    scores <- ordination_profiles |>
      mutate(
        PCoA1 = pcoa$points[, 1],
        PCoA2 = pcoa$points[, 2],
        is_reference = is_reference
      )

    ordination_distance <- as.matrix(dist(pcoa$points))
    check <- scores |>
      filter(!is_reference) |>
      mutate(
        mean_ordination_distance = rowMeans(
          ordination_distance[
            !.env$is_reference,
            .env$is_reference,
            drop = FALSE
          ]
        )
      )

    fidelity <- tibble(
      weight_scenario = weight_scenario,
      PCoA1 = axis_percent[1],
      PCoA2 = axis_percent[2],
      all_pairs = cor(
        as.vector(dist(pcoa$points)),
        as.vector(sqrt(gower_distance)),
        method = "spearman"
      ),
      mean_to_maliau = cor(
        check$mean_ordination_distance,
        check$mean_distance,
        method = "spearman"
      )
    )

    stopifnot(isTRUE(all.equal(
      check$mean_distance,
      unname(rowMeans(
        as.matrix(gower_distance)[!is_reference, is_reference]
      ))
    )))

    list(scores = scores, check = check, fidelity = fidelity)
  }
) |>
  set_names(names(weight_scenarios))

ordination_scores <- map_dfr(ordination_results, "scores") |>
  mutate(
    weight_scenario = factor(
      weight_scenario,
      levels = names(weight_scenarios)
    )
  )
ordination_check <- map_dfr(ordination_results, "check") |>
  mutate(
    weight_scenario = factor(
      weight_scenario,
      levels = names(weight_scenarios)
    )
  )
ordination_fidelity <- map_dfr(ordination_results, "fidelity") |>
  mutate(
    weight_scenario = factor(
      weight_scenario,
      levels = names(weight_scenarios)
    )
  )

ordination_fidelity
```

```text
# A tibble: 2 × 5
  weight_scenario PCoA1 PCoA2 all_pairs mean_to_maliau
  <fct>           <dbl> <dbl>     <dbl>          <dbl>
1 Equal            39.6  16.1     0.898          0.875
2 HFP x10          54    13.8     0.920          0.986
```

``` r
ggplot(ordination_scores, aes(PCoA1, PCoA2)) +
  geom_point(
    data = filter(ordination_scores, is_reference),
    colour = "grey60",
    size = 1.5
  ) +
  geom_point(
    data = filter(ordination_scores, !is_reference),
    aes(colour = mean_distance, shape = land_use),
    size = 2.5,
    alpha = 0.8
  ) +
  facet_wrap(~weight_scenario) +
  scale_colour_viridis_c(direction = -1) +
  coord_equal() +
  labs(
    x = "PCoA1",
    y = "PCoA2",
    colour = "Mean Gower\ndistance",
    shape = "Habitat type"
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())
```

<div id="fig-safe-ordination">

![](fig-safe-ordination-1.png)

Figure 3: Scenario-specific PCoA of square-root Gower distances.
Gazetteer site means are coloured by mean distance to the `maliau_2`
grid cells (grey).

</div>

``` r
ggplot(
  ordination_check,
  aes(mean_distance, mean_ordination_distance, colour = land_use)
) +
  geom_point(size = 2, alpha = 0.8) +
  facet_wrap(~weight_scenario, scales = "free") +
  labs(
    x = "Mean Gower distance",
    y = "Mean PCoA distance",
    colour = "Habitat type"
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())
```

<div id="fig-safe-ordination-check">

![](fig-safe-ordination-check-1.png)

Figure 4: Scenario-specific mean PCoA distance to `maliau_2` grid cells
against mean Gower distance for gazetteer site means.

</div>

Read the ordination only as far as the two axes allow. A low axis
percentage or Spearman correlation means that some environmental
differences are hidden in the plot but still count in the weights.

## Interpretation

Increasing the human-footprint weight from 1 to 10 moves the oil-palm
profiles farther from `maliau_2`. Mean oil-palm Gower distance increases
from about 0.069 to 0.111, while median validation weight falls from
about 0.940 to 0.908. The mean weight change is –0.042. OP1 remains the
closest oil-palm site under both scenarios, with weighted mean distance
about 0.085.

Human footprint drives this change. Forest profiles cluster around HFP
1.35, whereas oil-palm profiles cluster around HFP 4.45 and have a 10th
percentile of 4.38. Under equal weights, oil-palm similarity mainly
comes from small normalized distances in elevation, precipitation, and
soil carbon. Weighting HFP by 10 makes it the dominant weighted
contribution. Forest becomes slightly more similar, while logged forest
changes little.

The shift is material but not complete separation: oil-palm weights
still center near 0.9. Normalisation bounds remain unchanged, as
requested. The result supports a later sensitivity test with narrower,
evidence-based ranges, especially for HFP, but does not by itself
justify changing them. The spatial resolution mismatch can also make
nearby profiles share values: current inputs include 1 km HFP, 250 m
soil carbon, and roughly 18 km precipitation.

The boxplot cannot establish that a gazetteer feature is representative
of Maliau. It describes similarity across four selected rasters, not
comparable study systems, dates, treatments, or processes. Shared raster
values and time averaging can obscure fine-scale variation, although the
HFP difference between oil palm and forest persists across the profile
period.

The weight rule still has open choices: covariate set, regional
normalisation bounds, covariate weights, spatial decay, temporal
distance, and treatment of inside-grid units. Low-match observations
should not be excluded solely because of this plot.
