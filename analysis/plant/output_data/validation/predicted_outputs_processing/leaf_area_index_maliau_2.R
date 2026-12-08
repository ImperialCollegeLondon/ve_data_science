#| ---
#| title: leaf_area_index_maliau_2
#|
#| description: |
#|   Calculates tree canopy leaf area index (LAI) from Virtual Ecosystem array
#|   variable outputs for the Maliau 2 scenario. Layer-level LAI is summed
#|   across the canopy layers to give the total tree LAI per cell and timestep.
#|   In order to compare with validation data, a single mean and standard
#|   deviation of tree LAI are calculated across the timesteps that fall within
#|   2012-2013 and across the cells that overlap an observed plot. The observed
#|   value is a mean across plots, so the prediction is pooled in the same way.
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
#|   - name: model_data.nc
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: |
#|       Virtual Ecosystem array variable outputs containing leaf area index
#|       per cell, layer and timestep, with cell coordinates, layer indices and
#|       timestep indices.
#|   - name: compiled_configuration.toml
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: Simulation start date and update interval.
#|   - name: leaf_area_index_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       Observed plot identifiers, centroid coordinates and plot area, used to
#|       select the cells that overlap an observed plot.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau-2 cell resolution and CRS used to build cell polygons.
#|
#| output_files:
#|   - name: leaf_area_index_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       Tree canopy leaf area index in m2 m-2. There is one row per cell and
#|       timestep. Mean and sd columns hold one pooled value and are `NA`
#|       outside 2012-2013 and for cells without an observed plot. The
#|       standard deviation describes variability between the pooled cells and
#|       timesteps, not prediction uncertainty.
#|     variables:
#|       - name: cell_id
#|         type: integer
#|         units: dimensionless
#|         description: VE spatial cell identifier.
#|       - name: cell_x
#|         type: numeric
#|         units: m
#|         spatial_extent: Cell centre.
#|         description: Cell centre easting in the grid CRS.
#|       - name: cell_y
#|         type: numeric
#|         units: m
#|         spatial_extent: Cell centre.
#|         description: Cell centre northing in the grid CRS.
#|       - name: time_index
#|         type: integer
#|         units: dimensionless
#|         description: Zero-based Virtual Ecosystem timestep index.
#|       - name: timestep_start_date
#|         type: date
#|         units: ISO 8601 date
#|         description: Start date of the model timestep.
#|       - name: timestep_end_date
#|         type: date
#|         units: ISO 8601 date
#|         description: End date of the model timestep.
#|       - name: units
#|         type: character
#|         units: dimensionless
#|         description: Units for tree leaf area index and its summaries.
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: Matched observed plot, if present.
#|         description: Observed plot that overlaps the cell; NA when unmatched.
#|       - name: tree_leaf_area_index
#|         type: numeric
#|         units: m2 m-2
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single model timestep.
#|         description: |
#|           Leaf area index summed across the canopy layers (layers 1 to 10)
#|           in this cell and timestep.
#|       - name: mean_tree_leaf_area_index_12_13
#|         type: numeric
#|         units: m2 m-2
#|         spatial_extent: Pooled across the cells that overlap an observed plot.
#|         temporal_extent: Pooled across timesteps within 2012-2013.
#|         description: |
#|           Mean tree leaf area index pooled across the cells that overlap an
#|           observed plot and the 2012-2013 timesteps, counting each cell and
#|           timestep once. NA outside that period and for other cells.
#|       - name: sd_tree_leaf_area_index_12_13
#|         type: numeric
#|         units: m2 m-2
#|         spatial_extent: Pooled across the cells that overlap an observed plot.
#|         temporal_extent: Pooled across timesteps within 2012-2013.
#|         description: |
#|           Standard deviation of tree leaf area index pooled across the cells
#|           that overlap an observed plot and the 2012-2013 timesteps. NA
#|           outside that period and for other cells.
#|
#| package_dependencies:
#|   - data.table
#|   - ncdf4
#|   - sf
#|   - toml
#|   - reticulate
#|
#| usage_notes: |
#|   Requires the repository uv environment (.venv) with pint, which is accessed
#|   through reticulate to convert the model update interval to days. Run
#|   leaf_area_index_maliau.R first, as its output is used to select cells.
#|   Tree leaf area index is the sum of the canopy layers (layers 1 to 10); in
#|   this run only layers 1 and 2 hold values. The surface layer (layer 11,
#|   0.1 m) also holds leaf area index values but is excluded.
#|   The observed value is a mean across plots, so the predicted mean and sd
#|   are pooled across the cells that overlap an observed plot, not calculated
#|   per cell and not across the entire grid. Each plot is rebuilt as a square
#|   from its centroid and plot area (25 m by 25 m) and matched to every cell
#|   it overlaps, so a plot on a cell boundary contributes more than one cell.
#|   A cell that overlaps more than one plot is counted once.
#|   The 2012-2013 period is an assumption. The dates of the leaf area index
#|   measurements in the validation source are unclear, but its other
#|   measurements are reported for 2012-2013.
#|   Only timesteps that start and end within 2012-2013 are used.
#| ---

library(data.table)
library(sf)
library(toml)
library(reticulate)
library(ncdf4)

model_data_path <- "../../../../../data/scenarios/maliau/maliau_2/out/model_data.nc"
observed_data_path <- "../../../../../data/derived/plant/output_data/validation/observed_data_processing/leaf_area_index_maliau.csv"
grid_definition_path <- "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"

output_dir <- "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

compiled_configuration_path <- "../../../../../data/scenarios/maliau/maliau_2/out/compiled_configuration.toml"
compiled_configuration <- toml::read_toml(compiled_configuration_path)
simulation_start_date <- as.Date(
  compiled_configuration$core$timing$start_date
)

# Define simulation timestep duration (days) and cell area (ha) for standardisation.
cell_area_m2 <- compiled_configuration$core$grid$cell_area
cell_area_ha <- cell_area_m2 / 10000

# Load the update interval from the config
update_interval <- compiled_configuration$core$timing$update_interval

# Use the repository Python environment for pint. This environment is managed by
# uv and includes the repository's dev group, so this pulls the installed
# virtual_ecosystem version rather than another Python environment.
# required = TRUE : R must find and use that environment.
# If it cannot, the script stops with an error instead of silently choosing
# another Python installation.
use_virtualenv("../../../../../.venv", required = TRUE)

# Import pint and create a unit registry
pint <- import("pint")
ureg <- pint$UnitRegistry()

# Use pint to convert to days and extract the magnitude
# ureg(update_interval_str) creates a Quantity object
# .to("days") converts it
# .magnitude extracts the numeric value
update_interval_in_days <- ureg(update_interval)$to("days")$magnitude

# Load the NetCDF data and extract relevant variables and dimensions
model_data_nc <- nc_open(model_data_path)

output_variables <- model_data_nc$var[
  startsWith(names(model_data_nc$var), "outputs/")
]
output_dimensions <- model_data_nc$dim[
  startsWith(names(model_data_nc$dim), "outputs/")
]

print(names(output_variables))
print(names(output_dimensions))

# Read the coordinate axes used by the output arrays.
time_index <- ncvar_get(model_data_nc, "outputs/time_index")
x <- ncvar_get(model_data_nc, "outputs/x")
y <- ncvar_get(model_data_nc, "outputs/y")
pft <- ncvar_get(model_data_nc, "outputs/pft")
element <- ncvar_get(model_data_nc, "outputs/element")
layers <- ncvar_get(model_data_nc, "outputs/layers")
groundwater_layers <- ncvar_get(model_data_nc, "outputs/groundwater_layers")

# Create a lookup from each y/x position to its bottom-left-origin cell ID.
grid_coordinates <- expand.grid(x = x, y = y)
grid_order <- order(grid_coordinates$y, grid_coordinates$x)
grid_coordinates$cell_id <- NA_integer_
grid_coordinates$cell_id[grid_order] <- seq_len(nrow(grid_coordinates)) - 1L

# Plot the grid to verify
plot(
  grid_coordinates$x,
  grid_coordinates$y,
  pch = 16,
  xlab = "x coordinate (m)",
  ylab = "y coordinate (m)",
  asp = 1
)
text(
  grid_coordinates$x,
  grid_coordinates$y,
  labels = grid_coordinates$cell_id,
  pos = 3,
  cex = 0.7
)

# Read the leaf area index arrays before closing the NetCDF file.
leaf_area_index <- ncvar_get(
  model_data_nc,
  "outputs/leaf_area_index"
)
# Print the dimension order of the stored array, to confirm the order that the
# long-format conversion below relies on (x, y, layers, time_index).
print(sapply(
  model_data_nc$var[["outputs/leaf_area_index"]]$dim,
  function(dimension) dimension$name
))
nc_close(model_data_nc)

# Check the dimensions of leaf_area_index
# It has x, y, layers and time_index
str(leaf_area_index)
#  num [1:10, 1:10, 1:14, 1:132]

# Convert the array to long format, with one row per cell, layer and timestep.
# expand.grid varies its first argument fastest, matching the order in which
# as.vector() unrolls the array: x first, then y, then layers, then time_index.
array_indices <- expand.grid(
  x_index = seq_along(x),
  y_index = seq_along(y),
  layer_index = seq_along(layers),
  time_index = time_index
)

leaf_area_index_long <- data.table::data.table(
  x = x[array_indices$x_index],
  y = y[array_indices$y_index],
  layer = layers[array_indices$layer_index],
  time_index = array_indices$time_index,
  leaf_area_index = as.vector(leaf_area_index)
)
leaf_area_index_long$cell_id <- grid_coordinates$cell_id[
  match(
    paste(leaf_area_index_long$x, leaf_area_index_long$y),
    paste(grid_coordinates$x, grid_coordinates$y)
  )
]
if (anyNA(leaf_area_index_long$cell_id)) {
  stop(
    "Some leaf area index coordinates do not match the Maliau-2 grid definition."
  )
}

# Note that the NetCDF y axis is stored north-to-south, while cell IDs start at
# the bottom-left. Here, cell 0's y coordinate is at array index 10, not index 1.
# See the example below, for the second layer in the first timestep:
leaf_area_index_long$leaf_area_index[
  leaf_area_index_long$cell_id == 0 &
    leaf_area_index_long$layer == layers[2] &
    leaf_area_index_long$time_index == 0
]

leaf_area_index[1, 10, 2, 1]

# Add the start and end date of each timestep, based on time_index and the
# timestep duration
leaf_area_index_long[,
  timestep_start_date := simulation_start_date +
    time_index * update_interval_in_days
]
leaf_area_index_long[,
  timestep_end_date := simulation_start_date +
    (time_index + 1) * update_interval_in_days
]

# Rename columns
names(leaf_area_index_long)[
  names(leaf_area_index_long) == "x"
] <- "cell_x"
names(leaf_area_index_long)[
  names(leaf_area_index_long) == "y"
] <- "cell_y"
leaf_area_index_long$units <- "m2 m-2"

# Then, calculate the tree LAI by summing the canopy layers 1-10. In this run
# only layers 1 and 2 are filled. Layer 0 (above canopy) holds no leaf area and
# layer 11 (surface, 0.1 m) is left out so the sum covers the canopy only.
leaf_area_index_long[,
  tree_leaf_area_index := sum(leaf_area_index[layer %in% 1:10], na.rm = TRUE),
  by = .(cell_id, time_index)
]

# Next, calculate the mean across timesteps that fall within years 2012-2013,
# as the validation data is representative for this period. To be honest, it's
# hard to figure out when exactly the photos for LAI were taken, but the other
# measurements are reported between 2012-2013 so it is highly likely that the
# LAI was collected during this same period.

# The observed leaf area index is a mean across plots, so the predicted value
# is pooled across the cells that those plots overlap (not per cell, and not
# across the entire grid). First find those cells.
observed_data <- data.table::fread(observed_data_path)
grid_definition <- toml::read_toml(grid_definition_path)
site_definition <- grid_definition$Scenario$maliau_2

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

cell_polygons <- st_sf(
  grid_coordinates,
  geometry = st_sfc(
    Map(
      make_square,
      grid_coordinates$x,
      grid_coordinates$y,
      MoreArgs = list(side_length = site_definition$res)
    ),
    crs = site_definition$epsg_code
  )
)

# Plot coordinates are stored in WGS84; the cells use the grid's projected CRS.
plot_points <- st_as_sf(
  observed_data,
  coords = c("centroid_x", "centroid_y"),
  crs = 4326,
  remove = FALSE
)
plot_points <- st_transform(plot_points, site_definition$epsg_code)

# Reconstruct each plot as a square centred on its observed coordinates. The
# square side is derived from the recorded plot area (25 m).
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

# Keep every plot-cell intersection because one plot may overlap multiple
# cells. Each resulting row is one observed plot and one cell it overlaps.
plot_cell_matches <- as.data.table(st_drop_geometry(st_join(
  plot_polygons,
  cell_polygons[, "cell_id"],
  join = st_intersects,
  left = FALSE
)))
print(plot_cell_matches[, .(PlotID, cell_id)])

# Add PlotID to the cells that overlap a plot; all other cells are left as NA.
# A cell that overlaps more than one plot keeps the first PlotID only, which
# does not matter here because each cell is counted once in the pooled mean.
leaf_area_index_long$PlotID <- plot_cell_matches$PlotID[
  match(leaf_area_index_long$cell_id, plot_cell_matches$cell_id)
]

# Then calculate one pooled mean and sd. The steps are:
#
# 1. Select the rows of cells that overlap an observed plot (PlotID is not NA)
#    and of timesteps that fall within 2012-2013. A timestep is used when it
#    starts on or after 1 January 2012 and ends no later than midnight at the
#    start of 1 January 2014.
# 2. The cell value is repeated on every layer row, so keep one value per cell
#    and timestep.
# 3. Take the mean and sd across all of those cell-timestep values at once.
#    There is no grouping, so this gives a single mean and sd for the whole
#    comparison. The sd describes the variation between the selected cells and
#    between the timesteps.
# 4. Write both results to every selected row. All other rows are left as NA.
leaf_area_index_long[
  !is.na(PlotID) &
    timestep_start_date >= as.Date("2012-01-01") &
    timestep_end_date <= as.Date("2014-01-01"),
  c(
    "mean_tree_leaf_area_index_12_13",
    "sd_tree_leaf_area_index_12_13"
  ) := {
    cell_timestep_values <- tree_leaf_area_index[
      !duplicated(paste(cell_id, time_index))
    ]
    .(mean(cell_timestep_values), sd(cell_timestep_values))
  }
]

# Clean up file and save
names(leaf_area_index_long)
leaf_area_index_long <- leaf_area_index_long[,
  c(
    "cell_id",
    "cell_x",
    "cell_y",
    "PlotID",
    "time_index",
    "timestep_start_date",
    "timestep_end_date",
    "units",
    "tree_leaf_area_index",
    "mean_tree_leaf_area_index_12_13",
    "sd_tree_leaf_area_index_12_13"
  ),
  with = FALSE
]

leaf_area_index_long <- unique(leaf_area_index_long)

write.csv(
  leaf_area_index_long,
  file.path(
    output_dir,
    "leaf_area_index_maliau_2.csv"
  ),
  row.names = FALSE
)
