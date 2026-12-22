#| ---
#| title: dbh_growth_comparison_maliau_2
#|
#| description: |
#|   Compares observed plot-level and Virtual Ecosystem cell-level DBH growth
#|   and basal area for Maliau-2. Each row represents one plot, one matched
#|   cell, and one mapped census interval or census date.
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
#|   - name: dbh_growth_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       Observed plot DBH growth means and SDs, basal areas, coordinates,
#|       plot areas, and census dates.
#|   - name: dbh_growth_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       VE cell and timestep DBH growth summaries and basal areas, including
#|       census-matched interval and date values.
#|   - name: dbh_growth_mapping_maliau_2.yml
#|     path: analysis/plant/output_data/validation/variable_mapping
#|     description: |
#|       Observed-to-predicted variable and date mappings.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: |
#|       Maliau-2 grid geometry and cell dimensions.
#|
#| output_files:
#|   - name: dbh_growth_comparison_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/comparisons
#|     description: |
#|       Observed and predicted DBH growth and basal area comparisons, with
#|       dates, units and available between-tree growth SDs.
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
#|   master_predicted_outputs_processing.R; the predicted processing workflow
#|   uses observed metadata. Observed and predicted values are linked by
#|   PlotID; census matching is performed in the predicted processing script.
#|   The predicted file links each cell to one plot, so unmatched observed
#|   plots are dropped.
#|   Growth SDs describe variation between trees, not uncertainty in the mean.
#|   Basal area comparisons use the predicted date specified in the mapping.
#|   Spatial aggregation is exact for both variables. Temporal aggregation is
#|   pooled for DBH growth and exact for basal area for both datasets. Model
#|   timestep boundaries do not necessarily match the census dates.
#| ---

library(data.table)
library(sf)
library(toml)
library(yaml)

observed_data_file <-
  "../../../../../data/derived/plant/output_data/validation/observed_data_processing/dbh_growth_maliau.csv"
predicted_data_file <-
  "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing/dbh_growth_maliau_2.csv"
mapping_file <-
  "../variable_mapping/dbh_growth_mapping_maliau_2.yml"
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

observed_data[, Date_2011 := as.Date(Date_2011)]
observed_data[, Date_2014 := as.Date(Date_2014)]
observed_data[, Date_2015 := as.Date(Date_2015)]
observed_data[, Date_2017 := as.Date(Date_2017)]
observed_data[, Date_2019 := as.Date(Date_2019)]

names(predicted_data)

#####

# Add figure showing plots in maliau_2 grid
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
dev.off()

#####

# Subset predicted data to observed plots only
plot_cell_ids <- unique(observed_data$PlotID)
predicted_data <- predicted_data[predicted_data$PlotID %in% plot_cell_ids, ]

# Build one row per plot, matched cell, and mapped variable. The census dates
# are already matched in the predicted processing, so values are linked by
# plot rather than by date here.
predicted_cells <- unique(predicted_data[, .(PlotID, cell_id, cell_x, cell_y)])
unmatched_plots <- setdiff(observed_data$PlotID, predicted_cells$PlotID)
if (length(unmatched_plots) > 0) {
  warning(
    "Observed plots without a predicted cell: ",
    paste(unmatched_plots, collapse = ", ")
  )
}

comparison_rows <- rbindlist(
  lapply(mapping, function(mapping_entry) {
    observed_variable <- mapping_entry$observed$variable
    predicted_variable <- mapping_entry$predicted$variable
    observed_sd_variable <- mapping_entry$observed$sd_variable
    predicted_sd_variable <- mapping_entry$predicted$sd_variable
    observed_date_variable <- mapping_entry$observed$date_variable

    if (is.null(observed_date_variable)) {
      # The mapped growth variable contains the two-digit census years.
      period <- regmatches(
        predicted_variable,
        regexpr("[0-9]{2}_[0-9]{2}", predicted_variable)
      )
      if (length(period) != 1L) {
        stop("Cannot identify the census period for ", predicted_variable)
      }
      census_years <- strsplit(period, "_")[[1]]
      observed_start_date_variable <- paste0("Date_20", census_years[1])
      observed_end_date_variable <- paste0("Date_20", census_years[2])
      variable_units <- "mm year-1"

      # Growth covers a census interval, so both temporal labels are pooled.
      observed_temporal_label <- "pooled"
      predicted_temporal_label <- "pooled"

      # Interval values are repeated on all timesteps in the interval.
      predicted_summary <- predicted_data[
        !is.na(get(predicted_variable)),
        .(
          predicted_start_date = min(timestep_start_date),
          predicted_end_date = max(timestep_end_date),
          predicted_value = get(predicted_variable)[1],
          predicted_sd = if (is.null(predicted_sd_variable)) {
            NA_real_
          } else {
            get(predicted_sd_variable)[1]
          }
        ),
        by = .(PlotID, cell_id)
      ]
    } else {
      period <- sub("^Date_", "", observed_date_variable)
      observed_start_date_variable <- observed_date_variable
      observed_end_date_variable <- observed_date_variable
      predicted_date_variable <- mapping_entry$predicted$date_variable
      variable_units <- "m2 ha-1"

      # Basal area uses one census date or model timestep, so labels are exact.
      observed_temporal_label <- "exact"
      predicted_temporal_label <- "exact"

      # Basal area is available on the single census-matched timestep.
      predicted_summary <- predicted_data[
        !is.na(get(predicted_variable)),
        .(
          PlotID,
          cell_id,
          predicted_start_date = get(predicted_date_variable),
          predicted_end_date = get(predicted_date_variable),
          predicted_value = get(predicted_variable),
          predicted_sd = if (is.null(predicted_sd_variable)) {
            NA_real_
          } else {
            get(predicted_sd_variable)
          }
        )
      ]
      if (anyDuplicated(predicted_summary[, .(PlotID, cell_id)])) {
        stop("Multiple census timesteps found for ", predicted_variable)
      }
    }

    # Keep every cell-plot combination, including missing period values.
    predicted_rows <- merge(
      predicted_cells,
      predicted_summary,
      by = c("PlotID", "cell_id"),
      all.x = TRUE
    )
    observed_rows <- observed_data[,
      .(
        PlotID,
        plot_x = centroid_x,
        plot_y = centroid_y,
        observed_start_date = get(observed_start_date_variable),
        observed_end_date = get(observed_end_date_variable),
        observed_value = get(observed_variable),
        observed_sd = if (is.null(observed_sd_variable)) {
          NA_real_
        } else {
          get(observed_sd_variable)
        }
      )
    ]

    merged_rows <- merge(observed_rows, predicted_rows, by = "PlotID")
    merged_rows[, period := period]
    merged_rows[, observed_variable := observed_variable]
    merged_rows[, predicted_variable := predicted_variable]
    merged_rows[, observed_spatial_aggregation := "exact"]
    merged_rows[, predicted_spatial_aggregation := "exact"]
    merged_rows[, observed_temporal_aggregation := observed_temporal_label]
    merged_rows[, predicted_temporal_aggregation := predicted_temporal_label]
    merged_rows[, observed_spatial_extent := PlotID]
    merged_rows[, predicted_spatial_extent := cell_id]
    merged_rows[,
      observed_temporal_extent := if (is.null(observed_date_variable)) {
        paste(observed_start_date, "to", observed_end_date)
      } else {
        as.character(observed_end_date)
      }
    ]
    merged_rows[,
      predicted_temporal_extent := if (is.null(observed_date_variable)) {
        fifelse(
          is.na(predicted_start_date) | is.na(predicted_end_date),
          NA_character_,
          paste(predicted_start_date, "to", predicted_end_date)
        )
      } else {
        as.character(predicted_end_date)
      }
    ]
    merged_rows[, observed_units := variable_units]
    merged_rows[, predicted_units := variable_units]
    merged_rows[]
  }),
  fill = TRUE
)

if (anyNA(comparison_rows$predicted_value)) {
  warning("Some plot-cell rows have no predicted growth or basal area value.")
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
    "observed_sd",
    "predicted_value",
    "predicted_sd"
  )
)

fwrite(
  comparison_rows,
  file.path(output_dir, "dbh_growth_comparison_maliau_2.csv")
)
