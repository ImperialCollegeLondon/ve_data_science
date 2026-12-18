#| ---
#| title: leaf_area_index_comparison_maliau_2
#|
#| description: |
#|   Compares the primary-forest LAI summary reported by Pfeifer et al. (2016)
#|   with Virtual Ecosystem tree-canopy LAI for Maliau-2. The same observed
#|   summary is repeated in the source file for each selected plot and is
#|   compared with one predicted mean pooled across cells overlapping observed
#|   plots and across the assumed 2012-2013 period. The output has one row per
#|   mapped variable.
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
#|   - name: leaf_area_index_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       Primary forest mean and standard deviation of leaf area index from
#|       Pfeifer et al. (2016), repeated for each selected OG plot, and plot
#|       coordinates.
#|   - name: leaf_area_index_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       VE tree canopy leaf area index by cell and timestep. The pooled
#|       2012-2013 mean and standard deviation are filled only on rows of cells
#|       that overlap an observed plot and whose timestep falls within that
#|       period, and hold the same value on each of those rows.
#|   - name: leaf_area_index_mapping_maliau_2.yml
#|     path: analysis/plant/output_data/validation/variable_mapping
#|     description: Observed-to-predicted variable mappings.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau-2 grid geometry and cell dimensions.
#|
#| output_files:
#|   - name: leaf_area_index_comparison_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/comparisons
#|     description: |
#|       One row per mapped variable with the observed and the pooled predicted
#|       leaf area index and their standard deviations, including the plots and
#|       cells that were pooled, predicted timestep span, units, and spatial and
#|       temporal aggregation status.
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
#|   master_predicted_outputs_processing.R; predicted processing requires the
#|   observed LAI data. The cells are selected and the mean and SD are pooled
#|   in predicted processing, not here; this script reads the single pooled
#|   value. The period is derived from the mapped predicted variable name.
#|   The observed value is a single primary forest summary repeated for every
#|   plot, so it is read once and the observed spatial aggregation is pooled.
#|   The observed file has no measurement dates, so the observed date columns
#|   are kept but empty; the observed temporal extent is the assumed 2012-2013
#|   period and is labelled pooled.
#|   The predicted value is pooled across the cells that overlap an observed
#|   plot and across the 2012-2013 timesteps, so the predicted spatial and
#|   temporal aggregation are both pooled. The observed SD is the value
#|   reported in the source paper; the predicted SD describes the variation
#|   between the pooled cells and timesteps, not prediction uncertainty.
#| ---

library(data.table)
library(sf)
library(toml)
library(yaml)

observed_data_file <-
  "../../../../../data/derived/plant/output_data/validation/observed_data_processing/leaf_area_index_maliau.csv"
predicted_data_file <-
  "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing/leaf_area_index_maliau_2.csv"
mapping_file <-
  "../variable_mapping/leaf_area_index_mapping_maliau_2.yml"
grid_definition_file <-
  "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"

output_dir <-
  "../../../../../data/derived/plant/output_data/validation/comparisons"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

observed_data <- fread(observed_data_file)
predicted_data <- fread(predicted_data_file)
mapping <- yaml::yaml.load_file(mapping_file)$variable_mappings
grid_definition <- read_toml(grid_definition_file)
site_definition <- grid_definition$Scenario$maliau_2

predicted_data[, timestep_start_date := as.Date(timestep_start_date)]
predicted_data[, timestep_end_date := as.Date(timestep_end_date)]

#####

# Add a figure showing the plots in the maliau_2 grid, with the cells that were
# pooled in the predicted processing outlined in red.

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

# The predicted processing gives a PlotID to the cells that overlap a plot.
pooled_cell_ids <- unique(predicted_data$cell_id[!is.na(predicted_data$PlotID)])

# Diagnostic figure: verify the grid, the pooled cells and the plot locations.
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
plot(
  st_geometry(cell_polygons[cell_polygons$cell_id %in% pooled_cell_ids, ]),
  add = TRUE,
  border = "red",
  lwd = 2
)
plot(st_geometry(plot_polygons), add = TRUE, border = "blue", lwd = 2)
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

# Build one row per mapped variable. The observed value is a mean across
# plots and the predicted value is already pooled across the plots' cells and
# the 2012-2013 timesteps in the predicted processing, so one observed value is
# compared with one predicted value.
comparison_rows <- rbindlist(
  lapply(mapping, function(mapping_entry) {
    observed_variable <- mapping_entry$observed$variable
    predicted_variable <- mapping_entry$predicted$variable
    observed_sd_variable <- mapping_entry$observed$sd_variable
    predicted_sd_variable <- mapping_entry$predicted$sd_variable
    # The mapped predicted variable name ends with the period as two-digit
    # years, for example "12_13" for 2012 to 2013.
    period <- sub(
      "^.*_([0-9]{2})_([0-9]{2})$",
      "20\\1-20\\2",
      predicted_variable
    )

    # The observed file repeats the same primary forest value on every plot
    # row, so there should be exactly one distinct mean and sd.
    observed_value <- unique(observed_data[[observed_variable]])
    observed_sd <- unique(observed_data[[observed_sd_variable]])
    if (length(observed_value) != 1 || length(observed_sd) != 1) {
      stop("Expected one observed value across plots for ", observed_variable)
    }

    # In the predicted data, the pooled mean and sd are filled only on the
    # rows that were pooled (cells that overlap an observed plot, timesteps
    # within the period) and are the same on every one of those rows. Those
    # rows also give the cells and the timestep span that were pooled.
    pooled_rows <- predicted_data[!is.na(get(predicted_variable))]
    predicted_value <- unique(pooled_rows[[predicted_variable]])
    predicted_sd <- unique(pooled_rows[[predicted_sd_variable]])
    if (length(predicted_value) != 1 || length(predicted_sd) != 1) {
      stop("Expected one pooled predicted value for ", predicted_variable)
    }
    predicted_start_date <- min(pooled_rows$timestep_start_date)
    predicted_end_date <- max(pooled_rows$timestep_end_date)

    # The observed file has no measurement dates, so the observed date columns
    # are kept but left empty. Both sides are pooled in space and in time: the
    # observed value is one summary across plots for an assumed period, and
    # the predicted value is one mean across cells and timesteps.
    data.table(
      period = period,
      observed_start_date = as.Date(NA),
      observed_end_date = as.Date(NA),
      predicted_start_date = predicted_start_date,
      predicted_end_date = predicted_end_date,
      observed_variable = observed_variable,
      predicted_variable = predicted_variable,
      observed_spatial_aggregation = "pooled",
      predicted_spatial_aggregation = "pooled",
      observed_temporal_aggregation = "pooled",
      predicted_temporal_aggregation = "pooled",
      observed_spatial_extent = paste(
        sort(unique(observed_data$PlotID)),
        collapse = "; "
      ),
      predicted_spatial_extent = paste(
        sort(unique(pooled_rows$cell_id)),
        collapse = "; "
      ),
      observed_temporal_extent = period,
      predicted_temporal_extent = paste(
        predicted_start_date,
        "to",
        predicted_end_date
      ),
      observed_units = "m2 m-2",
      predicted_units = "m2 m-2",
      observed_value = observed_value,
      observed_sd = observed_sd,
      predicted_value = predicted_value,
      predicted_sd = predicted_sd
    )
  })
)

fwrite(
  comparison_rows,
  file.path(output_dir, "leaf_area_index_comparison_maliau_2.csv")
)
