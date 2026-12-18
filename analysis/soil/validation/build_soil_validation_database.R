#| ---
#| title: Build a combined soil validation database with VE outputs
#|
#| description: |
#|     This R script reads the soil validation database and joins it to Virtual
#|     Ecosystem simulation outputs for downstream validation workflows.
#|
#|     It currently targets the maliau_2 scenario output paths defined in this
#|     script and writes a parquet dataset partitioned by source dataset. Both
#|     databases are replaced as a whole so that removed or renamed datasets
#|     do not leave stale partitions.
#|
#| virtual_ecosystem_module: Soil
#|
#| author: Hao Ran Lai
#|
#| status: final
#|
#| input_files:
#|   - name: database
#|     path: data/derived/soil/validation/
#|     description: |
#|       Soil validation database used as the base table for joining VE outputs.
#|   - name: model_data.zarr
#|     path: data/scenarios/maliau/maliau_2/out/
#|     description: |
#|       VE scenario output Zarr store providing model variables for joining.
#|   - name: compiled_configuration.toml
#|     path: data/scenarios/maliau/maliau_2/out/
#|     description: |
#|       VE compiled configuration used to interpret scenario output metadata.
#|
#| output_files:
#|   - name: database_combined
#|     path: data/derived/soil/validation
#|     description: |
#|       Validation database augmented with VE outputs and written as parquet,
#|       partitioned by dataset.
#|
#| source_files:
#|   - name: valdb.R
#|     path: tools/R/R/
#|     description: |
#|       Provides build_validation_database(), join_ve_outputs() and
#|       write_partitioned_dataset().
#|   - name: get_ve_variables.R
#|     path: tools/R/R/
#|     description: |
#|       Helpers for reading VE output variables used by the joiner.
#|
#| package_dependencies:
#|   - dplyr
#|   - arrow
#|
#| usage_notes: |
#|     Update scenario and database paths when running against other scenarios
#|     or validation databases.
#| ---

library(dplyr)
library(arrow)
source("tools/R/R/valdb.R")
source("tools/R/R/get_ve_variables.R")

# setup path names
module_name <- "soil"
validation_root <- file.path("data/derived", module_name, "validation")
sources_dir <- file.path(validation_root, "sources")
db_path <- file.path(validation_root, "database")
variables_derived <- "data/derived/validation/derived_variables.toml"
scenario_path <- "data/scenarios/maliau/maliau_2"
zarr_path <- file.path(scenario_path, "out/model_data.zarr")
config_path <- file.path(scenario_path, "out/compiled_configuration.toml")
combined_db_path <- file.path(validation_root, "database_combined")

# (re)build the soil validation database
build_validation_database(variables_derived, sources_dir, db_path)

# Read the validation database
validation_database <- open_dataset(db_path) |> collect()

# Combine the validation database with VE outputs
combined_database <-
  join_ve_outputs(validation_database, zarr_path, config_path)

write_partitioned_dataset(combined_database, combined_db_path)
