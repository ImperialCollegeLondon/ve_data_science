# Sense-checking of validation weights

Hao Ran Lai
2026-12-16

## Summary

- Defer applying validation weights to validation scores for now.
- Using the SAFE gazetteer, logged forest and oil palm were less similar
  to `maliau_2` than unlogged-forest profiles on the selected
  covariates. Under equal covariate weights, mean Gower distance was
  0.071 for logged forest and 0.069 for oil palm, versus 0.040 for
  unlogged forest. Giving human footprint ten times its current weight
  makes those differences larger. This is a pilot check of four
  remote-sensing covariates.

## Purpose

This side report test runs the validation weight workflow using the SAFE
gazetteer features. For pointwise score definitions and the current
weighted-mean calculation, see the [validation metrics
report](validation_metrics.qmd). Jacob Cook suggested that I check if
oil palms are indeed more dissimilar to Maliau than unlogged forests.

Land-use types for the SAFE gazetteer sampling sites come from the
`Habitat` and `Logging` fields in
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
carbon. This report compares equal covariate weights vs. another that
assigns human footprint a weight of 10.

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

list(missing_sampling_units = missing_profiles)
```

```text
$missing_sampling_units
# A tibble: 0 × 3
# ℹ 3 variables: location <chr>, land_use <chr>, missing_covariates <dbl>
```

``` r
stopifnot(nrow(missing_profiles) == 0L)
```

## Weight calculations

Each gazetteer profile is compared with every `maliau_2` grid-cell
profile using $`1 - \text{Gower distance}`$. Refer to the [main
report](../main_report.qmd) for the definition of Gower distance and the
covariate weights. Two versions of Gower distance are calculated: one
with equal covariate weights and another that increases the
human-footprint weight by 10 (to examine if this is required to make oil
palms really different from Maliau or unlogged forests).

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

## Normalisation-range sensitivity

This section tests whether narrower normalisation bounds would
materially change validation weights. It is not deciding which bounds to
use in production.

The current bounds cover the central 95% of the four rasters over
northern Borneo (114.0–117.8° E, 4.18–4.96° N), then round outward. The
candidates reuse the same rasters, extent, and periods but use central
90% or 80% ranges. They either narrow only human footprint or narrow all
four covariates together.

``` r
region <- terra::vect(
  terra::ext(114.0, 117.8, 4.18, 4.96),
  crs = "EPSG:4326"
)

regional_raster_values <- function(raster, size = 2e5) {
  values <- raster |>
    terra::crop(terra::project(region, terra::crs(raster)), mask = TRUE) |>
    terra::spatSample(size = size, method = "regular") |>
    unlist(use.names = FALSE)
  values[is.finite(values)]
}

raster_files <- function(subdir, pattern) {
  list.files(file.path(resource_dir, subdir), pattern, full.names = TRUE)
}

raster_values <- list(
  elevation_mean = raster_files("nasa_srtm", "\\.tif$") |>
    terra::vrt() |>
    regional_raster_values(),
  humanfootprint_mean = raster_files(
    "humanfootprint",
    "^hfp20(1[0-9]|20)\\.tif$"
  ) |>
    terra::rast() |>
    regional_raster_values(size = 1e6),
  worldclim_prec_mean = raster_files(
    "worldclim_precipitation",
    "_20(1[0-9]|20)-[0-9]{2}\\.tif$"
  ) |>
    terra::rast() |>
    regional_raster_values(),
  # SoilGrids stores SOC in dg/kg; profiles use g/kg.
  soc_0_5cm_mean_mean = file.path(
    resource_dir,
    "soilgrids",
    "soc_0-5cm_mean.vrt"
  ) |>
    terra::rast() |>
    regional_raster_values() /
    10
)

quantile_bounds <- function(lower, upper) {
  map(raster_values, \(values) {
    limits <- quantile(values, c(lower, upper), names = FALSE)
    c(floor(10 * limits[1]), ceiling(10 * limits[2])) / 10
  }) |>
    as_tibble()
}

reproduced_bounds <- map(
  raster_values,
  \(values) quantile(values, c(0.025, 0.975), names = FALSE)
)
stopifnot(all(map2_lgl(
  reproduced_bounds,
  regional_validation_profile_bounds,
  \(raw, bounds) raw[1] >= bounds[1] && raw[2] <= bounds[2]
)))

range_scenarios <- list(
  Current = regional_validation_profile_bounds,
  "HFP 5-95%" = regional_validation_profile_bounds |>
    mutate(
      humanfootprint_mean = quantile_bounds(0.05, 0.95)$humanfootprint_mean
    ),
  "HFP 10-90%" = regional_validation_profile_bounds |>
    mutate(humanfootprint_mean = quantile_bounds(0.1, 0.9)$humanfootprint_mean),
  "All 5-95%" = quantile_bounds(0.05, 0.95),
  "All 10-90%" = quantile_bounds(0.1, 0.9)
)

range_table <- imap_dfr(
  range_scenarios,
  \(bounds, range_scenario) {
    tibble(
      range_scenario = range_scenario,
      covariate = names(bounds),
      lower = map_dbl(bounds, 1),
      upper = map_dbl(bounds, 2)
    )
  }
) |>
  pivot_wider(
    names_from = covariate,
    values_from = c(lower, upper),
    names_glue = "{covariate}_{.value}"
  )

range_table
```

```text
# A tibble: 5 × 9
  range_scenario elevation_mean_lower humanfootprint_mean_lower
  <chr>                         <dbl>                     <dbl>
1 Current                           0                       0  
2 HFP 5-95%                         0                       0.5
3 HFP 10-90%                        0                       0.8
4 All 5-95%                         0                       0.5
5 All 10-90%                        3                       0.8
# ℹ 6 more variables: worldclim_prec_mean_lower <dbl>,
#   soc_0_5cm_mean_mean_lower <dbl>, elevation_mean_upper <dbl>,
#   humanfootprint_mean_upper <dbl>, worldclim_prec_mean_upper <dbl>,
#   soc_0_5cm_mean_mean_upper <dbl>
```

The five range choices are crossed with two covariate-weight choices:
equal weights and human footprint weighted ten times more than the other
covariates. This gives ten combinations. The plot below shows the median
weight for each habitat within each combination.

```text
$forest_oil_palm_separation
# A tibble: 10 × 5
   range_scenario weight_scenario Forest `Oil palm` forest_minus_oil_palm
   <fct>          <fct>            <dbl>      <dbl>                 <dbl>
 1 Current        Equal            0.976      0.940                0.0363
 2 Current        HFP x10          0.990      0.908                0.0820
 3 HFP 5-95%      Equal            0.976      0.922                0.0541
 4 HFP 5-95%      HFP x10          0.989      0.854                0.135 
 5 HFP 10-90%     Equal            0.975      0.896                0.0796
 6 HFP 10-90%     HFP x10          0.987      0.783                0.205 
 7 All 5-95%      Equal            0.969      0.911                0.0579
 8 All 5-95%      HFP x10          0.986      0.851                0.136 
 9 All 10-90%     Equal            0.958      0.872                0.0865
10 All 10-90%     HFP x10          0.980      0.774                0.206 
```

```text
$oil_palm_sites
# A tibble: 10 × 8
   range_scenario weight_scenario mean_distance_OP1 mean_distance_OP2
   <fct>          <fct>                       <dbl>             <dbl>
 1 Current        Equal                      0.0543            0.0782
 2 Current        HFP x10                    0.0848            0.109 
 3 HFP 5-95%      Equal                      0.0711            0.0991
 4 HFP 5-95%      HFP x10                    0.137             0.173 
 5 HFP 10-90%     Equal                      0.0933            0.127 
 6 HFP 10-90%     HFP x10                    0.205             0.258 
 7 All 5-95%      Equal                      0.0807            0.112 
 8 All 5-95%      HFP x10                    0.140             0.177 
 9 All 10-90%     Equal                      0.117             0.159 
10 All 10-90%     HFP x10                    0.212             0.268 
# ℹ 4 more variables: mean_distance_OP3 <dbl>, median_weight_OP1 <dbl>,
#   median_weight_OP2 <dbl>, median_weight_OP3 <dbl>
```

``` r
range_summary |>
  filter(land_use != "Unmatched") |>
  ggplot(aes(range_scenario, median_weight, colour = land_use)) +
  geom_point(size = 2.5) +
  facet_wrap(~weight_scenario) +
  labs(
    x = "Normalisation range",
    y = "Median validation weight",
    colour = NULL
  ) +
  theme_bw() +
  theme(
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(angle = 25, hjust = 1)
  )
```

<div id="fig-range-sensitivity">

![](fig-range-sensitivity-1.png)

Figure 3: Median validation weight by land use across
normalisation-range candidates and covariate-weight scenarios.

</div>

> [!NOTE]
>
> ### How to read this plot
>
> Each point is the median validation weight for one habitat under one
> range and covariate-weight combination. Compare points within a facet
> to see whether narrower ranges change the result. Differences between
> facets show the effect of changing the covariate weights.
>
> This is a sensitivity check, not a choice of production bounds. It
> does not justify excluding low-match observations. The production
> bounds remain to be decided in \#816.

## Environmental ordination

I did yet another visual check of the validation weights using
ordination.

Gower distance basically forms a pairwise distance matrix that can be
visualised with principal coordinates analysis (PCoA): ordination points
that plot close together are more similar in the full selected covariate
space, though this is a 2D representation. With only numeric covariates,
Gower distance is a range-scaled Manhattan distance. Its square root is
Euclidean, so the ordination uses `sqrt(gower)` to avoid negative
eigenvalues.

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

Figure 4: Scenario-specific PCoA of square-root Gower distances.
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

Figure 5: Scenario-specific mean PCoA distance to `maliau_2` grid cells
against mean Gower distance for gazetteer site means.

</div>

> [!WARNING]
>
> Read the ordination only as far as the two axes allow. A low axis
> percentage or Spearman correlation means that some environmental
> differences are hidden in the plot but still count in the weights.

## What the habitat comparison shows

The table gives the mean distance from each gazetteer profile to the
`maliau_2` grid profiles, averaged within each land-use group. Lower
values mean closer matches on the four selected covariates and their
regional scales.

| Habitat         | Equal dist. | HFP ×10 dist. |
| --------------- | ----------: | ------------: |
| Unlogged forest |       0.040 |         0.015 |
| Logged forest   |       0.071 |         0.082 |
| Oil palm        |       0.069 |         0.111 |

With equal covariate weights, logged forest and oil palm already have
larger average distances than unlogged forest. Giving human footprint
ten times its current weight increases the contrast. Human footprint is
much higher in oil-palm profiles than in the `maliau_2` profiles, so it
contributes more to their distance in that sensitivity scenario as
expected.

Covariate-weight changes have limited ability to separate validation
sites when coarse rasters give neighbouring habitats similar values. An
oil-palm plantation next to undisturbed forest can share the same zonal
statistics. The rasters used here have resolutions of about 1 km for
human footprint, 250 m for soil carbon, and 18 km for precipitation.

The range-sensitivity section shows how narrower candidate bounds could
change weights. It does not select production bounds; that decision
remains open in \#816. Low-match observations should remain in the
dataset and should not be excluded solely because of this comparison.

## Why defer applying weights to reported scores?

The reason is mathematical. The weights are used when we calculated a
weighted mean score for each variable or module (hereafter “group”). For
a group, the calculation divides each record’s weighted score by the sum
of weights in that same group. This makes weights relative to other
records in the group, and this property severely limits the use of
weighted scores for a group that contains only a single habitat type.

For example, suppose soil module only contains validation data from
oil-palm plantations. And suppose only two data points from oil-palm
plantations with two absolute errors 2 and 8, with low weights 0.1 and
0.2. Their weighted mean is thus
$`(0.1 \times 2 + 0.2 \times 8) \div (0.1 + 0.2) = 6`$. The oil-palm
record with the higher weight gets two-thirds of the group’s influence.
However, the group’s low total weight ($`= 0.3`$) does not make these
oil-palm validation data points any less relevant to the soil module.
Their relevance is only reduced when the soil module contains other
habitats with higher weights. For example, if the soil module also
contains a single unlogged-forest record with absolute error 1 and
weight 0.9, the weighted mean becomes
$`(0.1 \times 2 + 0.2 \times 8 + 0.9 \times 1) \div (0.1 + 0.2 + 0.9) = 2.5`$.
Now, the oil-palm record with the higher weight only gets one-sixth of
the group’s influence.

This distinction matters if group weighted mean scores are compared
later, e.g., if a variable or module has mutliple habitat types but
another group only has one habitat type.

The current [validation metrics report](validation_metrics.qmd) computes
weighted means over pointwise records within each variable or element;
it does not first average separate habitat means equally. The concern is
therefore about how future or additional group summaries are combined.
The concern here may be less crucial for calibration, but we also need
to flesh out how weights are used in calibration. So it’s better to
defer applying weights to reported scores until the grouping,
combination rule, and any low-total flag are discussed.

**Another important reason is that none of the oil-palm data points
received weights close to zero. The lowest weight was 0.11, and the
median weight was 0.55. So the oil-palm data points are not being
downweighted a lot (and thus effectively excluded from the
validation).** This was the concern that Jacob had.

Perhaps a more useful information to report in our validation reports is
the range of habitat types (or more qualitatively, the distribution of
their Gower distances) that contributed to each variable or module
score.
