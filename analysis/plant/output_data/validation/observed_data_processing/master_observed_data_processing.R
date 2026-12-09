#| ---
#| title: master_observed_data_processing
#|
#| description: |
#|     This is the master script for the plant validation data library.
#|     It runs all individual validation data library scripts sequentially and
#|     generates the plant validation data files for output comparison.
#|     Each individual script is self-contained and can also be run independently.
#|     In addition, this script generates a metadata catalogue summarising the
#|     metadata from all scripts in the validation data library workflow.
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
#|   - path: analysis/plant/output_data/validation/observed_data_processing/carbon_balance_components_maliau.R
#|   - path: analysis/plant/output_data/validation/observed_data_processing/tree_standing_carbon_mass_maliau.R
#|   - path: analysis/plant/output_data/validation/observed_data_processing/total_tree_standing_carbon_mass_maliau.R
#|   - path: analysis/plant/output_data/validation/observed_data_processing/dbh_growth_maliau.R
#|   - path: analysis/plant/output_data/validation/observed_data_processing/mortality_maliau.R
#|   - path: analysis/plant/output_data/validation/observed_data_processing/recruitment_maliau.R
#|   - path: analysis/plant/output_data/validation/observed_data_processing/leaf_area_index_maliau.R
#|
#| output_files:
#|   - name: master_observed_data_processing_metadata.yml
#|     path: analysis/plant/output_data/validation/metadata
#|     description: |
#|       This YAML file contains the combined metadata from all scripts listed
#|       in master_observed_data_processing.R.
#|
#| package_dependencies:
#|   - yaml
#|
#| usage_notes: |
#|   Run this script to regenerate all plant validation data files.
#|   To update a single file, run the individual script directly.
#|   When adding a new script to the validation data library, add it to the
#|   scripts section above and to the scripts vector below in the correct order.
#| ---

# ==============================================================================
# Master validation data library script
# Runs all individual validation data library scripts sequentially.
# Working directory is assumed to be the location of this script:
# analysis/plant/output_data/validation/observed_data_processing/
# ==============================================================================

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

  if (!is.null(meta$package_dependencies)) {
    summary_lines <- c(
      summary_lines,
      "   Package dependencies:",
      sprintf("     - %s", meta$package_dependencies)
    )
  }

  if (!is.null(meta$input_files)) {
    summary_lines <- c(summary_lines, "   Input files:")
    for (f in meta$input_files) {
      summary_lines <- c(
        summary_lines,
        sprintf("     - %s/%s", f$path, f$name),
        sprintf("       %s", gsub("\n", "\n       ", trimws(f$description)))
      )
    }
  }

  if (!is.null(meta$output_files)) {
    summary_lines <- c(summary_lines, "   Output files:")
    for (f in meta$output_files) {
      summary_lines <- c(
        summary_lines,
        sprintf("     - %s/%s", f$path, f$name),
        sprintf("       %s", gsub("\n", "\n       ", trimws(f$description)))
      )

      if (!is.null(f$variables)) {
        summary_lines <- c(summary_lines, "       Variables:")
        for (v in f$variables) {
          summary_lines <- c(
            summary_lines,
            sprintf(
              "         - %s (%s, %s): %s",
              v$name,
              v$type,
              v$units,
              trimws(v$description)
            )
          )

          if (!is.null(v$method)) {
            summary_lines <- c(
              summary_lines,
              sprintf(
                "           method: %s",
                gsub("\n", "\n             ", trimws(v$method))
              )
            )
          }

          if (!is.null(v$references)) {
            summary_lines <- c(summary_lines, "           references:")
            for (ref in v$references) {
              if (!is.null(ref$citation)) {
                summary_lines <- c(
                  summary_lines,
                  sprintf("             - citation: %s", trimws(ref$citation))
                )
              }
              if (!is.null(ref$doi)) {
                summary_lines <- c(
                  summary_lines,
                  sprintf("               doi: %s", trimws(ref$doi))
                )
              }
              if (!is.null(ref$url)) {
                summary_lines <- c(
                  summary_lines,
                  sprintf("               url: %s", trimws(ref$url))
                )
              }
            }
          }

          if (!is.null(v$assumptions)) {
            summary_lines <- c(
              summary_lines,
              sprintf(
                "           assumptions: %s",
                gsub("\n", "\n             ", trimws(v$assumptions))
              )
            )
          }
        }
      }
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

  print_script_summary(
    meta = meta,
    index = index,
    total = total,
    script_path = script_path
  )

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
    title = "master_observed_data_processing_metadata",
    generated_by = "analysis/plant/output_data/validation/observed_data_processing/master_observed_data_processing.R",
    generated_on = as.character(Sys.Date()),
    scripts = script_metadata
  )
}

write_metadata_summary <- function(metadata_summary) {
  output_path <- "../metadata/master_observed_data_processing_metadata.yml"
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
# Run individual scripts
# ==============================================================================

scripts <- c(
  "carbon_balance_components_maliau.R",
  "tree_standing_carbon_mass_maliau.R",
  "total_tree_standing_carbon_mass_maliau.R",
  "dbh_growth_maliau.R",
  "mortality_maliau.R",
  "recruitment_maliau.R",
  "leaf_area_index_maliau.R"
)

n_scripts <- length(scripts)

for (i in seq_along(scripts)) {
  run_script(scripts[i], index = i, total = n_scripts)
}

metadata_summary <- build_metadata_summary(scripts)
write_metadata_summary(metadata_summary)

# ==============================================================================

message(
  paste(
    c(
      "================================================================================",
      "All scripts completed successfully.",
      "================================================================================"
    ),
    collapse = "\n"
  )
)
