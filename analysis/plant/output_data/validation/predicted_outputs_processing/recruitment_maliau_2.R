#| ---
#| title: recruitment_maliau_2
#|
#| description: |
#|   This script calculates Virtual Ecosystem tree recruitment for every Maliau-2
#|   grid cell and model timestep. Two cell-level variables are calculated: the
#|   number of new recruits added in each timestep, standardised to an
#|   annualised count per hectare, and the number of individuals in cohorts
#|   with dbh <= 0.01 m, standardised to a count per hectare. In order to
#|   compare with validation data, the mean and standard deviation of the
#|   latter are calculated for 2012, 2015 and 2017 across the timesteps that
#|   fall within each year.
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
#|   - name: plants_cohort_data.csv
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: |
#|       Virtual Ecosystem plant cohort data including cohort identifiers, cell
#|       coordinates (cell_x, cell_y), plant functional types, DBH values,
#|       abundance, crown GPP, and timesteps.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau-2 grid geometry, cell IDs, and cell resolution.
#|   - name: compiled_configuration.toml
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: Simulation start date and update interval.
#|   - name: recruitment_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       One summary record per selected OG plot in Maliau-2, including the
#|       count of new recruits (below 1cm dbh) for each census, standardised to
#|       per hectare. The plot centroids and areas are used to match the
#|       observed plots to grid cells.
#|
#| output_files:
#|   - name: recruitment_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       Cohort recruitment records by cell and model timestep, excluding the
#|       initialisation rows of the initial cohorts. Cell-level summaries are
#|       repeated across the cohort rows of the cell and timestep. Census-year
#|       summaries are filled only on rows whose timestep falls within that year
#|       and are missing elsewhere; plot fields are missing for cells without a
#|       matched observed plot.
#|     variables:
#|       - name: cell_id
#|         type: integer
#|         units: dimensionless
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Each model timestep.
#|         description: Zero-based Virtual Ecosystem cell identifier.
#|       - name: cell_x
#|         type: numeric
#|         units: m
#|         spatial_extent: Cell centre.
#|         temporal_extent: null
#|         description: Cell centre easting in the grid CRS.
#|       - name: cell_y
#|         type: numeric
#|         units: m
#|         spatial_extent: Cell centre.
#|         temporal_extent: null
#|         description: Cell centre northing in the grid CRS.
#|       - name: cohort_id
#|         type: character
#|         units: dimensionless
#|         spatial_extent: Individual cohort within a cell.
#|         temporal_extent: null
#|         description: Virtual Ecosystem identifier for the plant cohort.
#|       - name: timestep_start_date
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Exact model timestep.
#|         description: Start date of the model timestep.
#|       - name: timestep_end_date
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Exact model timestep.
#|         description: End date of the model timestep.
#|       - name: time_index
#|         type: integer
#|         units: dimensionless
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Model timestep index.
#|         description: Zero-based Virtual Ecosystem timestep index.
#|       - name: pft_name
#|         type: character
#|         units: dimensionless
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Exact model timestep.
#|         description: Plant functional type of the cohort.
#|       - name: n_individuals
#|         type: numeric
#|         units: count
#|         spatial_extent: Individual cohort within a cell.
#|         temporal_extent: Exact model timestep.
#|         description: Number of individuals represented by the cohort.
#|       - name: dbh
#|         type: numeric
#|         units: m
#|         spatial_extent: Individual cohort within a cell.
#|         temporal_extent: Exact model timestep.
#|         description: Stem diameter at breast height of the cohort.
#|       - name: cohort_recruitment_count
#|         type: numeric
#|         units: count
#|         spatial_extent: Individual cohort within a cell.
#|         temporal_extent: Exact model timestep.
#|         description: |
#|           Number of individuals in a new recruit cohort, on the row where the
#|           cohort first appears; NA on all other rows.
#|       - name: total_recruitment_count_ha_yr
#|         type: numeric
#|         units: count ha-1 year-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Annualised model timestep.
#|         description: |
#|           Total number of new recruits across all cohorts (all PFTs), for each
#|           cell and each timestep, standardised to per hectare and annualised
#|           by the timestep duration.
#|       - name: recruitment_count_1cm_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Exact model timestep.
#|         description: |
#|           Total number of individuals in all cohorts with dbh <= 0.01 m, for
#|           each cell and each timestep, standardised to per hectare.
#|       - name: mean_recruitment_count_1cm_12_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Mean across timesteps within 2012.
#|         description: |
#|           Mean of recruitment_count_1cm_ha across the 2012 timesteps, for each
#|           cell.
#|       - name: sd_recruitment_count_1cm_12_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Standard deviation across timesteps within 2012.
#|         description: |
#|           Standard deviation of recruitment_count_1cm_ha across the 2012
#|           timesteps, for each cell.
#|       - name: mean_recruitment_count_1cm_15_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Mean across timesteps within 2015.
#|         description: |
#|           Mean of recruitment_count_1cm_ha across the 2015 timesteps, for each
#|           cell.
#|       - name: sd_recruitment_count_1cm_15_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Standard deviation across timesteps within 2015.
#|         description: |
#|           Standard deviation of recruitment_count_1cm_ha across the 2015
#|           timesteps, for each cell.
#|       - name: mean_recruitment_count_1cm_17_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Mean across timesteps within 2017.
#|         description: |
#|           Mean of recruitment_count_1cm_ha across the 2017 timesteps, for each
#|           cell.
#|       - name: sd_recruitment_count_1cm_17_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Standard deviation across timesteps within 2017.
#|         description: |
#|           Standard deviation of recruitment_count_1cm_ha across the 2017
#|           timesteps, for each cell.
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: null
#|         description: Observed plot matched to the cell; NA when unmatched.
#|
#| package_dependencies:
#|   - data.table
#|   - sf
#|   - toml
#|   - reticulate
#|
#| usage_notes: |
#|   Requires the repository uv environment (.venv) with pint, which is accessed
#|   through reticulate to convert the model update interval to days.
#|
#|   Initial cohorts are identified as cohorts with two rows at time_index 0;
#|   their initialisation rows (without whole_crown_gpp) are removed. New
#|   recruits are identified as rows of all other cohorts with dbh equal to
#|   0.002 m and without whole_crown_gpp, so this script requires updating if
#|   the starting dbh of new recruits changes in the Virtual Ecosystem.
#|
#|   recruitment_count_1cm_ha and its census-year summaries include all cohorts
#|   with dbh <= 0.01 m, to match the validation dataset. Census-year summaries
#|   only use timesteps that start and end within the year, so timesteps that
#|   cross a year boundary are excluded. total_recruitment_count_ha_yr is an
#|   annualised rate that is currently only used for plotting.
#| ---

library(data.table)
library(sf)
library(toml)
library(reticulate)

# Input files and paths -----------------------------------------------------

observed_data_path <-
  "../../../../../data/derived/plant/output_data/validation/observed_data_processing/recruitment_maliau.csv"
grid_definition_path <-
  "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"
plants_cohort_data_path <-
  "../../../../../data/scenarios/maliau/maliau_2/out/plants_cohort_data.csv"
compiled_configuration_path <-
  "../../../../../data/scenarios/maliau/maliau_2/out/compiled_configuration.toml"

# Load and validate observed data used by diagnostic figures ----------------

observed_data <- fread(observed_data_path)

# Load grid definition and model timing ------------------------------------

grid_definition <- read_toml(grid_definition_path)
site_definition <- grid_definition$Scenario$maliau_2
cell_length_m <- site_definition$res
cell_area_ha <- cell_length_m^2 / 10000

# Use the Pint-based timestep duration calculation method (requires uv set up to
# access the VE Python environment)
# Note that this is currently always 1 month = 30.4375 days
compiled_configuration <- read_toml(compiled_configuration_path)
simulation_start_date <- as.Date(
  compiled_configuration$core$timing$start_date
)
update_interval <- compiled_configuration$core$timing$update_interval
use_virtualenv("../../../../../.venv", required = TRUE)
pint <- import("pint")
ureg <- pint$UnitRegistry()
timestep_interval_in_days <-
  ureg(update_interval)$to("days")$magnitude

# Build the regular Maliau-2 cell grid --------------------------------------

grid_cells <- data.table::as.data.table(expand.grid(
  cell_x = as.numeric(
    unlist(site_definition$cell_x_centres, use.names = FALSE)
  ),
  cell_y = as.numeric(
    unlist(site_definition$cell_y_centres, use.names = FALSE)
  )
))
# Set the origin manually: use either "top-left" or "bottom-left".
cell_id_origin <- "bottom-left"

# Order coordinates from left to right within each row.
# Reverse the y order when the origin should be at the top of the grid.
grid_order <- order(
  if (cell_id_origin == "top-left") -grid_cells$cell_y else grid_cells$cell_y,
  grid_cells$cell_x
)
grid_cells$cell_id <- NA_integer_
grid_cells$cell_id[grid_order] <- seq_len(nrow(grid_cells)) - 1L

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
  grid_cells,
  geometry = st_sfc(
    Map(
      make_square,
      grid_cells$cell_x,
      grid_cells$cell_y,
      MoreArgs = list(side_length = cell_length_m)
    ),
    crs = site_definition$epsg_code
  )
)

# Match observed plot footprints to overlapping VE cells --------------------

plot_points <- st_as_sf(
  observed_data,
  coords = c("centroid_x", "centroid_y"),
  crs = 4326,
  remove = FALSE
)
# Plot coordinates are stored in WGS84; cell geometry is built in the grid's
# projected CRS so distances and plot areas are measured in metres.
plot_points <- st_transform(plot_points, site_definition$epsg_code)

# Reconstruct each plot as a square centred on its observed coordinates. The
# square side is derived from the recorded plot area, normally 25 m.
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

# Keep every plot-cell intersection because one plot may overlap multiple cells.
# Each resulting row represents one observed plot and one corresponding VE cell.
plot_cell_matches <- st_join(
  plot_polygons,
  cell_polygons[, c("cell_id", "cell_x", "cell_y")],
  join = st_intersects,
  left = FALSE
)
plot_cell_matches <- as.data.table(st_drop_geometry(plot_cell_matches))

# Diagnostic figure: verify the grid and plot-cell intersections -------------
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

# Load and filter the large VE cohort output -------------------------------
# Only the fields needed are loaded. This avoids loading the full
# plants_cohort_data.csv into memory.

column_names <- names(
  data.table::fread(plants_cohort_data_path, nrows = 0)
)
print(column_names)

required_columns <- c(
  "cell_x",
  "cell_y",
  "cohort_id",
  "pft_name",
  "time_index",
  "n_individuals",
  "whole_crown_gpp",
  "dbh"
)
plants_cohort_data <- data.table::fread(
  plants_cohort_data_path,
  select = required_columns,
  stringsAsFactors = FALSE,
  check.names = FALSE
)

# Add cell_id here based on the mapping earlier
plants_cohort_data$cell_id <- grid_cells$cell_id[
  match(
    paste(plants_cohort_data$cell_x, plants_cohort_data$cell_y),
    paste(grid_cells$cell_x, grid_cells$cell_y)
  )
]

# Add PlotID
plants_cohort_data$PlotID <- plot_cell_matches$PlotID[
  match(plants_cohort_data$cell_id, plot_cell_matches$cell_id)
]

#####

# To calculate recruitment, we first define the new recruit cohorts.
# The non-new recruit cohorts are those that have their cohort_id occur twice
# during timestep = 0.

cohort_rows_at_start <- plants_cohort_data[time_index == 0, .N, by = cohort_id]
table(cohort_rows_at_start$N)

initial_cohorts <- cohort_rows_at_start[N == 2, cohort_id]
total_cohorts <- unique(plants_cohort_data$cohort_id)

recruit_cohorts <- total_cohorts[!(total_cohorts %in% initial_cohorts)]

# Given the available validation dataset, what we want is to have a count of
# recruits <= 1cm dbh for every cell and timestep, then standardise this to per
# hectare. Later on, we will then take the average across all the timesteps
# within each of the respective census years (2012 - 2015 - 2017).

# Hence, first calculate the overall cohort recruitment (new recruits per hectare).
# We do this by applying the filters of dbh = 0.002 since all new recruits are
# assigned this tiny dbh, as well as whole_crown_gpp being 0 because all new
# recruits won't have a value for this until the next timestep. The latter filter
# is just to avoid that a new recruit cohort would shrink below 0.002 dbh and then
# increase again to 0.002 dbh - which would count as recruitment again - so by
# applying this additional filter we can avoid this from happening.
# This is mostly used for plotting.
plants_cohort_data$cohort_recruitment_count <- NA

plants_cohort_data$cohort_recruitment_count[
  plants_cohort_data$cohort_id %in%
    recruit_cohorts &
    plants_cohort_data$dbh == 0.002 &
    is.na(plants_cohort_data$whole_crown_gpp)
] <-
  plants_cohort_data$n_individuals[
    plants_cohort_data$cohort_id %in%
      recruit_cohorts &
      plants_cohort_data$dbh == 0.002 &
      is.na(plants_cohort_data$whole_crown_gpp)
  ]

# Then standardise this variable to an total annualised value per hectare (total across all pfts).
plants_cohort_data[,
  total_recruitment_count_ha_yr := sum(cohort_recruitment_count, na.rm = TRUE) /
    cell_area_ha /
    (timestep_interval_in_days / 365.25),
  by = .(cell_id, time_index)
]

# Next, we calculate recruitment_count_1cm_ha which represents the recruits
# that are still <= 1cm dbh. Note that this can contain cohorts initially
# generated in different timesteps, as they will be included here until the cohort
# outgrows this 1cm dbh threshold.

# The initial cohorts have two rows at timestep 0 (initialisation and end of
# timestep). Leave out the initialisation rows so they are not counted twice.
# Actually, at this point we nog longer need the initialisation rows at all,
# so we can just exclude them from plants_cohort_data.
# New recruits also lack whole_crown_gpp on their first row, so restrict the
# removal to the initial cohorts.
plants_cohort_data <- plants_cohort_data[
  !(cohort_id %in% initial_cohorts & time_index == 0 & is.na(whole_crown_gpp))
]

plants_cohort_data[,
  recruitment_count_1cm_ha := sum(n_individuals[dbh <= 0.01], na.rm = TRUE) /
    cell_area_ha,
  by = .(cell_id, time_index)
]

# Before calculating the mean for each census year, add timestep start and end date.
plants_cohort_data[,
  timestep_start_date := simulation_start_date +
    time_index * timestep_interval_in_days
]
plants_cohort_data[,
  timestep_end_date := simulation_start_date +
    (time_index + 1) * timestep_interval_in_days
]

# Then start with 2012.
# For every cell, calculate the mean and sd of recruitment_count_1cm_ha across
# the timesteps of 2012. The steps are:
#
# 1. Select the rows of timesteps that fall entirely within 2012. A timestep
#    counts when it starts on or after 1 January 2012 and ends no later than
#    midnight at the start of 1 January 2013. The dates carry the time of day
#    as a fraction, so the end is compared with 1 January 2013 rather than
#    31 December 2012 (a timestep ending on the evening of 31 December would
#    otherwise be dropped).
# 2. Group the selected rows by cell, so each cell gets its own mean and sd.
# 3. recruitment_count_1cm_ha is a total per cell and timestep that is repeated
#    on every cohort row. Keep only the first row of each timestep
#    (`!duplicated(time_index)`), so that each timestep contributes one value
#    regardless of how many cohorts the cell contains.
# 4. Take the mean and sd of those values. The sd describes the variation
#    between the timesteps of the year within a cell.
# 5. Write both results to every selected row of the cell. Rows of timesteps
#    outside 2012 are left as NA.
plants_cohort_data[
  timestep_start_date >= as.Date("2012-01-01") &
    timestep_end_date <= as.Date("2013-01-01"),
  c(
    "mean_recruitment_count_1cm_12_ha",
    "sd_recruitment_count_1cm_12_ha"
  ) := {
    timestep_counts <- recruitment_count_1cm_ha[!duplicated(time_index)]
    .(mean(timestep_counts), sd(timestep_counts))
  },
  by = cell_id
]

# Then repeat for 2015.
plants_cohort_data[
  timestep_start_date >= as.Date("2015-01-01") &
    timestep_end_date <= as.Date("2016-01-01"),
  c(
    "mean_recruitment_count_1cm_15_ha",
    "sd_recruitment_count_1cm_15_ha"
  ) := {
    timestep_counts <- recruitment_count_1cm_ha[!duplicated(time_index)]
    .(mean(timestep_counts), sd(timestep_counts))
  },
  by = cell_id
]

# Then repeat for 2017.
plants_cohort_data[
  timestep_start_date >= as.Date("2017-01-01") &
    timestep_end_date <= as.Date("2018-01-01"),
  c(
    "mean_recruitment_count_1cm_17_ha",
    "sd_recruitment_count_1cm_17_ha"
  ) := {
    timestep_counts <- recruitment_count_1cm_ha[!duplicated(time_index)]
    .(mean(timestep_counts), sd(timestep_counts))
  },
  by = cell_id
]

# Basic plots

plot(
  recruitment_count_1cm_ha ~ time_index,
  data = plants_cohort_data[plants_cohort_data$cell_id == 0]
)

plot(
  mean_recruitment_count_1cm_12_ha ~ time_index,
  data = plants_cohort_data[plants_cohort_data$cell_id == 0]
)
plot(
  mean_recruitment_count_1cm_15_ha ~ time_index,
  data = plants_cohort_data[plants_cohort_data$cell_id == 0]
)
plot(
  mean_recruitment_count_1cm_17_ha ~ time_index,
  data = plants_cohort_data[plants_cohort_data$cell_id == 0]
)

#####

# Final cleanup and save file

predicted_data <- plants_cohort_data

# Subset based on what's needed for comparison, for now all columns and rows are
# kept.

names(predicted_data)
output_columns <- c(
  "cell_id",
  "cell_x",
  "cell_y",
  "time_index",
  "timestep_start_date",
  "timestep_end_date",
  "cohort_id",
  "pft_name",
  "n_individuals",
  #"whole_crown_gpp",
  "dbh",
  "PlotID",
  "cohort_recruitment_count",
  "total_recruitment_count_ha_yr",
  #"recruitment_count_1cm",
  "recruitment_count_1cm_ha",
  "mean_recruitment_count_1cm_12_ha",
  "sd_recruitment_count_1cm_12_ha",
  "mean_recruitment_count_1cm_15_ha",
  "sd_recruitment_count_1cm_15_ha",
  "mean_recruitment_count_1cm_17_ha",
  "sd_recruitment_count_1cm_17_ha"
)

predicted_data <- predicted_data[, output_columns, with = FALSE]

output_dir <-
  "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
data.table::fwrite(
  predicted_data,
  file.path(output_dir, "recruitment_maliau_2.csv")
)
