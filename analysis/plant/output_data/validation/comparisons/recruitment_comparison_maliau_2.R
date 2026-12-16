#| ---
#| title: recruitment_comparison_maliau_2
#|
#| description: |
#|   Compares observed plot-level seedling counts with Virtual Ecosystem
#|   cell-level counts for Maliau-2. The count of individuals with dbh <= 1 cm
#|   per hectare is compared for three census years (2012, 2015, and 2017).
#|   Each comparison row represents one observed plot, one overlapping VE cell,
#|   and one mapped variable for one census year.
#|
#| virtual_ecosystem_module:
#|   - Plant
#|
#| author:
#|   - Arne Scheire
#|
#| status: final
#|
#| input_files:
#|   - name: recruitment_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       Observed plot counts of seedlings with dbh <= 1 cm per hectare for the
#|       2012, 2015, and 2017 censuses, and plot coordinates.
#|   - name: recruitment_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       VE cohort records by cell and timestep. The census-year mean and
#|       standard deviation of the count of individuals with dbh <= 0.01 m per
#|       hectare are filled only on rows whose timestep falls within that year,
#|       and are reduced to one row per cell and plot for comparison.
#|   - name: recruitment_mapping_maliau_2.yml
#|     path: analysis/plant/output_data/validation/variable_mapping
#|     description: Observed-to-predicted variable mappings.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau-2 grid geometry and cell dimensions.
#|
#| output_files:
#|   - name: recruitment_comparison_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/comparisons
#|     description: |
#|       Row-level observed and predicted count comparisons for each
#|       plot-cell-year combination, including the predicted timestep span and
#|       timestep SD, spatial and temporal aggregation status, and an empty
#|       observed SE field because no observed uncertainty is available.
#|
#| package_dependencies:
#|   - data.table
#|   - sf
#|   - toml
#|   - yaml
#|
#| usage_notes: |
#|   Run from this script's directory because paths are relative. First run
#|   master_observed_data_processing.R, then
#|   master_predicted_outputs_processing.R; predicted processing uses the
#|   observed recruitment data to match plots. Observed and predicted values
#|   are linked by PlotID; census years are matched in predicted processing,
#|   not by date here. The census year is derived from the mapped variable
#|   names. The predicted file links each cell to a single plot, so an observed
#|   plot without a predicted match is dropped.
#|   The observed file has no census dates, so the observed date columns are
#|   kept but empty and the observed temporal extent is the census year.
#|   The observed value is a single census count, whereas the predicted value
#|   is the mean across the timesteps within the census year, so the predicted
#|   temporal aggregation is pooled. The predicted SD describes the variation
#|   between those timesteps, not prediction uncertainty. The output column
#|   predicted_spatial_sd retains the existing comparison-table convention.
#|   The observed SE column is kept but empty, as the observed counts have no
#|   uncertainty variable.
#| ---

library(data.table)
library(sf)
library(toml)
library(yaml)

observed_data_file <-
  "../../../../../data/derived/plant/output_data/validation/observed_data_processing/recruitment_maliau.csv"
predicted_data_file <-
  "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing/recruitment_maliau_2.csv"
mapping_file <-
  "../variable_mapping/recruitment_mapping_maliau_2.yml"
grid_definition_file <-
  "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"

output_dir <-
  "../../../../../data/derived/plant/output_data/validation/comparisons"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

observed_data <- fread(observed_data_file)
mapping <- yaml::yaml.load_file(mapping_file)$variable_mappings
grid_definition <- read_toml(grid_definition_file)
site_definition <- grid_definition$Scenario$maliau_2

# The predicted file holds one row per cohort and timestep, so only the
# columns needed for the comparison are loaded.
predicted_variables <- unlist(lapply(mapping, function(mapping_entry) {
  c(mapping_entry$predicted$variable, mapping_entry$predicted$sd_variable)
}))
predicted_data <- fread(
  predicted_data_file,
  select = c(
    "cell_id",
    "cell_x",
    "cell_y",
    "PlotID",
    "time_index",
    "timestep_start_date",
    "timestep_end_date",
    predicted_variables
  )
)

# The cell-level values are repeated on every cohort row, so keep one row per
# cell and timestep.
predicted_data <- unique(predicted_data, by = c("cell_id", "time_index"))

# Subset predicted data to observed plots only
plot_cell_ids <- unique(observed_data$PlotID)
predicted_data <- predicted_data[predicted_data$PlotID %in% plot_cell_ids, ]

predicted_data[, timestep_start_date := as.Date(timestep_start_date)]
predicted_data[, timestep_end_date := as.Date(timestep_end_date)]

#####

# Add figure showing plots in maliau_2 grid

make_square <- function(x, y, side_length) {
  half_side <- side_length / 2
  st_polygon(list(rbind(
    c(x - half_side, y - half_side),
    c(x + half_side, y - half_side),
    c(x + half_side, y + half_side),
    c(x - half_side, y + half_side),
    c(x - half_side, y - half_side)
  )))
}

# Use the cell IDs and coordinates exported by the simulation.
grid_cells <- unique(predicted_data[, .(cell_id, cell_x, cell_y)])
cell_polygons <- st_sf(
  grid_cells,
  geometry = st_sfc(
    Map(
      make_square,
      grid_cells$cell_x,
      grid_cells$cell_y,
      MoreArgs = list(side_length = site_definition$res)
    ),
    crs = site_definition$epsg_code
  )
)
plot_points <- st_as_sf(
  observed_data,
  coords = c("centroid_x", "centroid_y"),
  crs = 4326,
  remove = FALSE
)
plot_points <- st_transform(plot_points, site_definition$epsg_code)
plot_coordinates <- st_coordinates(plot_points)
plot_polygons <- st_sf(
  st_drop_geometry(plot_points),
  geometry = st_sfc(
    Map(
      make_square,
      plot_coordinates[, 1],
      plot_coordinates[, 2],
      sqrt(plot_points$plot_area_m2)
    ),
    crs = site_definition$epsg_code
  )
)

# Diagnostic figure: verify the grid cells linked to the observed plots.
plot(
  st_geometry(cell_polygons),
  col = NA,
  border = "grey70",
  lwd = 0.8,
  asp = 1,
  main = "Maliau-2 VE cells and observed OG plots",
  xlab = "Easting (m)",
  ylab = "Northing (m)"
)
text(
  grid_cells$cell_x,
  grid_cells$cell_y,
  labels = grid_cells$cell_id,
  cex = 0.65
)
plot(st_geometry(plot_polygons), add = TRUE, border = "red", lwd = 2)
points(plot_coordinates, pch = 19, col = "red")
text(
  plot_coordinates[, 1],
  plot_coordinates[, 2],
  labels = plot_points$PlotID,
  pos = 3,
  col = "red",
  cex = 0.75
)

#####

# Build one row per plot, overlapping cell, and mapped variable. The census
# years are already matched in the predicted processing, so observed and
# predicted values are linked by plot rather than by date.
comparison_rows <- rbindlist(
  lapply(mapping, function(mapping_entry) {
    observed_variable <- mapping_entry$observed$variable
    predicted_variable <- mapping_entry$predicted$variable
    predicted_sd_variable <- mapping_entry$predicted$sd_variable
    # The mapped variable names end with the census year as two digits, for
    # example "mean_recruitment_count_1cm_12_ha" for the 2012 census.
    census_year <- paste0(
      "20",
      sub("^.*_([0-9]{2})_ha$", "\\1", predicted_variable)
    )

    # The observed counts have no uncertainty variable and the observed file
    # has no census dates, so these columns are kept but left empty.
    observed_rows <- observed_data[,
      .(
        PlotID,
        plot_x = centroid_x,
        plot_y = centroid_y,
        observed_start_date = as.Date(NA),
        observed_end_date = as.Date(NA),
        observed_value = get(observed_variable),
        observed_se = NA_real_
      )
    ]

    # In the predicted data, the census-year mean and sd are filled only on
    # the rows whose timestep falls within that year, and are the same on
    # every one of those rows. Keep those rows and take, per cell and plot:
    # - the earliest timestep_start_date as the predicted start date,
    # - the latest timestep_end_date as the predicted end date,
    # - the census-year mean and sd.
    predicted_rows <- predicted_data[
      !is.na(get(predicted_variable)),
      .(
        predicted_start_date = min(timestep_start_date),
        predicted_end_date = max(timestep_end_date),
        predicted_value = get(predicted_variable)[1],
        predicted_spatial_sd = get(predicted_sd_variable)[1]
      ),
      by = .(PlotID, cell_id, cell_x, cell_y)
    ]

    merged_rows <- merge(observed_rows, predicted_rows, by = "PlotID")
    merged_rows[, period := census_year]
    merged_rows[, observed_variable := observed_variable]
    merged_rows[, predicted_variable := predicted_variable]
    merged_rows[, observed_spatial_aggregation := "exact"]
    merged_rows[, predicted_spatial_aggregation := "exact"]
    merged_rows[, observed_temporal_aggregation := "exact"]
    merged_rows[, predicted_temporal_aggregation := "pooled"]
    merged_rows[, observed_spatial_extent := PlotID]
    merged_rows[, predicted_spatial_extent := cell_id]
    merged_rows[, observed_temporal_extent := census_year]
    merged_rows[,
      predicted_temporal_extent := paste(
        predicted_start_date,
        "to",
        predicted_end_date
      )
    ]
    merged_rows[, observed_units := "count ha-1"]
    merged_rows[, predicted_units := "count ha-1"]
    merged_rows[]
  }),
  fill = TRUE
)

if (nrow(comparison_rows) == 0) {
  stop("No observed plot could be matched to a predicted cell.")
}

setcolorder(
  comparison_rows,
  c(
    "PlotID",
    "cell_id",
    "plot_x",
    "plot_y",
    "cell_x",
    "cell_y",
    "period",
    "observed_start_date",
    "observed_end_date",
    "predicted_start_date",
    "predicted_end_date",
    "observed_variable",
    "predicted_variable",
    "observed_spatial_aggregation",
    "predicted_spatial_aggregation",
    "observed_temporal_aggregation",
    "predicted_temporal_aggregation",
    "observed_spatial_extent",
    "predicted_spatial_extent",
    "observed_temporal_extent",
    "predicted_temporal_extent",
    "observed_units",
    "predicted_units",
    "observed_value",
    "observed_se",
    "predicted_value",
    "predicted_spatial_sd"
  )
)

fwrite(
  comparison_rows,
  file.path(output_dir, "recruitment_comparison_maliau_2.csv")
)
