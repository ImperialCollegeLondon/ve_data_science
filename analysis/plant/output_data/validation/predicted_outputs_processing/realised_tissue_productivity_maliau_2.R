#| ---
#| title: realised_tissue_productivity_maliau_2
#|
#| description: |
#|   Calculates realised stem, foliage, root and reproductive carbon
#|   productivity from Maliau 2 Virtual Ecosystem plant cohort output. It
#|   aggregates cohort biomass to cell stocks and differences consecutive
#|   timesteps to produce annual area-normalised rates. For each tissue, it also
#|   pools the rate across cells and timesteps within that tissue's observed
#|   validation period. The initial timestep has no preceding state, so its
#|   productivity is NA.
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
#|       Virtual Ecosystem cohort output containing per-individual stem, foliage,
#|       root, fruit and seed carbon biomass, cohort abundance and cell
#|       coordinates for each timestep.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau 2 grid coordinates and CRS used to map coordinates to cell IDs.
#|   - name: compiled_configuration.toml
#|     path: data/scenarios/maliau/maliau_2/out
#|     description: |
#|       Compiled Maliau 2 run configuration. Supplies the simulation start date,
#|       grid cell area and timestep duration used to calculate dates and
#|       standardise productivity.
#|   - name: master_observed_data_processing_metadata.yml
#|     path: analysis/plant/output_data/validation/metadata
#|     description: |
#|       Provides observed validation periods for stem, foliage, root and
#|       reproductive productivity. The periods determine which cell-timestep
#|       rates contribute to each pooled mean and standard deviation.
#|
#| source_files:
#|   - name: get_ve_variables.R
#|     path: tools/R/R
#|     description: |
#|       Provides calculate_ve_realised_tissue_productivity(), which aggregates
#|       cohort biomass and calculates interval productivity and period-pooled
#|       statistics.
#|
#| output_files:
#|   - name: realised_tissue_productivity_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: |
#|       Realised stem, foliage, root and reproductive carbon productivity in
#|       Mg C ha-1 year-1, with one row per cell and timestep, plus a pooled
#|       mean and standard deviation across all cells and timesteps within
#|       each variable's selected period. The mean/sd/selected-period columns
#|       are `NA` outside their respective periods. The standard deviation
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
#|       - name: stem_c_productivity_selected_period
#|         type: character
#|         units: dimensionless
#|         description: |
#|           Month-based period used for pooled stem productivity mean/sd.
#|       - name: foliage_c_productivity_selected_period
#|         type: character
#|         units: dimensionless
#|         description: |
#|           Month-based period used for pooled foliage productivity mean/sd.
#|       - name: root_c_productivity_selected_period
#|         type: character
#|         units: dimensionless
#|         description: |
#|           Month-based period used for pooled root productivity mean/sd.
#|       - name: reproductive_c_productivity_selected_period
#|         type: character
#|         units: dimensionless
#|         description: |
#|           Month-based period used for pooled reproductive productivity mean/sd.
#|       - name: units
#|         type: character
#|         units: dimensionless
#|         description: Units of the productivity columns.
#|       - name: stem_c_productivity
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single interval ending at time/time_index.
#|         description: Interval realised stem carbon productivity for each cell.
#|       - name: stem_c_productivity_mean
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Mean stem carbon productivity pooled across all cells and
#|           timesteps in the selected period. NA outside that period.
#|       - name: stem_c_productivity_sd
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Standard deviation of stem carbon productivity pooled across all
#|           cells and timesteps in the selected period. NA outside that period.
#|       - name: foliage_c_productivity
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single interval ending at time/time_index.
#|         description: Interval realised foliage carbon productivity for each cell.
#|       - name: foliage_c_productivity_mean
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Mean foliage carbon productivity pooled across all cells and
#|           timesteps in the selected period. NA outside that period.
#|       - name: foliage_c_productivity_sd
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Standard deviation of foliage carbon productivity pooled across
#|           all cells and timesteps in the selected period. NA outside that
#|           period.
#|       - name: root_c_productivity
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single interval ending at time/time_index.
#|         description: Interval realised root carbon productivity for each cell.
#|       - name: root_c_productivity_mean
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Mean root carbon productivity pooled across all cells and
#|           timesteps in the selected period. NA outside that period.
#|       - name: root_c_productivity_sd
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Standard deviation of root carbon productivity pooled across all
#|           cells and timesteps in the selected period. NA outside that period.
#|       - name: reproductive_c_productivity
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Single cell (cell_id).
#|         temporal_extent: Single interval ending at time/time_index.
#|         description: |
#|           Interval realised reproductive carbon productivity (fruit and seed)
#|           for each cell.
#|       - name: reproductive_c_productivity_mean
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Mean reproductive carbon productivity pooled across all cells and
#|           timesteps in the selected period. NA outside that period.
#|       - name: reproductive_c_productivity_sd
#|         type: numeric
#|         units: Mg C ha-1 year-1
#|         spatial_extent: Pooled across all cells.
#|         temporal_extent: |
#|           Pooled across all timesteps from start month 2011-08 to end month 2018-07.
#|         description: |
#|           Standard deviation of reproductive carbon productivity pooled
#|           across all cells and timesteps in the selected period. NA outside
#|           that period.
#|
#| package_dependencies:
#|   - data.table
#|   - yaml
#|   - toml
#|   - reticulate
#|
#| usage_notes: |
#|   Run from this script's directory or through
#|   master_predicted_outputs_processing.R because paths are relative. It needs
#|   the repository .venv with Pint available through reticulate; create or sync
#|   the environment with uv before running. Run master_observed_data_processing.R
#|   first because this script reads its metadata to obtain tissue-specific
#|   validation periods. Period boundaries are matched by month. The pooled mean
#|   is the primary comparison value; pooled SD describes variability across
#|   cells and intervals, not prediction uncertainty. If a period is not
#|   supplied to the helper, it pools over the full simulation.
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
# calculate_ve_realised_tissue_productivity function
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

# Read only the columns needed for the productivity calculations to reduce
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
  "stem_C_biomass",
  "foliage_C_biomass",
  "root_C_biomass",
  "fruit_C_biomass",
  "seed_C_biomass"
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

stem_period <- get_observed_period("WoodyNPP_Stem")
foliage_period <- get_observed_period("CanopyNPP_Leaf")
root_period <- get_observed_period("FineRootNPP")
reproductive_period <- get_observed_period("CanopyNPP_Reproductive")

standardised_stem_c_productivity <- calculate_ve_realised_tissue_productivity(
  plants_cohort_data = plants_cohort_data,
  input_variable = "stem_C_biomass",
  output_variable = "stem_c_productivity",
  cell_area_ha = cell_area_ha,
  update_interval_in_days = update_interval_in_days,
  start_date = stem_period$start_date,
  end_date = stem_period$end_date
)

standardised_foliage_c_productivity <-
  calculate_ve_realised_tissue_productivity(
    plants_cohort_data = plants_cohort_data,
    input_variable = "foliage_C_biomass",
    output_variable = "foliage_c_productivity",
    cell_area_ha = cell_area_ha,
    update_interval_in_days = update_interval_in_days,
    start_date = foliage_period$start_date,
    end_date = foliage_period$end_date
  )

standardised_root_c_productivity <- calculate_ve_realised_tissue_productivity(
  plants_cohort_data = plants_cohort_data,
  input_variable = "root_C_biomass",
  output_variable = "root_c_productivity",
  cell_area_ha = cell_area_ha,
  update_interval_in_days = update_interval_in_days,
  start_date = root_period$start_date,
  end_date = root_period$end_date
)

# For reproductive C biomass we combine fruit_C_biomass and seed_C_biomass
plants_cohort_data$reproductive_C_biomass <-
  plants_cohort_data$fruit_C_biomass + plants_cohort_data$seed_C_biomass

standardised_reproductive_c_productivity <-
  calculate_ve_realised_tissue_productivity(
    plants_cohort_data = plants_cohort_data,
    input_variable = "reproductive_C_biomass",
    output_variable = "reproductive_c_productivity",
    cell_area_ha = cell_area_ha,
    update_interval_in_days = update_interval_in_days,
    start_date = reproductive_period$start_date,
    end_date = reproductive_period$end_date
  )

# Keep each tissue's validation period separate while combining cell/timestep
# values, since periods are declared per observed variable.
standardised_outputs <- list(
  stem_c_productivity = standardised_stem_c_productivity,
  foliage_c_productivity = standardised_foliage_c_productivity,
  root_c_productivity = standardised_root_c_productivity,
  reproductive_c_productivity = standardised_reproductive_c_productivity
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
    "realised_tissue_productivity_maliau_2.csv"
  ),
  row.names = FALSE
)
