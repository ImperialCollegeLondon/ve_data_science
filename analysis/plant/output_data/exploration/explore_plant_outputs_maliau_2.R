#| ---
#| title: explore_plant_outputs_maliau_2
#|
#| description: |
#|   Load Virtual Ecosystem outputs from NetCDF and inspect the available
#|   variables, dimensions, and plant-related outputs.
#|
#| virtual_ecosystem_module: Plant
#|
#| author:
#|   - Arne Scheire
#|
#| status: wip
#|
#| input_files:
#|   - name: model_data.nc
#|     path: data/scenarios/maliau/maliau_2/out/model_data.nc
#|     description: |
#|       NetCDF dataset containing the Virtual Ecosystem model outputs.
#|
#| package_dependencies:
#|   - reticulate
#|   - purrr
#|   - ggplot2
#|   - xarray (Python, from the repository .venv)
#|   - toml
#|   - sf
#|
#| usage_notes: |
#|   Update the input path for the VE simulation being explored. The script is
#|   exploratory and will be extended as plant output variables are identified.
#|
#|   Uses the repository's uv-managed `.venv` via reticulate to import the
#|   installed `virtual_ecosystem` package for the PlantsModel variable list.
#| ---

# Load required packages
library(reticulate)
library(purrr)
library(toml)
library(sf)

#####

# Read the outputs group from the existing NetCDF file.
nc_path <- "../../../../data/scenarios/maliau/maliau_2/out/model_data.nc"
use_virtualenv("../../../../.venv", required = TRUE)
xr <- import("xarray")
python_builtins <- import_builtins()
output_dataset <- xr$open_dataset(nc_path, group = "outputs")
output_variable_names <- reticulate::py_to_r(
  python_builtins$list(output_dataset$data_vars)
)
ve_output_units <- purrr::map_chr(
  output_variable_names,
  function(variable_name) {
    attributes <- reticulate::py_to_r(output_dataset[[variable_name]]$attrs)
    unit <- attributes[["unit"]]
    if (is.null(unit)) {
      unit <- attributes[["units"]]
    }
    if (is.null(unit) || length(unit) == 0 || is.na(unit) || !nzchar(unit)) {
      "unit not specified"
    } else {
      as.character(unit)
    }
  }
) |>
  stats::setNames(output_variable_names)

ve_outputs <- purrr::map(output_variable_names, function(variable_name) {
  variable <- output_dataset[[variable_name]]
  output_array <- reticulate::py_to_r(variable$values)
  dimension_names <- reticulate::py_to_r(
    python_builtins$list(variable$dims)
  )
  dimension_values <- purrr::map(dimension_names, function(dimension_name) {
    as.character(reticulate::py_to_r(
      output_dataset$coords[[dimension_name]]$values
    ))
  })
  names(dimension_values) <- dimension_names
  dimnames(output_array) <- dimension_values
  output_array
}) |>
  stats::setNames(output_variable_names)

ve_outputs_dimensions <- purrr::map(ve_outputs, function(output_array) {
  stats::setNames(dim(output_array), names(dimnames(output_array)))
})

ve_output_axes <- data.frame(
  variable = names(ve_outputs_dimensions),
  axes = vapply(
    ve_outputs_dimensions,
    function(dimensions) paste(names(dimensions), collapse = " x "),
    character(1)
  ),
  dimension_lengths = vapply(
    ve_outputs_dimensions,
    function(dimensions) {
      paste(names(dimensions), dimensions, sep = "=", collapse = ", ")
    },
    character(1)
  ),
  stringsAsFactors = FALSE
)

variables_by_axes <- split(ve_output_axes$variable, ve_output_axes$axes)
ve_output_axes_summary <- data.frame(
  axes = names(variables_by_axes),
  variable_count = lengths(variables_by_axes),
  variables = vapply(
    variables_by_axes,
    paste,
    collapse = ", ",
    character(1)
  ),
  row.names = NULL
)
ve_output_axes_summary <- ve_output_axes_summary[
  order(-ve_output_axes_summary$variable_count),
]

# Map each grid coordinate to its bottom-left-origin, zero-based cell ID.
grid_cells <- expand.grid(
  x = as.numeric(reticulate::py_to_r(output_dataset$coords[["x"]]$values)),
  y = as.numeric(reticulate::py_to_r(output_dataset$coords[["y"]]$values))
)
grid_order <- order(grid_cells$y, grid_cells$x)
grid_cells$cell_id <- NA_integer_
grid_cells$cell_id[grid_order] <- seq_len(nrow(grid_cells)) - 1L
ve_cell_lookup <- grid_cells

ve_output_axes_summary

#####

# The section below generates a summary of which array variables belong to
# plants by extracting this from the VE code.
# The plant output variables are those listed on the PlantsModel class as
# "vars_updated" (i.e. variables the plants model writes each update step).

# Import the installed virtual_ecosystem package for its PlantsModel variable
# list from the same Python environment.
plants_model <- import("virtual_ecosystem.models.plants.plants_model")

# Variables the plants model writes/updates each step: these are the
# plant-related entries expected among the NetCDF output variables.
plant_vars_updated <- plants_model$PlantsModel$vars_updated

# Subset the loaded NetCDF outputs and their dimensions to plant variables.
# Only run this when you want to focus on plant variables only.
plant_outputs <- ve_outputs[names(ve_outputs) %in% plant_vars_updated]
plant_output_dimensions <- ve_outputs_dimensions[
  names(ve_outputs_dimensions) %in% plant_vars_updated
]

names(plant_outputs)
plant_output_dimensions

#####

# Add a section below that creates some basic and standardized figures to share.
# Note that we intentionally do not subset to plant variable only (for now)

# From ve_output_axes_summary, we can focus on:
# - time_index x y x x
# - time_index x layers x y x x
# - time_index x element x y x x
# - time_index x pft x element x y x x
# - time_index x day x y x x
# - time_index x day x layers x y x x
# - time_index x hour x layers x y x x
# - time_index x groundwater_layers x y x x
# - time_index x day x groundwater_layers x y x x

# Create one time-series figure per variable for the first four axis groups.
# The other groups have variables at daily or hourly scale, but are also
# included at monthly scale in one of the first four groups already.

# Each cell is a coloured line; additional axes are shown as separate facets.
plot_axis_groups <- list(
  c("time_index", "y", "x"),
  c("time_index", "layers", "y", "x"),
  c("time_index", "element", "y", "x"),
  c("time_index", "pft", "element", "y", "x")
)
plot_variables <- names(ve_outputs_dimensions)[vapply(
  ve_outputs_dimensions,
  function(dimensions) {
    any(vapply(
      plot_axis_groups,
      function(axes) setequal(names(dimensions), axes),
      logical(1)
    ))
  },
  logical(1)
)]

ve_output_plot_pdf <- file.path(dirname(nc_path), "ve_output_figures.pdf")
grDevices::pdf(
  file = ve_output_plot_pdf,
  width = 12,
  height = 8,
  onefile = TRUE
)

tryCatch(
  for (variable_name in plot_variables) {
    output_array <- ve_outputs[[variable_name]]
    plot_data <- do.call(
      expand.grid,
      c(
        dimnames(output_array),
        list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      )
    )
    plot_data$value <- as.vector(output_array)
    plot_data$time_index <- as.numeric(plot_data$time_index)
    plot_data$cell_id <- ve_cell_lookup$cell_id[match(
      paste(as.numeric(plot_data$x), as.numeric(plot_data$y)),
      paste(ve_cell_lookup$x, ve_cell_lookup$y)
    )]

    facet_axes <- setdiff(
      names(ve_outputs_dimensions[[variable_name]]),
      c("time_index", "y", "x")
    )
    figure <- ggplot2::ggplot(
      plot_data,
      ggplot2::aes(
        x = time_index,
        y = value,
        group = cell_id,
        colour = cell_id
      )
    ) +
      ggplot2::geom_line(alpha = 0.45, linewidth = 0.3) +
      ggplot2::scale_colour_viridis_c(name = "Cell ID") +
      ggplot2::labs(
        title = gsub("_", " ", variable_name),
        subtitle = if (length(facet_axes) == 0) {
          "One line per cell"
        } else {
          paste(
            "One line per cell; panels show",
            paste(facet_axes, collapse = " and ")
          )
        },
        x = "Time index",
        y = paste0(variable_name, " [", ve_output_units[[variable_name]], "]")
      ) +
      ggplot2::theme_minimal()

    if (length(facet_axes) > 0) {
      figure <- figure +
        ggplot2::facet_wrap(
          stats::reformulate(facet_axes),
          ncol = 4
        )
    }

    print(figure)
  },
  finally = grDevices::dev.off()
)

ve_output_plot_pdf

################################################################################

# Now we focus on the plants cohort data

# Input files and paths -----------------------------------------------------

grid_definition_path <-
  "../../../../data/derived/site/maliau/maliau_grid_definition.toml"
plants_cohort_data_path <-
  "../../../../data/scenarios/maliau/maliau_2/out/plants_cohort_data.csv"
compiled_configuration_path <-
  "../../../../data/scenarios/maliau/maliau_2/out/compiled_configuration.toml"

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
use_virtualenv("../../../../.venv", required = TRUE)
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

###

column_names <- names(
  data.table::fread(plants_cohort_data_path, nrows = 0)
)
print(column_names)

required_columns <- c(
  "cell_x",
  "cell_y",
  "cohort_id",
  "time_index",
  "pft_name",
  "n_individuals",
  "dbh",
  "stem_height",
  "crown_area",
  "crown_fraction",
  "stem_mass",
  "foliage_mass",
  "fine_root_mass",
  "sapwood_mass",
  "crown_r0",
  "crown_z_max",
  "whole_crown_gpp",
  "sapwood_respiration",
  "foliage_respiration",
  "fine_root_respiration",
  "foliage_turnover",
  "fine_root_turnover",
  "branch_turnover",
  "npp",
  "delta_dbh",
  "delta_stem_mass",
  "delta_foliage_mass",
  "delta_fine_root_mass",
  "foliage_C_biomass",
  "foliage_N_biomass",
  "foliage_P_biomass",
  "stem_C_biomass",
  "stem_N_biomass",
  "stem_P_biomass",
  "root_C_biomass",
  "root_N_biomass",
  "root_P_biomass",
  "fruit_C_biomass",
  "fruit_N_biomass",
  "fruit_P_biomass",
  "seed_C_biomass",
  "seed_N_biomass",
  "seed_P_biomass",
  "surplus_C_biomass",
  "surplus_N_biomass",
  "surplus_P_biomass"
)

cohort_population_sum_variables <- c(
  "stem_mass",
  "foliage_mass",
  "fine_root_mass",
  "sapwood_mass",
  "whole_crown_gpp",
  "npp",
  "sapwood_respiration",
  "foliage_respiration",
  "fine_root_respiration",
  "foliage_turnover",
  "fine_root_turnover",
  "branch_turnover",
  "delta_stem_mass",
  "delta_foliage_mass",
  "delta_fine_root_mass",
  "foliage_C_biomass",
  "foliage_N_biomass",
  "foliage_P_biomass",
  "stem_C_biomass",
  "stem_N_biomass",
  "stem_P_biomass",
  "root_C_biomass",
  "root_N_biomass",
  "root_P_biomass",
  "fruit_C_biomass",
  "fruit_N_biomass",
  "fruit_P_biomass",
  "seed_C_biomass",
  "seed_N_biomass",
  "seed_P_biomass",
  "surplus_C_biomass",
  "surplus_N_biomass",
  "surplus_P_biomass"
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

###

# For the basic plots we will multiply by n_individuals, and then sum across
# cohort within the same PFT, but not sum across PFTs.
# These plots are mainly to look at the patterns over time, and at differences
# between PFTS, they are not intended to represent the total magnitude.

names(plants_cohort_data)

# Scale extensive variables by cohort abundance.
plants_cohort_data[,
  (cohort_population_sum_variables) := lapply(
    .SD,
    `*`,
    n_individuals
  ),
  .SDcols = cohort_population_sum_variables
]

# Sum variables across cohorts within each cell, PFT, and timestep. Keep the
# original rows and identifiers, with each group's totals repeated on its rows.
cohort_group_columns <- c("cell_id", "pft_name", "time_index")
plants_cohort_data[,
  (cohort_population_sum_variables) := lapply(
    .SD,
    function(values) {
      if (all(is.na(values))) {
        NA_real_
      } else {
        sum(values, na.rm = TRUE)
      }
    }
  ),
  by = cohort_group_columns,
  .SDcols = cohort_population_sum_variables
]

# Subset to cell_id, PFT, time_index and variables of interest

names(plants_cohort_data)

plants_cohort_data <-
  plants_cohort_data[, c(
    "cell_id",
    "cohort_id",
    "time_index",
    "pft_name",
    "dbh",
    "stem_height",
    "crown_area",
    "crown_fraction",
    "stem_mass",
    "foliage_mass",
    "fine_root_mass",
    "sapwood_mass",
    "crown_r0",
    "crown_z_max",
    "whole_crown_gpp",
    "sapwood_respiration",
    "foliage_respiration",
    "fine_root_respiration",
    "foliage_turnover",
    "fine_root_turnover",
    "branch_turnover",
    "npp",
    "delta_dbh",
    "delta_stem_mass",
    "delta_foliage_mass",
    "delta_fine_root_mass",
    "foliage_C_biomass",
    "foliage_N_biomass",
    "foliage_P_biomass",
    "stem_C_biomass",
    "stem_N_biomass",
    "stem_P_biomass",
    "root_C_biomass",
    "root_N_biomass",
    "root_P_biomass",
    "fruit_C_biomass",
    "fruit_N_biomass",
    "fruit_P_biomass",
    "seed_C_biomass",
    "seed_N_biomass",
    "seed_P_biomass",
    "surplus_C_biomass",
    "surplus_N_biomass",
    "surplus_P_biomass"
  )]

# For units: see https://virtual-ecosystem.readthedocs.io/en/latest/using_the_ve/model_details/plants/data_export.html#allometry-allocation-and-growth-attributes
# dbh = m
# stem_height = m
# crown_area = m2
# crown_fraction = NA
# stem_mass = kg{C}
# foliage_mass = kg{C}
# fine_root_mass = kg{C}
# sapwood_mass = kg{C}
# crown_r0 = NA
# crown_z_max = m

# GPP, respiration, turnover and NPP = kg{C}
# delta_dbh = m
# delta_stem_mass = kg{C}
# delta_foliage_mass = kg{C}
# delta_fine_root_mass = kg{C}

# c_biomass = kg{C}
# n_biomass = kg{N}
# p_biomass = kg{P}

cohort_variable_units <- c(
  dbh = "m",
  stem_height = "m",
  crown_area = "m2",
  crown_fraction = "unitless",
  stem_mass = "kg{C}",
  foliage_mass = "kg{C}",
  fine_root_mass = "kg{C}",
  sapwood_mass = "kg{C}",
  crown_r0 = "unitless",
  crown_z_max = "m",
  whole_crown_gpp = "kg{C}",
  sapwood_respiration = "kg{C}",
  foliage_respiration = "kg{C}",
  fine_root_respiration = "kg{C}",
  foliage_turnover = "kg{C}",
  fine_root_turnover = "kg{C}",
  branch_turnover = "kg{C}",
  npp = "kg{C}",
  delta_dbh = "m",
  delta_stem_mass = "kg{C}",
  delta_foliage_mass = "kg{C}",
  delta_fine_root_mass = "kg{C}",
  foliage_C_biomass = "kg{C}",
  foliage_N_biomass = "kg{N}",
  foliage_P_biomass = "kg{P}",
  stem_C_biomass = "kg{C}",
  stem_N_biomass = "kg{N}",
  stem_P_biomass = "kg{P}",
  root_C_biomass = "kg{C}",
  root_N_biomass = "kg{N}",
  root_P_biomass = "kg{P}",
  fruit_C_biomass = "kg{C}",
  fruit_N_biomass = "kg{N}",
  fruit_P_biomass = "kg{P}",
  seed_C_biomass = "kg{C}",
  seed_N_biomass = "kg{N}",
  seed_P_biomass = "kg{P}",
  surplus_C_biomass = "kg{C}",
  surplus_N_biomass = "kg{N}",
  surplus_P_biomass = "kg{P}"
)

# Now plot each variable over time in similar style as earlier figures.

cohort_specific_variables <- c(
  "dbh",
  "delta_dbh",
  "stem_height",
  "crown_area",
  "crown_fraction",
  "crown_r0",
  "crown_z_max"
)
cohort_plot_variables <- setdiff(
  names(plants_cohort_data),
  c(
    "cell_id",
    "cohort_id",
    "time_index",
    "pft_name",
    cohort_specific_variables
  )
)
cohort_specific_variables <- intersect(
  cohort_specific_variables,
  names(plants_cohort_data)
)
cohort_figure_variables <- c(
  cohort_plot_variables,
  cohort_specific_variables
)

plants_cohort_plot_pdf <- file.path(
  dirname(plants_cohort_data_path),
  "plants_cohort_figures.pdf"
)
grDevices::pdf(
  file = plants_cohort_plot_pdf,
  width = 12,
  height = 8,
  onefile = TRUE
)

tryCatch(
  {
    for (variable_name in cohort_figure_variables) {
      is_cohort_specific <- variable_name %in% cohort_specific_variables
      plot_columns <- if (is_cohort_specific) {
        c("cell_id", "cohort_id", "time_index", "pft_name", variable_name)
      } else {
        c("cell_id", "time_index", "pft_name", variable_name)
      }
      plot_data <- plants_cohort_data[, ..plot_columns]

      if (is_cohort_specific) {
        plot_data[, line_group := interaction(cell_id, cohort_id)]
        plot_subtitle <- "One trace per cohort; panels by PFT"
      } else {
        plot_data <- unique(
          plot_data,
          by = c("cell_id", "time_index", "pft_name")
        )
        plot_data[, line_group := cell_id]
        plot_subtitle <- "One trace per cell; panels by PFT"
      }
      variable_unit <- cohort_variable_units[[variable_name]]

      figure <- ggplot2::ggplot(
        plot_data,
        ggplot2::aes(
          x = time_index,
          y = .data[[variable_name]],
          group = line_group,
          colour = cell_id
        )
      ) +
        ggplot2::geom_line(alpha = 0.45, linewidth = 0.3) +
        ggplot2::scale_colour_viridis_c(name = "Cell ID") +
        ggplot2::labs(
          title = gsub("_", " ", variable_name),
          subtitle = plot_subtitle,
          x = "Time index",
          y = paste0(variable_name, " [", variable_unit, "]")
        ) +
        ggplot2::facet_wrap(~pft_name, ncol = 2) +
        ggplot2::theme_minimal()

      print(figure)
    }
  },
  finally = grDevices::dev.off()
)

plants_cohort_plot_pdf
