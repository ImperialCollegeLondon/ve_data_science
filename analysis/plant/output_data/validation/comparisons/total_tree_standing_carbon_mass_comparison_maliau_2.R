#| ---
#| title: total_tree_standing_carbon_mass_comparison_maliau_2
#|
#| description: |
#|   Compares observed total plot-level tree standing carbon mass for the 2014
#|   census with Virtual Ecosystem cell-level total stem, foliage and fine-root
#|   carbon mass for Maliau-2. Each row represents one plot, one overlapping
#|   VE cell, and one matched model timestep.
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
#|   - name: total_tree_standing_carbon_mass_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: Total observed stem, leaf and fine-root carbon mass, SEs and plot data for 2014.
#|   - name: total_tree_standing_carbon_mass_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       VE cell-time total standing carbon mass, including all cohorts and
#|       recruits. Repeated totals are reduced to one cell-time row.
#|   - name: total_tree_standing_carbon_mass_mapping_maliau_2.yml
#|     path: analysis/plant/output_data/validation/variable_mapping
#|     description: Observed-to-predicted variable and date mappings.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau-2 grid geometry and cell dimensions.
#|
#| output_files:
#|   - name: total_tree_standing_carbon_mass_comparison_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/comparisons
#|     description: |
#|       Observed and predicted total stem, foliage and fine-root carbon mass
#|       comparisons for the 2014 census, with spatial and temporal aggregation
#|       status and observed SEs. Predicted uncertainty is unavailable in the
#|       mapped output.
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
#|   observed plot data for plot-cell overlays. Observed plot values are
#|   repeated for every VE cell intersecting the plot footprint, so repeated
#|   comparison rows are not independent observations. The comparison uses the
#|   2014 total tree population, including recruits, and matches each plot
#|   census date to its containing model timestep. Observed fine-root SEs
#|   reflect coarse-to-fine root ratio uncertainty only, not uncertainty in the
#|   underlying allometric prediction. The predicted mapping has no uncertainty
#|   field.
#| ---

library(data.table)
library(sf)
library(toml)

observed_data_file <-
  "../../../../../data/derived/plant/output_data/validation/observed_data_processing/total_tree_standing_carbon_mass_maliau.csv"
predicted_data_file <-
  "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing/total_tree_standing_carbon_mass_maliau_2.csv"
mapping_file <-
  "../variable_mapping/total_tree_standing_carbon_mass_mapping_maliau_2.yml"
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

observed_data[, census_date_2014 := as.Date(census_date_2014)]
predicted_data <- unique(
  predicted_data[, .(
    cell_id,
    cell_x,
    cell_y,
    timestep_end_date,
    timestep_start_date,
    time_index,
    total_stem_c_mass_kg_ha,
    total_foliage_c_mass_kg_ha,
    total_fine_root_c_mass_kg_ha
  )],
  by = c("cell_id", "time_index")
)
predicted_data[, timestep_end_date := as.Date(timestep_end_date)]
if (!"timestep_start_date" %in% names(predicted_data)) {
  stop("Rerun predicted processing to export corrected timestep boundaries.")
}
predicted_data[, timestep_start_date := as.Date(timestep_start_date)]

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
  coords = c("plot_x", "plot_y"),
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
plot_cell_matches <- as.data.table(st_drop_geometry(st_join(
  plot_polygons,
  cell_polygons[, c("cell_id", "cell_x", "cell_y")],
  join = st_intersects,
  left = FALSE
)))

# Diagnostic figure: verify the grid and plot-cell intersections.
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
plot_points_xy <- st_coordinates(plot_points)
points(plot_points_xy, pch = 19, col = "red")
text(
  plot_points_xy[, 1],
  plot_points_xy[, 2],
  labels = plot_points$PlotID,
  pos = 3,
  col = "red",
  cex = 0.75
)

# Compare observed plot masses with totals for overlapping cells.
plot_cell_ids <- unique(plot_cell_matches$cell_id)
plot_cell_mass_kg_ha <- predicted_data[cell_id %in% plot_cell_ids][
  order(timestep_end_date)
]
cell_colours <- hcl.colors(length(plot_cell_ids), palette = "Dark 3")
tissue_plots <- c(
  total_stem_c_mass_kg_ha = "Total stem carbon mass",
  total_foliage_c_mass_kg_ha = "Total foliage carbon mass",
  total_fine_root_c_mass_kg_ha = "Total fine-root carbon mass"
)

old_par <- par(mfrow = c(1, 1), mar = c(3, 4, 2, 1))
for (tissue_column in names(tissue_plots)) {
  observed_prefix <- switch(
    tissue_column,
    total_stem_c_mass_kg_ha = "obs_total_stem_mass",
    total_foliage_c_mass_kg_ha = "obs_total_leaf_mass",
    total_fine_root_c_mass_kg_ha = "obs_total_fine_root_mass"
  )
  observed_2014 <- observed_data[[paste0(observed_prefix, "_2014_kg_ha")]]
  first_cell_mass_kg_ha <-
    plot_cell_mass_kg_ha[cell_id == plot_cell_ids[1]]
  plot(
    first_cell_mass_kg_ha$timestep_end_date,
    first_cell_mass_kg_ha[[tissue_column]],
    type = "l",
    ylim = range(
      c(plot_cell_mass_kg_ha[[tissue_column]], observed_2014),
      na.rm = TRUE
    ),
    col = cell_colours[1],
    lwd = 0.6,
    xlab = "Model date",
    ylab = "kg C ha-1",
    main = paste(tissue_plots[[tissue_column]], "per overlapping cell")
  )
  for (index in seq_along(plot_cell_ids)) {
    cell_mass_kg_ha_for_plot <-
      plot_cell_mass_kg_ha[cell_id == plot_cell_ids[index]]
    lines(
      cell_mass_kg_ha_for_plot$timestep_end_date,
      cell_mass_kg_ha_for_plot[[tissue_column]],
      col = cell_colours[index],
      lwd = 0.6
    )
  }
  points(
    observed_data$census_date_2014,
    observed_2014,
    pch = 17,
    col = "black"
  )
  text(
    observed_data$census_date_2014,
    observed_2014,
    labels = observed_data$PlotID,
    pos = 4,
    cex = 0.65
  )
  legend(
    "topright",
    legend = "Observed 2014",
    pch = 17,
    col = "black",
    bty = "n"
  )
}
par(old_par)

# Build one observed row per plot, overlapping cell, and census date.
comparison_rows <- rbindlist(
  lapply(mapping, function(mapping_entry) {
    observed_variable <- mapping_entry$observed$variable
    observed_se_variable <- mapping_entry$observed$se_variable
    observed_date_variable <- mapping_entry$observed$date_variable
    predicted_variable <- mapping_entry$predicted$variable
    predicted_date_variable <- mapping_entry$predicted$date_variable

    observed_rows <- plot_cell_matches[,
      .(
        PlotID,
        plot_x,
        plot_y,
        cell_id,
        cell_x,
        cell_y,
        observed_date = get(observed_date_variable),
        observed_value = get(observed_variable),
        observed_se = get(observed_se_variable)
      )
    ]
    predicted_rows <- predicted_data[,
      .(
        cell_id,
        time_index,
        timestep_start_date,
        predicted_date = get(predicted_date_variable),
        predicted_value = get(predicted_variable)
      )
    ]

    merged_rows <- merge(
      observed_rows,
      predicted_rows,
      by = "cell_id",
      allow.cartesian = TRUE
    )
    # Match the plot's representative date to the interval ending at predicted_date.
    # A date on the end boundary belongs to that completed timestep.
    merged_rows <- merged_rows[
      timestep_start_date < observed_date & observed_date <= predicted_date
    ]
    if (nrow(merged_rows) != nrow(observed_rows)) {
      stop("Each plot-cell-date row must match exactly one predicted interval.")
    }
    merged_rows[, observed_variable := observed_variable]
    merged_rows[, predicted_variable := predicted_variable]
    merged_rows[, observed_spatial_aggregation := "exact"]
    merged_rows[, predicted_spatial_aggregation := "exact"]
    merged_rows[, observed_temporal_aggregation := "exact"]
    merged_rows[, predicted_temporal_aggregation := "exact"]
    merged_rows[, observed_spatial_extent := PlotID]
    merged_rows[, predicted_spatial_extent := cell_id]
    merged_rows[, observed_temporal_extent := as.character(observed_date)]
    merged_rows[, predicted_temporal_extent := as.character(predicted_date)]
    merged_rows[, observed_units := "kg C ha-1"]
    merged_rows[, predicted_units := "kg C ha-1"]
    merged_rows[]
  }),
  fill = TRUE
)

if (anyNA(comparison_rows$predicted_value)) {
  stop("Some matched predicted intervals have missing biomass values.")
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
    "observed_date",
    "timestep_start_date",
    "predicted_date",
    "time_index",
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
    "predicted_value"
  )
)

fwrite(
  comparison_rows,
  file.path(
    output_dir,
    "total_tree_standing_carbon_mass_comparison_maliau_2.csv"
  )
)
