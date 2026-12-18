#| ---
#| title: master_comparisons
#|
#| description: |
#|   This is the master script for plant validation comparison workflows. It
#|   runs comparison scripts sequentially to generate comparison tables and a
#|   metadata catalogue describing the observed and predicted outputs. It does
#|   not prepare validation data or predicted outputs; those are managed by
#|   separate master workflows. Diagnostic figures are suppressed when child
#|   scripts run through this master.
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
#|   - path: analysis/plant/output_data/validation/comparisons/gpp_and_npp_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/realised_tissue_productivity_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/reproductive_turnover_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/symbiote_allocation_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/respiration_and_turnover_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/tree_standing_carbon_mass_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/total_tree_standing_carbon_mass_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/dbh_growth_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/mortality_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/recruitment_comparison_maliau_2.R
#|   - path: analysis/plant/output_data/validation/comparisons/leaf_area_index_comparison_maliau_2.R
#|
#| output_files:
#|   - name: master_comparisons_metadata.yml
#|     path: analysis/plant/output_data/validation/metadata
#|     description: |
#|       Combined metadata from all validation comparison scripts listed in
#|       master_comparisons.R.
#|
#| package_dependencies:
#|   - yaml
#|
#| usage_notes: |
#|   Run from this script's directory because child-script paths are relative.
#|   First run master_observed_data_processing.R and then
#|   master_predicted_outputs_processing.R. This master regenerates comparison
#|   tables and the comparison metadata catalogue; diagnostic figures are not
#|   saved when scripts run through the master. When adding a comparison, add
#|   its path to the metadata scripts list above and its filename to the scripts
#|   vector below in the same order.
#| ---

library(yaml)

read_script_metadata <- function(script_path) {
  if (!file.exists(script_path)) {
    stop(sprintf("Script not found: %s", script_path))
  }

  lines <- readLines(script_path)
  yaml_lines <- lines[grepl("^#\\|", lines)]
  yaml_text <- gsub("^#\\| ?", "", yaml_lines)

  yaml::yaml.load(paste(yaml_text, collapse = "\n"))
}

print_script_summary <- function(meta, index, total, script_path) {
  summary_lines <- c(
    "================================================================================",
    sprintf("Script %d/%d: %s", index, total, meta$title),
    sprintf("   Script:      %s", script_path),
    sprintf("   Status:      %s", meta$status),
    sprintf("   Author:      %s", paste(meta$author, collapse = ", ")),
    sprintf(
      "   Module:      %s",
      paste(meta$virtual_ecosystem_module, collapse = ", ")
    ),
    "   Description:",
    sprintf("     %s", gsub("\n", "\n     ", trimws(meta$description)))
  )

  if (!is.null(meta$input_files)) {
    summary_lines <- c(summary_lines, "   Input files:")
    for (file in meta$input_files) {
      summary_lines <- c(
        summary_lines,
        sprintf("     - %s/%s", file$path, file$name),
        sprintf("       %s", gsub("\n", "\n       ", trimws(file$description)))
      )
    }
  }

  if (!is.null(meta$output_files)) {
    summary_lines <- c(summary_lines, "   Output files:")
    for (file in meta$output_files) {
      summary_lines <- c(
        summary_lines,
        sprintf("     - %s/%s", file$path, file$name),
        sprintf("       %s", gsub("\n", "\n       ", trimws(file$description)))
      )
    }
  }

  if (!is.null(meta$usage_notes)) {
    summary_lines <- c(
      summary_lines,
      "   Usage notes:",
      sprintf("     %s", gsub("\n", "\n     ", trimws(meta$usage_notes)))
    )
  }

  summary_lines <- c(
    summary_lines,
    "================================================================================"
  )

  message(paste(summary_lines, collapse = "\n"))
}

run_script <- function(script_path, index, total) {
  meta <- read_script_metadata(script_path)
  print_script_summary(meta, index, total, script_path)

  pdf(NULL)
  on.exit(
    {
      if (dev.cur() > 1) {
        dev.off()
      }
    },
    add = TRUE
  )

  # Mask figure device calls while sourcing so masters do not overwrite
  # committed PNGs; standalone scripts retain the normal graphics functions.
  source_environment <- new.env()
  source_environment$dev.copy <- function(...) invisible(NULL)
  source_environment$dev.off <- function(...) invisible(NULL)

  invisible(
    capture.output(
      suppressMessages(
        suppressPackageStartupMessages(
          source(script_path, local = source_environment)
        )
      ),
      type = "output"
    )
  )
}

build_metadata_summary <- function(script_paths) {
  script_metadata <- lapply(script_paths, function(script_path) {
    meta <- read_script_metadata(script_path)
    c(list(script_path = script_path), meta)
  })

  list(
    title = "master_comparisons_metadata",
    generated_by = "analysis/plant/output_data/validation/comparisons/master_comparisons.R",
    generated_on = as.character(Sys.Date()),
    scripts = script_metadata
  )
}

write_metadata_summary <- function(metadata_summary) {
  output_path <- "../metadata/master_comparisons_metadata.yml"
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

scripts <- c(
  "gpp_and_npp_comparison_maliau_2.R",
  "realised_tissue_productivity_comparison_maliau_2.R",
  "reproductive_turnover_comparison_maliau_2.R",
  "symbiote_allocation_comparison_maliau_2.R",
  "respiration_and_turnover_comparison_maliau_2.R",
  "tree_standing_carbon_mass_comparison_maliau_2.R",
  "total_tree_standing_carbon_mass_comparison_maliau_2.R",
  "dbh_growth_comparison_maliau_2.R",
  "mortality_comparison_maliau_2.R",
  "recruitment_comparison_maliau_2.R",
  "leaf_area_index_comparison_maliau_2.R"
)

n_scripts <- length(scripts)

for (i in seq_along(scripts)) {
  run_script(scripts[i], index = i, total = n_scripts)
}

metadata_summary <- build_metadata_summary(scripts)
write_metadata_summary(metadata_summary)

message(
  paste(
    c(
      "================================================================================",
      "All validation comparison scripts completed successfully.",
      "================================================================================"
    ),
    collapse = "\n"
  )
)
