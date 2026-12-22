#| ---
#| title: master_variable_mapping
#|
#| description: |
#|   Catalogues the YAML mapping contracts used by plant validation to pair
#|   observed variables with standardised Virtual Ecosystem predictions,
#|   including their uncertainty fields. It generates a combined metadata
#|   catalogue for the mappings; it does not process data or run comparisons.
#|
#| virtual_ecosystem_module:
#|   - Plant
#|
#| author:
#|   - Arne Scheire
#|
#| status: wip
#|
#| scripts:
#|   - path: analysis/plant/output_data/validation/variable_mapping/gpp_and_npp_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/realised_tissue_productivity_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/reproductive_turnover_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/respiration_and_turnover_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/tree_standing_carbon_mass_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/total_tree_standing_carbon_mass_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/symbiote_allocation_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/dbh_growth_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/mortality_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/recruitment_mapping_maliau_2.yml
#|   - path: analysis/plant/output_data/validation/variable_mapping/leaf_area_index_mapping_maliau_2.yml
#|
#| output_files:
#|   - name: master_variable_mapping_metadata.yml
#|     path: analysis/plant/output_data/validation/metadata
#|     description: |
#|       Combined metadata catalogue for the listed mapping contracts, including
#|       each mapping file's path and observed/predicted variable definitions.
#|
#| package_dependencies:
#|   - yaml
#|
#| usage_notes: |
#|   Run from this script's directory because mapping-file paths are relative.
#|   The script reads the listed YAML files and regenerates the combined
#|   metadata catalogue; it does not alter source mappings or execute
#|   comparisons. When adding a mapping, update both the scripts list above and
#|   the mapping_files vector below in matching order.
#| ---

library(yaml)

read_mapping_metadata <- function(mapping_path) {
  if (!file.exists(mapping_path)) {
    stop(sprintf("Mapping file not found: %s", mapping_path))
  }
  yaml::yaml.load_file(mapping_path)
}

build_metadata_summary <- function(mapping_paths) {
  mapping_metadata <- lapply(mapping_paths, function(mapping_path) {
    data <- read_mapping_metadata(mapping_path)
    c(list(mapping_path = mapping_path), data)
  })

  list(
    title = "master_variable_mapping_metadata",
    generated_by = "analysis/plant/output_data/validation/variable_mapping/master_variable_mapping.R",
    generated_on = as.character(Sys.Date()),
    mappings = mapping_metadata
  )
}

write_metadata_summary <- function(metadata_summary) {
  output_path <- "../metadata/master_variable_mapping_metadata.yml"
  output_dir <- dirname(output_path)

  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }

  writeLines(
    yaml::as.yaml(metadata_summary),
    con = output_path,
    sep = ""
  )

  message(sprintf("Metadata catalogue written to: %s", output_path))
}

# ==============================================================================
# Run mapping library registration
# ==============================================================================

mapping_files <- c(
  "gpp_and_npp_mapping_maliau_2.yml",
  "realised_tissue_productivity_mapping_maliau_2.yml",
  "reproductive_turnover_mapping_maliau_2.yml",
  "respiration_and_turnover_mapping_maliau_2.yml",
  "tree_standing_carbon_mass_mapping_maliau_2.yml",
  "total_tree_standing_carbon_mass_mapping_maliau_2.yml",
  "symbiote_allocation_mapping_maliau_2.yml",
  "dbh_growth_mapping_maliau_2.yml",
  "mortality_mapping_maliau_2.yml",
  "recruitment_mapping_maliau_2.yml",
  "leaf_area_index_mapping_maliau_2.yml"
)

metadata_summary <- build_metadata_summary(mapping_files)
write_metadata_summary(metadata_summary)

message(
  paste(
    c(
      "================================================================================",
      "Master variable mapping metadata generated successfully.",
      "================================================================================"
    ),
    collapse = "\n"
  )
)
