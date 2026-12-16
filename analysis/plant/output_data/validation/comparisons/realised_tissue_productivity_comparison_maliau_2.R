#| ---
#| title: realised_tissue_productivity_comparison_maliau_2
#|
#| description: |
#|   Compares observed plot-level plant carbon productivity with Maliau 2
#|   Virtual Ecosystem estimates for stem, foliage, fine-root and reproductive
#|   tissues. The mapping contract selects the variables and their uncertainty
#|   fields; predicted means and standard deviations are pooled across cells
#|   and timesteps within each observed variable's measurement period.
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
#|   - name: carbon_balance_components_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: Cleaned SAFE carbon-balance observations for Maliau plots.
#|   - name: master_observed_data_processing_metadata.yml
#|     path: analysis/plant/output_data/validation/metadata
#|     description: Variable-specific observed measurement periods.
#|   - name: realised_tissue_productivity_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/predicted_outputs_processing
#|     description: Standardised Maliau 2 plant productivity outputs.
#|   - name: realised_tissue_productivity_mapping_maliau_2.yml
#|     path: analysis/plant/output_data/validation/variable_mapping
#|     description: Observed-to-predicted tissue and uncertainty-field mappings.
#|
#| output_files:
#|   - name: realised_tissue_productivity_comparison_maliau_2.csv
#|     path: data/derived/plant/output_data/validation/comparisons
#|     description: |
#|       One row per observed plot and mapped tissue, with observed and predicted
#|       values, observed SE, predicted SD, units, spatial/temporal extents and
#|       aggregation statuses. Predicted SD describes pooled cell-timestep
#|       variability, not predictive uncertainty.
#|
#| package_dependencies:
#|   - yaml
#|
#| usage_notes: |
#|   Run from this script's directory because paths are relative. First run
#|   master_observed_data_processing.R to generate observations and observed
#|   metadata, then master_predicted_outputs_processing.R to generate model
#|   outputs. The mapping YAML controls which variables are compared; update it
#|   to add or remove tissues. Observed values are plot-level and
#|   period-averaged; predicted values and SDs are pooled across cells and
#|   timesteps within each observed measurement period. Predicted SD represents
#|   pooled variability, not predictive uncertainty.
#| ---

observed_data_file <- "../../../../../data/derived/plant/output_data/validation/observed_data_processing/carbon_balance_components_maliau.csv"
predicted_outputs_file <- "../../../../../data/derived/plant/output_data/validation/predicted_outputs_processing/realised_tissue_productivity_maliau_2.csv"
observed_metadata_file <- "../metadata/master_observed_data_processing_metadata.yml"

output_dir <- "../../../../../data/derived/plant/output_data/validation/comparisons"
figure_dir <- file.path(output_dir, "comparisons_figures_maliau_2")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figure_dir, recursive = TRUE, showWarnings = FALSE)

validation_data <- utils::read.csv(
  observed_data_file,
  stringsAsFactors = FALSE,
  check.names = FALSE
)
model_data <- utils::read.csv(
  predicted_outputs_file,
  stringsAsFactors = FALSE,
  check.names = FALSE
)
observed_metadata <- yaml::yaml.load_file(observed_metadata_file)

# Look up one variable's spatial_extent/temporal_extent from a master
# metadata object, by output file name and variable name, so the comparison
# always reflects the upstream scripts' current metadata.
get_variable_extent <- function(metadata, output_file_name, variable_name) {
  for (script in metadata$scripts) {
    for (output_file in script$output_files) {
      if (!identical(output_file$name, output_file_name)) {
        next
      }
      for (variable in output_file$variables) {
        if (identical(variable$name, variable_name)) {
          return(list(
            spatial_extent = variable$spatial_extent,
            temporal_extent = variable$temporal_extent,
            period_start = variable$period_start,
            period_end = variable$period_end
          ))
        }
      }
    }
  }
  stop(sprintf(
    "Variable %s not found in output file %s metadata.",
    variable_name,
    output_file_name
  ))
}

# Load validation contract and generate variable_map dynamically
contract <- yaml::yaml.load_file(
  "../variable_mapping/realised_tissue_productivity_mapping_maliau_2.yml"
)
variable_map_list <- lapply(contract$variable_mappings, function(m) {
  data.frame(
    validation_variable = m$observed$variable,
    validation_se = m$observed$se_variable,
    predicted_variable = m$predicted$variable,
    predicted_sd_variable = m$predicted$sd_variable,
    predicted_period_variable = sub(
      "_mean$",
      "_selected_period",
      m$predicted$variable
    ),
    stringsAsFactors = FALSE
  )
})
variable_map <- do.call(rbind, variable_map_list)
variable_map_dynamic <- do.call(rbind, variable_map_list)

# Woody stem productivity -----------------------------------------------
variable_map <- variable_map_dynamic

# Shared validation, prediction selection, and merge logic

# Confirm that every variable named in the mapping is present in the relevant
# input table before accessing any columns dynamically.
required_validation_columns <- c(
  variable_map$validation_variable,
  variable_map$validation_se,
  "ForestPlotsCode",
  "SAFEPlotName",
  "PlotName"
)
required_model_columns <- c(
  variable_map$predicted_variable,
  variable_map$predicted_sd_variable,
  variable_map$predicted_period_variable,
  "cell_id",
  "units"
)
missing_validation_columns <- setdiff(
  required_validation_columns,
  names(validation_data)
)
missing_model_columns <- setdiff(
  required_model_columns,
  names(model_data)
)
missing_columns <- c(missing_validation_columns, missing_model_columns)
if (length(missing_columns) > 0) {
  stop(
    sprintf(
      "Comparison columns are missing: %s",
      paste(missing_columns, collapse = ", ")
    )
  )
}

# Predicted mean/sd/period columns are NA outside each tissue's pooled period.
model_units <- unique(model_data$units)
if (length(model_units) != 1) {
  stop("Predicted output must have exactly one units value.")
}
expected_units <- model_units

# Resolve one predicted value for each mapped variable from the pooled,
# non-missing mean/sd.
predicted_selection <- lapply(
  seq_len(nrow(variable_map)),
  function(variable_index) {
    predicted_variable <- variable_map$predicted_variable[variable_index]
    predicted_sd_variable <- variable_map$predicted_sd_variable[
      variable_index
    ]
    predicted_period_variable <- variable_map$predicted_period_variable[
      variable_index
    ]
    predicted_values <- unique(model_data[[predicted_variable]][
      !is.na(model_data[[predicted_variable]])
    ])
    if (length(predicted_values) != 1) {
      stop(sprintf("Expected one predicted value for %s.", predicted_variable))
    }
    pooled_rows <- !is.na(model_data[[predicted_variable]])
    selected_periods <- unique(as.character(
      model_data[[predicted_period_variable]][
        pooled_rows & !is.na(model_data[[predicted_period_variable]])
      ]
    ))
    if (length(selected_periods) != 1) {
      stop(sprintf(
        "Expected one selected period for %s.",
        predicted_variable
      ))
    }
    predicted_cell_ids <- sort(unique(model_data$cell_id[
      pooled_rows & !is.na(model_data$cell_id)
    ]))
    if (length(predicted_cell_ids) == 0) {
      stop(sprintf("No pooled cells found for %s.", predicted_variable))
    }
    list(
      value = predicted_values,
      variable = predicted_variable,
      period = selected_periods,
      cell_ids = predicted_cell_ids,
      sd = unique(model_data[[predicted_sd_variable]][
        !is.na(model_data[[predicted_sd_variable]])
      ])
    )
  }
)
predicted_values <- vapply(
  predicted_selection,
  function(selection) selection$value,
  numeric(1)
)
predicted_sd <- vapply(
  predicted_selection,
  function(selection) selection$sd,
  numeric(1)
)
predicted_variables <- vapply(
  predicted_selection,
  function(selection) selection$variable,
  character(1)
)
predicted_periods <- vapply(
  predicted_selection,
  function(selection) selection$period,
  character(1)
)
predicted_spatial_extents <- vapply(
  predicted_selection,
  function(selection) paste(selection$cell_ids, collapse = "; "),
  character(1)
)

# Repeat the regional predicted value for each validation plot. This creates a
# merged structural table without adding comparison metrics yet.
comparison_rows <- lapply(
  seq_len(nrow(variable_map)),
  function(variable_index) {
    validation_variable <- variable_map$validation_variable[variable_index]
    validation_se_variable <- variable_map$validation_se[variable_index]
    predicted_variable <- predicted_variables[variable_index]
    predicted_value <- predicted_values[variable_index]
    observed_extent <- get_variable_extent(
      observed_metadata,
      basename(observed_data_file),
      validation_variable
    )
    observed_period_start <- observed_extent$period_start
    observed_period_end <- observed_extent$period_end
    observed_period_dates <- as.Date(c(
      observed_period_start,
      observed_period_end
    ))
    if (length(observed_period_dates) != 2 || anyNA(observed_period_dates)) {
      stop(sprintf(
        "Observed period metadata is invalid for %s.",
        validation_variable
      ))
    }
    observed_period <- paste(
      as.character(observed_period_dates),
      collapse = " to "
    )

    lapply(seq_len(nrow(validation_data)), function(plot_index) {
      observed_value <- validation_data[[validation_variable]][plot_index]
      observed_se_value <- validation_data[[validation_se_variable]][plot_index]
      data.frame(
        ForestPlotsCode = validation_data$ForestPlotsCode[plot_index],
        SAFEPlotName = validation_data$SAFEPlotName[plot_index],
        PlotName = validation_data$PlotName[plot_index],
        observed_variable = validation_variable,
        predicted_variable = predicted_variable,
        observed_spatial_extent = validation_data$SAFEPlotName[plot_index],
        predicted_spatial_extent = predicted_spatial_extents[variable_index],
        observed_temporal_extent = observed_period,
        predicted_temporal_extent = predicted_periods[variable_index],
        observed_spatial_aggregation = "exact",
        predicted_spatial_aggregation = "pooled",
        observed_temporal_aggregation = "pooled",
        predicted_temporal_aggregation = "pooled",
        observed_units = expected_units,
        predicted_units = expected_units,
        observed_value = observed_value,
        observed_se = observed_se_value,
        predicted_value = predicted_value,
        predicted_spatial_sd = predicted_sd[variable_index],
        stringsAsFactors = FALSE
      )
    })
  }
)

comparison_data <- do.call(rbind, unlist(comparison_rows, recursive = FALSE))
row.names(comparison_data) <- NULL

# Write one merged row per validation plot and mapped variable.
write.csv(
  comparison_data,
  file.path(
    output_dir,
    "realised_tissue_productivity_comparison_maliau_2.csv"
  ),
  row.names = FALSE
)
