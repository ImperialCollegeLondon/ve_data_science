#| ---
#| title: dbh_growth_maliau_2
#|
#| description: |
#|   Calculates abundance-weighted DBH growth and basal area for the initial
#|   tree cohort in Maliau 2 grid cells. It excludes recruits and cohorts below
#|   10 cm DBH, annualises timestep and census-interval growth, and standardises
#|   basal area per hectare. It also matches observed plots to grid cells for
#|   census-date comparisons.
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
#|       Virtual Ecosystem cohort output containing cohort IDs, cell coordinates,
#|       PFT, DBH, DBH increments, abundance, crown GPP and timestep indices.
#|       Cell IDs are assigned in this script from the grid coordinates.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: |
#|       Maliau 2 grid geometry, coordinate vectors, CRS and cell resolution.
#|       Used to assign zero-based cell IDs, create cell polygons and calculate
#|       cell area for basal-area standardisation.
#|   - name: compiled_configuration.toml
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: |
#|       Compiled simulation configuration. Supplies the start date, cell area
#|       and update interval used to date and annualise model timesteps.
#|   - name: dbh_growth_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       Observed plot-level DBH growth and basal area, with plot coordinates,
#|       area and census dates. Used to match OG plots to overlapping model cells
#|       and to define census intervals.
#|
#| output_files:
#|   - name: dbh_growth_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       Cell-level annualised mean DBH growth, its standard deviation and total
#|       basal area at each timestep, with census-interval growth summaries and
#|       census-date basal area for cells matched to observed plots.
#|       Basal area includes only selected initial cohorts; cells without
#|       qualifying cohorts have no output rows.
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
#|         type: numeric
#|         units: dimensionless
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Model timestep index.
#|         description: Zero-based Virtual Ecosystem timestep index.
#|       - name: mean_dbh_growth_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Annualised model timestep.
#|         description: |
#|           The mean annualised dbh growth across PFTs, weighted by cohort
#|           abundance, for each cell and each timestep.
#|       - name: sd_dbh_growth_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Single Maliau-2 grid cell.
#|         temporal_extent: Annualised model timestep.
#|         description: |
#|           Sample standard deviation of tree growth rates, weighted by cohort
#|           abundance, for each cell and timestep.
#|       - name: basal_area_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: Single Maliau-2 grid cell, standardised to one hectare.
#|         temporal_extent: Each model timestep.
#|         description: |
#|           Total basal area of selected initial cohorts across PFTs, standardised
#|           per hectare, for each cell and each timestep.
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: null
#|         description: Observed plot matched to the cell; NA when unmatched.
#|       - name: Date_2011
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: 2011 census date.
#|         description: Plot-specific 2011 census date.
#|       - name: Date_2014
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: 2014 census date.
#|         description: Plot-specific 2014 census date.
#|       - name: Date_2015
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: 2015 census date.
#|         description: Plot-specific 2015 census date.
#|       - name: Date_2017
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: 2017 census date.
#|         description: Plot-specific 2017 census date.
#|       - name: Date_2019
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: Matched observed plot, if present.
#|         temporal_extent: 2019 census date.
#|         description: Plot-specific 2019 census date.
#|       - name: mean_dbh_growth_11_14_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2011 to 2014 census interval.
#|         description: Mean annualised cell-level DBH growth across the interval.
#|       - name: sd_dbh_growth_11_14_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2011 to 2014 census interval.
#|         description: Standard deviation of surviving trees' interval growth rates.
#|       - name: mean_dbh_growth_14_15_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2014 to 2015 census interval.
#|         description: Mean annualised cell-level DBH growth across the interval.
#|       - name: sd_dbh_growth_14_15_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2014 to 2015 census interval.
#|         description: Standard deviation of surviving trees' interval growth rates.
#|       - name: mean_dbh_growth_15_17_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2015 to 2017 census interval.
#|         description: Mean annualised cell-level DBH growth across the interval.
#|       - name: sd_dbh_growth_15_17_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2015 to 2017 census interval.
#|         description: Standard deviation of surviving trees' interval growth rates.
#|       - name: mean_dbh_growth_17_19_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2017 to 2019 census interval.
#|         description: Mean annualised cell-level DBH growth across the interval.
#|       - name: sd_dbh_growth_17_19_mm_yr
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: Matched cell and observed plot.
#|         temporal_extent: Timesteps spanning the 2017 to 2019 census interval.
#|         description: Standard deviation of surviving trees' interval growth rates.
#|       - name: basal_area_2011_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: Matched cell, standardised to one hectare.
#|         temporal_extent: Timestep containing the 2011 census date.
#|         description: Basal area of selected initial cohorts at the matched timestep.
#|       - name: basal_area_2014_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: Matched cell, standardised to one hectare.
#|         temporal_extent: Timestep containing the 2014 census date.
#|         description: Basal area of selected initial cohorts at the matched timestep.
#|       - name: basal_area_2015_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: Matched cell, standardised to one hectare.
#|         temporal_extent: Timestep containing the 2015 census date.
#|         description: Basal area of selected initial cohorts at the matched timestep.
#|       - name: basal_area_2017_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: Matched cell, standardised to one hectare.
#|         temporal_extent: Timestep containing the 2017 census date.
#|         description: Basal area of selected initial cohorts at the matched timestep.
#|       - name: basal_area_2019_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: Matched cell, standardised to one hectare.
#|         temporal_extent: Timestep containing the 2019 census date.
#|         description: Basal area of selected initial cohorts at the matched timestep.
#|
#| package_dependencies:
#|   - data.table
#|   - sf
#|   - toml
#|   - reticulate
#|
#| usage_notes: |
#|   Run from this script's directory or through
#|   master_predicted_outputs_processing.R because paths are relative. Initial
#|   cohorts are identified from timestep-zero rows with DBH >= 0.1 m; new
#|   recruits and initialisation rows are excluded from growth calculations.
#|   Interval growth sums cohort delta_dbh over timesteps ending after the first
#|   census date and on or before the second, then annualises and weights by
#|   surviving abundance at the interval end. Export rounding and model DBH
#|   limits can make summed increments differ from observed DBH change. The SD
#|   describes variation between trees. Each cell is linked to its first
#|   intersecting observed plot; unmatched cells have missing plot-specific
#|   values. The repository .venv must be available to reticulate with Pint
#|   installed (provision the environment with uv).
#| ---

library(data.table)
library(sf)
library(toml)
library(reticulate)

# Input files and paths -----------------------------------------------------

observed_data_path <-
  "../../../../../data/derived/plant/output_data/validation/observed_data_processing/dbh_growth_maliau.csv"
grid_definition_path <-
  "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"
plants_cohort_data_path <-
  "../../../../../data/scenarios/maliau/maliau_2/out/plants_cohort_data.csv"
compiled_configuration_path <-
  "../../../../../data/scenarios/maliau/maliau_2/out/compiled_configuration.toml"

# Load and validate observed data used by diagnostic figures ----------------

observed_data <- fread(observed_data_path)
observed_data[, Date_2011 := as.Date(Date_2011)]
observed_data[, Date_2014 := as.Date(Date_2014)]
observed_data[, Date_2015 := as.Date(Date_2015)]
observed_data[, Date_2017 := as.Date(Date_2017)]
observed_data[, Date_2019 := as.Date(Date_2019)]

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
# Only the fields needed for the standing-mass calculation are loaded. This
# avoids loading the full plants_cohort_data.csv into memory.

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
  "dbh_value",
  "dbh",
  "delta_dbh"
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

# For dbh growth we can use delta_dbh, which gives the dbh growth/decline per
# timestep.

# We can filter to the correct initial cohorts by taking the unique cohorts in
# initialisation rows at timestep 0. The validation data only allows us to
# evaluate the radial growth for the initial 2011 trees,
# which are the ones we used for the cohort distribution.
# Additionally, we also only include trees with dbh >= than 10cm because the
# validation dataset only contains trees at/above this threshold.
# Note that this filtering excludes any new recruits.

initial_cohorts <-
  unique(plants_cohort_data$cohort_id[
    plants_cohort_data$time_index == 0 &
      is.na(plants_cohort_data$whole_crown_gpp) &
      plants_cohort_data$dbh >= 0.1
  ])
length(initial_cohorts)

total_cohorts <- unique(plants_cohort_data$cohort_id)
length(total_cohorts)

# Exclude initialisation rows, which have no computed GPP or
# delta_dbh, and we don't need these rows anyway as dbh growth is shown at the
# end of timestep 0.
plants_cohort_data <- plants_cohort_data[!is.na(whole_crown_gpp)]

# Subset to initial cohorts
plants_cohort_data <-
  plants_cohort_data[plants_cohort_data$cohort_id %in% initial_cohorts, ]

str(plants_cohort_data)

plants_cohort_data[, cell_id := as.integer(cell_id)]
plants_cohort_data[, time_index := as.numeric(time_index)]
plants_cohort_data[, n_individuals := as.numeric(n_individuals)]
plants_cohort_data[,
  timestep_start_date := simulation_start_date +
    time_index * timestep_interval_in_days
]
plants_cohort_data[,
  timestep_end_date := simulation_start_date +
    (time_index + 1) * timestep_interval_in_days
]

# Calculate cohort_dbh_growth_m_yr by converting delta_dbh to annualised dbh
# growth rate for each ccohort
plants_cohort_data[,
  cohort_dbh_growth_m_yr := delta_dbh /
    (timestep_interval_in_days / 365.25)
]

# Calculate mean_dbh_growth_m_yr (mean annualised dbh growth across PFTs, this
# represents the mean radial growth across all trees within each cell and
# timestep (not yet per census period).
plants_cohort_data[,
  mean_dbh_growth_m_yr := weighted.mean(
    cohort_dbh_growth_m_yr,
    n_individuals,
    na.rm = TRUE
  ),
  by = .(cell_id, time_index)
]

plants_cohort_data[,
  sd_dbh_growth_m_yr := {
    measured <- !is.na(cohort_dbh_growth_m_yr)
    growth <- cohort_dbh_growth_m_yr[measured]
    weights <- n_individuals[measured]
    n_trees <- sum(weights)
    if (n_trees < 2) {
      NA_real_
    } else {
      sqrt(
        sum(weights * (growth - weighted.mean(growth, weights))^2) /
          (n_trees - 1)
      )
    }
  },
  by = .(cell_id, time_index)
]

# Calculate mean_dbh_growth_per_pft_m_yr (mean annualised dbh growth per
# pft_name, for each cell and each timestep)
plants_cohort_data[,
  mean_dbh_growth_per_pft_m_yr := weighted.mean(
    cohort_dbh_growth_m_yr,
    n_individuals,
    na.rm = TRUE
  ),
  by = .(cell_id, time_index, pft_name)
]

# Calculate basal_area_m2_ha (total basal area for each cell and timestep
# across PFTs, standardised per hectare)
plants_cohort_data[,
  basal_area_m2_ha := sum(pi * (dbh / 2)^2 * n_individuals) /
    cell_area_ha,
  by = .(cell_id, time_index)
]

# Calculate basal_area_per_pft_m2_ha (total basal area for each cell and timestep
# for each PFT, standardised per hectare)
plants_cohort_data[,
  basal_area_per_pft_m2_ha := sum(pi * (dbh / 2)^2 * n_individuals) /
    cell_area_ha,
  by = .(cell_id, time_index, pft_name)
]

##########

# Next, calculate mean_dbh_growth_11_14_m_yr, which is similar to the approach
# to calculate mean_dbh_growth_m_yr but calculates mean growth between the
# timesteps selected by the census dates. Cohort DBH changes are annualised and
# weighted by the number of surviving trees at the last selected timestep.

# Add census dates to plants_cohort_data from observed_data

observed_row <- match(plants_cohort_data$PlotID, observed_data$PlotID)

date_columns <- c(
  "Date_2011",
  "Date_2014",
  "Date_2015",
  "Date_2017",
  "Date_2019"
)

for (column in date_columns) {
  set(
    plants_cohort_data,
    j = column,
    value = observed_data[[column]][observed_row]
  )
}

#####

# For each cell-plot group, select timesteps ending after the start census and
# on or before the end census, then sum growth over those timesteps.
# The result is written only to rows whose timestep falls within that period;
# rows outside the period are left as NA.
summarise_interval_dbh_growth <- function(
  time_index,
  cohort_id,
  delta_dbh,
  n_individuals,
  start_timestep,
  end_timestep
) {
  interval_years <- (end_timestep - start_timestep + 1) *
    timestep_interval_in_days /
    365.25
  if (!is.finite(interval_years) || interval_years <= 0) {
    warning("Cannot calculate DBH growth for the matched census timesteps.")
    return(c(mean = NA_real_, sd = NA_real_))
  }

  end_rows <- which(time_index == end_timestep)
  interval_rows <- which(
    time_index >= start_timestep & time_index <= end_timestep
  )
  cohort_increments <- data.table(
    cohort_id = cohort_id[interval_rows],
    time_index = time_index[interval_rows],
    delta_dbh = delta_dbh[interval_rows]
  )[,
    .(
      total_growth = sum(delta_dbh),
      n_records = .N,
      n_timesteps = uniqueN(time_index)
    ),
    by = cohort_id
  ]
  end_cohorts <- cohort_id[end_rows]
  cohort_matches <- match(end_cohorts, cohort_increments$cohort_id)
  weights <- n_individuals[end_rows]
  if (any(!is.finite(weights) | weights < 0)) {
    stop("Invalid surviving cohort abundance at the census timestep.")
  }
  valid <- !is.na(end_cohorts) &
    is.finite(cohort_increments$total_growth[cohort_matches]) &
    cohort_increments$n_records[cohort_matches] ==
      end_timestep - start_timestep + 1 &
    cohort_increments$n_timesteps[cohort_matches] ==
      end_timestep - start_timestep + 1
  if (any(weights > 0 & !valid)) {
    warning("Some surviving cohorts have incomplete interval DBH increments.")
  }
  valid <- valid & weights > 0
  growth <- cohort_increments$total_growth[cohort_matches[valid]] /
    interval_years
  weights <- weights[valid]
  n_trees <- sum(weights)
  if (n_trees == 0) {
    warning("No surviving trees with complete interval DBH increments.")
    return(c(mean = NA_real_, sd = NA_real_))
  }

  mean_growth <- weighted.mean(growth, weights)
  sd_growth <- if (n_trees < 2) {
    NA_real_
  } else {
    sqrt(sum(weights * (growth - mean_growth)^2) / (n_trees - 1))
  }
  c(mean = mean_growth, sd = sd_growth)
}

plants_cohort_data[
  !is.na(PlotID) & !is.na(Date_2011) & !is.na(Date_2014),
  c("mean_dbh_growth_11_14_m_yr", "sd_dbh_growth_11_14_m_yr") := {
    in_period <- time_index >= 0 &
      timestep_end_date > Date_2011[1] &
      timestep_end_date <= Date_2014[1]
    period_growth <- if (any(in_period)) {
      summarise_interval_dbh_growth(
        time_index,
        cohort_id,
        delta_dbh,
        n_individuals,
        min(time_index[in_period]),
        max(time_index[in_period])
      )
    } else {
      c(mean = NA_real_, sd = NA_real_)
    }
    list(
      ifelse(in_period, period_growth["mean"], NA_real_),
      ifelse(in_period, period_growth["sd"], NA_real_)
    )
  },
  by = .(cell_id, PlotID)
]

# Now repeat this for:
# - mean_dbh_growth_11_14_m_yr
# - mean_dbh_growth_14_15_m_yr
# - mean_dbh_growth_15_17_m_yr
# - mean_dbh_growth_17_19_m_yr

plants_cohort_data[
  !is.na(PlotID) & !is.na(Date_2014) & !is.na(Date_2015),
  c("mean_dbh_growth_14_15_m_yr", "sd_dbh_growth_14_15_m_yr") := {
    in_period <- time_index >= 0 &
      timestep_end_date > Date_2014[1] &
      timestep_end_date <= Date_2015[1]
    period_growth <- if (any(in_period)) {
      summarise_interval_dbh_growth(
        time_index,
        cohort_id,
        delta_dbh,
        n_individuals,
        min(time_index[in_period]),
        max(time_index[in_period])
      )
    } else {
      c(mean = NA_real_, sd = NA_real_)
    }
    list(
      ifelse(in_period, period_growth["mean"], NA_real_),
      ifelse(in_period, period_growth["sd"], NA_real_)
    )
  },
  by = .(cell_id, PlotID)
]

plants_cohort_data[
  !is.na(PlotID) & !is.na(Date_2015) & !is.na(Date_2017),
  c("mean_dbh_growth_15_17_m_yr", "sd_dbh_growth_15_17_m_yr") := {
    in_period <- time_index >= 0 &
      timestep_end_date > Date_2015[1] &
      timestep_end_date <= Date_2017[1]
    period_growth <- if (any(in_period)) {
      summarise_interval_dbh_growth(
        time_index,
        cohort_id,
        delta_dbh,
        n_individuals,
        min(time_index[in_period]),
        max(time_index[in_period])
      )
    } else {
      c(mean = NA_real_, sd = NA_real_)
    }
    list(
      ifelse(in_period, period_growth["mean"], NA_real_),
      ifelse(in_period, period_growth["sd"], NA_real_)
    )
  },
  by = .(cell_id, PlotID)
]

plants_cohort_data[
  !is.na(PlotID) & !is.na(Date_2017) & !is.na(Date_2019),
  c("mean_dbh_growth_17_19_m_yr", "sd_dbh_growth_17_19_m_yr") := {
    in_period <- time_index >= 0 &
      timestep_end_date > Date_2017[1] &
      timestep_end_date <= Date_2019[1]
    period_growth <- if (any(in_period)) {
      summarise_interval_dbh_growth(
        time_index,
        cohort_id,
        delta_dbh,
        n_individuals,
        min(time_index[in_period]),
        max(time_index[in_period])
      )
    } else {
      c(mean = NA_real_, sd = NA_real_)
    }
    list(
      ifelse(in_period, period_growth["mean"], NA_real_),
      ifelse(in_period, period_growth["sd"], NA_real_)
    )
  },
  by = .(cell_id, PlotID)
]

#####

# Next, calculate:
# - basal_area_2011_m2_ha
# - basal_area_2014_m2_ha
# - basal_area_2015_m2_ha
# - basal_area_2017_m2_ha
# - basal_area_2019_m2_ha

# This represents the total plot basal area in m2 per hectare for the cells that
# match plots, and for timesteps that contain the respective census date.

plants_cohort_data[
  !is.na(PlotID) &
    timestep_start_date < Date_2011 &
    Date_2011 <= timestep_end_date,
  basal_area_2011_m2_ha := basal_area_m2_ha
]

plants_cohort_data[
  !is.na(PlotID) &
    timestep_start_date < Date_2014 &
    Date_2014 <= timestep_end_date,
  basal_area_2014_m2_ha := basal_area_m2_ha
]

plants_cohort_data[
  !is.na(PlotID) &
    timestep_start_date < Date_2015 &
    Date_2015 <= timestep_end_date,
  basal_area_2015_m2_ha := basal_area_m2_ha
]

plants_cohort_data[
  !is.na(PlotID) &
    timestep_start_date < Date_2017 &
    Date_2017 <= timestep_end_date,
  basal_area_2017_m2_ha := basal_area_m2_ha
]

plants_cohort_data[
  !is.na(PlotID) &
    timestep_start_date < Date_2019 &
    Date_2019 <= timestep_end_date,
  basal_area_2019_m2_ha := basal_area_m2_ha
]

#####

# Final cleanup and save file

predicted_data <- plants_cohort_data

# Subset based on what's needed for comparison, for now all columns and rows are
# kept.

names(predicted_data)
output_columns <- c(
  "cell_x",
  "cell_y",
  #"cohort_id",
  #"pft_name",
  "time_index",
  #"n_individuals",
  #"whole_crown_gpp",
  #"dbh_value",
  #"dbh",
  #"delta_dbh",
  "cell_id",
  "PlotID",
  "timestep_start_date",
  "timestep_end_date",
  #"cohort_dbh_growth_m_yr",
  "mean_dbh_growth_m_yr",
  "sd_dbh_growth_m_yr",
  #"mean_dbh_growth_per_pft_m_yr",
  "basal_area_m2_ha",
  #"basal_area_per_pft_m2_ha",
  "Date_2011",
  "Date_2014",
  "Date_2015",
  "Date_2017",
  "Date_2019",
  "mean_dbh_growth_11_14_m_yr",
  "sd_dbh_growth_11_14_m_yr",
  "mean_dbh_growth_14_15_m_yr",
  "sd_dbh_growth_14_15_m_yr",
  "mean_dbh_growth_15_17_m_yr",
  "sd_dbh_growth_15_17_m_yr",
  "mean_dbh_growth_17_19_m_yr",
  "sd_dbh_growth_17_19_m_yr",
  "basal_area_2011_m2_ha",
  "basal_area_2014_m2_ha",
  "basal_area_2015_m2_ha",
  "basal_area_2017_m2_ha",
  "basal_area_2019_m2_ha"
)

predicted_data <- predicted_data[, output_columns, with = FALSE]

predicted_data <- unique(predicted_data) # Since summary doesn't include cohorts

# Change the final units to those matching the observed data (mm instead of m)
# Also rename the growth vars to reflect this, and omit the ones with m units.
predicted_data$mean_dbh_growth_m_yr <-
  predicted_data$mean_dbh_growth_m_yr * 1000
predicted_data$sd_dbh_growth_m_yr <-
  predicted_data$sd_dbh_growth_m_yr * 1000
predicted_data$mean_dbh_growth_11_14_m_yr <-
  predicted_data$mean_dbh_growth_11_14_m_yr * 1000
predicted_data$sd_dbh_growth_11_14_m_yr <-
  predicted_data$sd_dbh_growth_11_14_m_yr * 1000
predicted_data$mean_dbh_growth_14_15_m_yr <-
  predicted_data$mean_dbh_growth_14_15_m_yr * 1000
predicted_data$sd_dbh_growth_14_15_m_yr <-
  predicted_data$sd_dbh_growth_14_15_m_yr * 1000
predicted_data$mean_dbh_growth_15_17_m_yr <-
  predicted_data$mean_dbh_growth_15_17_m_yr * 1000
predicted_data$sd_dbh_growth_15_17_m_yr <-
  predicted_data$sd_dbh_growth_15_17_m_yr * 1000
predicted_data$mean_dbh_growth_17_19_m_yr <-
  predicted_data$mean_dbh_growth_17_19_m_yr * 1000
predicted_data$sd_dbh_growth_17_19_m_yr <-
  predicted_data$sd_dbh_growth_17_19_m_yr * 1000

setnames(
  predicted_data,
  old = c(
    "mean_dbh_growth_m_yr",
    "sd_dbh_growth_m_yr",
    "mean_dbh_growth_11_14_m_yr",
    "sd_dbh_growth_11_14_m_yr",
    "mean_dbh_growth_14_15_m_yr",
    "sd_dbh_growth_14_15_m_yr",
    "mean_dbh_growth_15_17_m_yr",
    "sd_dbh_growth_15_17_m_yr",
    "mean_dbh_growth_17_19_m_yr",
    "sd_dbh_growth_17_19_m_yr"
  ),
  new = c(
    "mean_dbh_growth_mm_yr",
    "sd_dbh_growth_mm_yr",
    "mean_dbh_growth_11_14_mm_yr",
    "sd_dbh_growth_11_14_mm_yr",
    "mean_dbh_growth_14_15_mm_yr",
    "sd_dbh_growth_14_15_mm_yr",
    "mean_dbh_growth_15_17_mm_yr",
    "sd_dbh_growth_15_17_mm_yr",
    "mean_dbh_growth_17_19_mm_yr",
    "sd_dbh_growth_17_19_mm_yr"
  )
)

# Save

output_dir <-
  "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
data.table::fwrite(
  predicted_data,
  file.path(output_dir, "dbh_growth_maliau_2.csv")
)
