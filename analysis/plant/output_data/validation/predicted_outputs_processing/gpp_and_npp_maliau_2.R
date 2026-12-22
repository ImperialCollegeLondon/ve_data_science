#| ---
#| title: gpp_and_npp_maliau_2
#|
#| description: |
#|   Calculates annualised, area-normalised GPP and NPP for each Maliau 2 grid
#|   cell and model interval from Virtual Ecosystem cohort output. It also
#|   pools each variable across cells and timesteps in the matching observed
#|   validation period to produce a mean and standard deviation. The initial
#|   timestep has no preceding state, so its interval rate is NA.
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
#|       Virtual Ecosystem plant cohort output containing gpp and npp carbon
#|       mass per individual, cohort abundance, cell coordinates and timestep
#|       indices. The script reads whole_crown_gpp and npp.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau 2 grid coordinates and CRS used to assign cell IDs.
#|   - name: compiled_configuration.toml
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: |
#|       Compiled simulation configuration. Supplies the start date, cell area
#|       and timestep duration used to date and standardise output rates.
#|   - name: master_observed_data_processing_metadata.yml
#|     path: analysis/plant/output_data/validation/metadata
#|     description: |
#|       Declares the observation periods for GPP_WithMycorrhiza and
#|       TotalNPP_WithMycorrhiza. The periods select which predicted intervals
#|       contribute to each pooled summary.
#|
#| source_files:
#|   - name: get_ve_variables.R
#|     path: tools/R/R
#|     description: |
#|       Provides standardise_ve_cohort_carbon_output(), which converts cohort
#|       carbon output to annual area-normalised cell values and period-pooled
#|       mean and standard deviation.
#|
#| output_files:
#|   - name: gpp_and_npp_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       GPP and NPP in Mg C ha-1 year-1, with one row per cell and timestep,
#|       plus per-variable period labels and pooled means and standard
#|       deviations. Pooled fields are NA outside their selected periods; SD
#|       describes variability across cells and intervals, not prediction
#|       uncertainty.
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
#|       - name: time
#|         type: date
#|         units: ISO 8601 date
#|         description: Interval-ending simulation date.
#|       - name: time_index
#|         type: integer
#|         units: dimensionless
#|         description: Interval-ending simulation timestep index.
#|       - name: gpp_selected_period
#|         type: character
#|         units: dimensionless
#|         description: Month-based period for pooled gpp mean/sd.
#|       - name: npp_selected_period
#|         type: character
#|         units: dimensionless
#|         description: Month-based period for pooled npp mean/sd.
#|       - name: units
#|         type: character
#|         units: dimensionless
#|         description: Units of the gpp and npp columns.
#|       - name: gpp
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single interval ending at time/time_index.
#|         description: Interval gpp for each cell.
#|       - name: gpp_mean
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Mean gpp pooled across all cells and
#|           timesteps in the selected period. NA outside that period.
#|       - name: gpp_sd
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Standard deviation of gpp pooled across all
#|           cells and timesteps in the selected period. NA outside that period.
#|       - name: npp
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single interval ending at time/time_index.
#|         description: Interval npp for each cell.
#|       - name: npp_mean
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Mean npp pooled across all cells and
#|           timesteps in the selected period. NA outside that period.
#|       - name: npp_sd
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Standard deviation of npp pooled across
#|           all cells and timesteps in the selected period. NA outside that
#|           period.
#|
#| package_dependencies:
#|   - data.table
#|   - yaml
#|   - toml
#|   - reticulate
#|
#| usage_notes: |
#|   Run from this script's directory or through
#|   master_predicted_outputs_processing.R because paths are relative. Run
#|   master_observed_data_processing.R first; the observed metadata supplies
#|   each variable's period, matched by month. The pooled mean is the primary
#|   comparison value, while SD describes variation across cells and intervals,
#|   not prediction uncertainty. The model outputs include symbiote allocation,
#|   matching the observed with-mycorrhiza totals. Root exudates were not
#|   measured, however, so the script reports unadjusted model GPP and NPP that
#|   include this extra component. The repository .venv must be available to
#|   reticulate with Pint installed (provision the environment with uv).
#| ---

library(data.table)
library(yaml)
library(toml)
library(reticulate)

source("../../../../../tools/R/R/get_ve_variables.R")

plants_cohort_data_path <- "../../../../../data/scenarios/maliau/maliau_2/out/plants_cohort_data.csv"
grid_definition_path <- "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"
observed_metadata_file <- "../metadata/master_observed_data_processing_metadata.yml"

compiled_configuration_path <- "../../../../../data/scenarios/maliau/maliau_2/out/compiled_configuration.toml"
compiled_configuration <- toml::read_toml(compiled_configuration_path)
grid_definition <- toml::read_toml(grid_definition_path)
site_definition <- grid_definition$Scenario$maliau_2
simulation_start_date <- as.Date(
  compiled_configuration$core$timing$start_date
)

# Define simulation timestep duration (days) and cell area (ha) for use in
# standardise_ve_cohort_carbon_output function
# Both are derived from compiled_configuration.toml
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

# Read only the columns needed for respiration and turnover to reduce
# memory pressure when this large scenario file is loaded into R. Using
# data.table::fread(select = ...) avoids a large header-only pass over the CSV.

column_names <- names(
  data.table::fread(plants_cohort_data_path, nrows = 0)
)
print(column_names)

required_columns <- c(
  "cell_x",
  "cell_y",
  "time_index",
  "n_individuals",
  "whole_crown_gpp",
  "npp"
)
plants_cohort_data <- data.table::fread(
  plants_cohort_data_path,
  select = required_columns,
  stringsAsFactors = FALSE,
  check.names = FALSE
)
plants_cohort_data[, time_index := as.numeric(time_index)]
plants_cohort_data[,
  time := simulation_start_date +
    (time_index + 1) * update_interval_in_days
]

grid_cells <- data.table::as.data.table(expand.grid(
  cell_x = as.numeric(
    unlist(site_definition$cell_x_centres, use.names = FALSE)
  ),
  cell_y = as.numeric(
    unlist(site_definition$cell_y_centres, use.names = FALSE)
  )
))
cell_id_origin <- "bottom-left"
grid_order <- order(
  if (cell_id_origin == "top-left") -grid_cells$cell_y else grid_cells$cell_y,
  grid_cells$cell_x
)
grid_cells$cell_id <- NA_integer_
grid_cells$cell_id[grid_order] <- seq_len(nrow(grid_cells)) - 1L

plants_cohort_data$cell_id <- grid_cells$cell_id[
  match(
    paste(plants_cohort_data$cell_x, plants_cohort_data$cell_y),
    paste(grid_cells$cell_x, grid_cells$cell_y)
  )
]
if (anyNA(plants_cohort_data$cell_id)) {
  stop("Some cohort coordinates do not match the Maliau-2 grid definition.")
}

output_dir <- "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

# Look up the observed period declared for a specific validation variable,
# so each tissue's calculation uses its own corresponding observed variable
# rather than a single shared reference.
if (!file.exists(observed_metadata_file)) {
  stop(
    "Observed metadata not found. Run master_observed_data_processing.R first."
  )
}
observed_metadata <- yaml::yaml.load_file(observed_metadata_file)
names(observed_metadata$scripts) <- sapply(
  observed_metadata$scripts,
  `[[`,
  "script_path"
)
observed_variables <- observed_metadata$scripts[[
  "carbon_balance_components_maliau.R"
]]$output_files[[1]]$variables

get_observed_period <- function(variable_name) {
  matches <- Filter(
    function(variable) identical(variable$name, variable_name),
    observed_variables
  )
  if (length(matches) != 1) {
    stop(sprintf(
      "Expected exactly one observed variable named '%s'.",
      variable_name
    ))
  }
  list(
    start_date = matches[[1]]$period_start,
    end_date = matches[[1]]$period_end
  )
}

gpp_period <- get_observed_period("GPP_WithMycorrhiza")
npp_period <- get_observed_period("TotalNPP_WithMycorrhiza")

standardised_gpp <- standardise_ve_cohort_carbon_output(
  plants_cohort_data = plants_cohort_data,
  input_variable = "whole_crown_gpp",
  output_variable = "gpp",
  input_mass_unit = "kg",
  cell_area_ha = cell_area_ha,
  update_interval_in_days = update_interval_in_days,
  start_date = gpp_period$start_date,
  end_date = gpp_period$end_date
)

standardised_npp <-
  standardise_ve_cohort_carbon_output(
    plants_cohort_data = plants_cohort_data,
    input_variable = "npp",
    output_variable = "npp",
    input_mass_unit = "kg",
    cell_area_ha = cell_area_ha,
    update_interval_in_days = update_interval_in_days,
    start_date = npp_period$start_date,
    end_date = npp_period$end_date
  )

standardised_outputs <- list(
  gpp = standardised_gpp,
  npp = standardised_npp
)
for (variable_name in names(standardised_outputs)) {
  names(standardised_outputs[[variable_name]])[
    names(standardised_outputs[[variable_name]]) == "selected_period"
  ] <- paste0(variable_name, "_selected_period")
}

standardised_data <- Reduce(
  function(x, y) {
    merge(
      x,
      y,
      by = c("cell_id", "time", "time_index", "units"),
      all = TRUE,
      sort = FALSE
    )
  },
  standardised_outputs
)
standardised_data <- merge(
  standardised_data,
  grid_cells[, .(cell_id, cell_x, cell_y)],
  by = "cell_id",
  all.x = TRUE,
  sort = FALSE
)

# Write standardised data

write.csv(
  standardised_data,
  file.path(
    output_dir,
    "gpp_and_npp_maliau_2.csv"
  ),
  row.names = FALSE
)
