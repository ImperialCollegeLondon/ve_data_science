#| ---
#| title: total_tree_standing_carbon_mass_maliau
#|
#| description: |
#|   Estimates plot-level stem, leaf and fine-root carbon mass for all trees
#|   measured in the 2014 SAFE census, including recruits, in OG plots selected
#|   within the Maliau 2 grid. It applies published DBH allometries and carbon
#|   fractions, and converts coarse-root estimates to fine-root mass using a
#|   published coarse-to-fine root ratio.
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
#|   - name: tree_census_11_20.xlsx
#|     path: data/primary/plant/tree_census
#|     description: |
#|       SAFE Project tree census for 2011-2020. This script uses 2014 DBH,
#|       plot IDs and census dates to estimate carbon mass for trees measured
#|       in 2014. Source: https://doi.org/10.5281/zenodo.14882506
#|
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau 2 grid bounds used to select intersecting OG plots.
#|   - name: gazetteer.geojson
#|     path: data/primary/site
#|     description: SAFE plot centroid coordinates used for the grid-intersection filter.
#|   - name: inagawa_nutrients_wood_density.xlsx
#|     path: data/primary/plant/traits_data
#|     description: Wood-tissue carbon measurements used to calculate the mean wood carbon fraction.
#|   - name: both_tree_functional_traits.xlsx
#|     path: data/primary/plant/traits_data
#|     description: Tree functional-trait data used to calculate leaf carbon fraction for the selected Maliau plots.
#|
#| output_files:
#|   - name: total_tree_standing_carbon_mass_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       One summary row per selected OG plot. Contains 2014 stem, leaf and
#|       fine-root carbon mass and standard errors, scaled to kg C per hectare,
#|       together with plot area, centroid and mean census date.
#|     variables:
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: null
#|         description: SAFE identifier for each observed census plot.
#|       - name: plot_area_m2
#|         type: numeric
#|         units: m2
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: null
#|         description: Area of each OG census plot.
#|       - name: plot_area_ha
#|         type: numeric
#|         units: ha
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: null
#|         description: Area of each OG census plot in hectares.
#|       - name: plot_x
#|         type: numeric
#|         units: degrees longitude
#|         spatial_extent: One centroid per selected OG plot.
#|         temporal_extent: null
#|         description: Plot centroid longitude in WGS84.
#|       - name: plot_y
#|         type: numeric
#|         units: degrees latitude
#|         spatial_extent: One centroid per selected OG plot.
#|         temporal_extent: null
#|         description: Plot centroid latitude in WGS84.
#|       - name: census_date_2014
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date from the 2014 census.
#|         description: Mean date of the 2014 census for the plot.
#|       - name: obs_total_stem_mass_2014_kg_ha
#|         type: numeric
#|         units: kg C ha-1
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date stored in census_date_2014.
#|         description: Plot stem carbon mass estimated from 2014 DBH values.
#|       - name: obs_total_stem_mass_2014_se_kg_ha
#|         type: numeric
#|         units: kg C ha-1
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date stored in census_date_2014.
#|         description: SE from the allometric parameter uncertainties.
#|       - name: obs_total_leaf_mass_2014_kg_ha
#|         type: numeric
#|         units: kg C ha-1
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date stored in census_date_2014.
#|         description: Plot leaf carbon mass estimated from 2014 DBH values.
#|       - name: obs_total_leaf_mass_2014_se_kg_ha
#|         type: numeric
#|         units: kg C ha-1
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date stored in census_date_2014.
#|         description: SE from the allometric parameter uncertainties.
#|       - name: obs_total_fine_root_mass_2014_kg_ha
#|         type: numeric
#|         units: kg C ha-1
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date stored in census_date_2014.
#|         description: |
#|           Fine-root carbon mass estimated from 2014 DBH using Riutta et al.
#|           (2018) coarse-root allometry and the Kenzo et al. (2015)
#|           coarse-to-fine root biomass ratio.
#|       - name: obs_total_fine_root_mass_2014_se_kg_ha
#|         type: numeric
#|         units: kg C ha-1
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Per-plot date stored in census_date_2014.
#|         description: |
#|           SE from coarse-to-fine root biomass ratio uncertainty only;
#|           uncertainty in the allometric prediction is not included.
#|
#| package_dependencies:
#|   - readxl
#|   - sf
#|   - toml
#|   - dplyr
#|
#| usage_notes: |
#|   Run directly or through master_observed_data_processing.R from this
#|   script's directory because input and output paths are relative. Plots are
#|   selected by whether their gazetteer centroids fall within the Maliau 2
#|   bounds; if none fall inside, all OG plots are retained. The output uses
#|   2014 DBH records with measurements, including recruits, and converts
#|   25 m by 25 m plot totals to kg C per hectare. Stem and leaf standard errors
#|   propagate shared allometric-parameter uncertainty; fine-root standard
#|   errors include coarse-to-fine ratio uncertainty only, not allometric
#|   uncertainty.
#| ---

# Load required packages
library(readxl)
library(sf)
library(toml)
library(dplyr)

# Steps:

# - load census data and clean up (keep only dbh columns across years, only
# trees that are still alive, subset to all OG plots, etc.)

date_columns <- c(64, 68)
# The Census11_20 sheet contains 239 columns.
column_types <- rep("guess", 239)
column_types[date_columns] <- "date"

tree_census_11_20 <- read_excel(
  "../../../../../data/primary/plant/tree_census/tree_census_11_20.xlsx",
  sheet = "Census11_20",
  skip = 9,
  col_names = TRUE,
  col_types = column_types
)

names(tree_census_11_20)

# Subset to all OG plots
tree_census_11_20 <-
  tree_census_11_20[tree_census_11_20$Block %in% c("OG1", "OG2", "OG3"), ]

# Habit_IND should always be T (tree) - there are several vines so exclude these
unique(tree_census_11_20$Habit_IND)
sum(tree_census_11_20$Habit_IND == "V")
tree_census_11_20 <- tree_census_11_20[tree_census_11_20$Habit_IND == "T", ]

# Subset to columns 1:75 and 214:227
tree_census_11_20 <-
  tree_census_11_20[, c(1:75, 214:227)]

# - load maliau_2 grid definition and SAFE gazetteer, then define which OG plots
# are located within the maliau_2 grid (if none fit then use average across all OG plots)
# - based on the above, subset tree census to relevant OG plots only

grid_definition <-
  read_toml(
    "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"
  )

safe_gazetteer <-
  st_read("../../../../../data/primary/site/gazetteer.geojson", quiet = TRUE)

# Unique PlotID
OG_PlotID <- unique(tree_census_11_20$PlotID)

# Copy x and y from gazetteer to census data
tree_census_11_20$centroid_x <- NA
tree_census_11_20$centroid_y <- NA

for (i in unique(OG_PlotID)) {
  tree_census_11_20$centroid_x[tree_census_11_20$PlotID == i] <-
    safe_gazetteer$centroid_x[safe_gazetteer$location == i]
  tree_census_11_20$centroid_y[tree_census_11_20$PlotID == i] <-
    safe_gazetteer$centroid_y[safe_gazetteer$location == i]
}

# Define which OG_PlotID falls within maliau_2 grid
# Bounds are ordered as minimum longitude, minimum latitude, maximum longitude,
# and maximum latitude.
maliau_2_bounds <- unlist(grid_definition$Scenario$maliau_2$wgs84_bounds)

in_simulation_grid <- with(
  tree_census_11_20,
  centroid_x >= maliau_2_bounds[1] &
    centroid_y >= maliau_2_bounds[2] &
    centroid_x <= maliau_2_bounds[3] &
    centroid_y <= maliau_2_bounds[4]
)

simulation_plot_ids <- unique(tree_census_11_20$PlotID[which(
  in_simulation_grid
)])
# Keep all OG plots when the gazetteer has no plot inside the grid.
if (length(simulation_plot_ids) == 0) {
  simulation_plot_ids <- OG_PlotID
}

print(simulation_plot_ids)

# We can see that 9 OG2 plots are included in the maliau_2 scenario
# Below we subset the tree census to focus on these 9 plots
tree_census_11_20 <-
  tree_census_11_20[tree_census_11_20$PlotID %in% simulation_plot_ids, ]

# Add a quick plot that plots the 9 OG2 plots on top of the maliau_2 grid

maliau_2_plot_data <-
  safe_gazetteer[safe_gazetteer$location %in% simulation_plot_ids, ]

plot(
  maliau_2_plot_data$centroid_x,
  maliau_2_plot_data$centroid_y,
  asp = 1,
  pch = 19,
  xlim = maliau_2_bounds[c(1, 3)],
  ylim = maliau_2_bounds[c(2, 4)],
  xlab = "Longitude",
  ylab = "Latitude",
  main = "Selected OG plots and Maliau-2 grid"
)

# Draw regular cell boundaries across the full grid extent. `seq()` spaces
# the boundaries evenly between the minimum and maximum coordinates. The
# number of boundaries is the number of cells plus one outer boundary.
abline(
  v = seq(
    maliau_2_bounds[1],
    maliau_2_bounds[3],
    length.out = grid_definition$Scenario$maliau_2$cell_nx + 1
  ),
  h = seq(
    maliau_2_bounds[2],
    maliau_2_bounds[4],
    length.out = grid_definition$Scenario$maliau_2$cell_ny + 1
  ),
  col = "grey80",
  lty = 3
)

rect(
  xleft = maliau_2_bounds[1],
  ybottom = maliau_2_bounds[2],
  xright = maliau_2_bounds[3],
  ytop = maliau_2_bounds[4],
  border = "red",
  lwd = 2
)
text(
  maliau_2_plot_data$centroid_x,
  maliau_2_plot_data$centroid_y,
  labels = maliau_2_plot_data$location,
  pos = 3,
  cex = 0.7
)

# Nice, from the plot above we can get an idea of how many cells we'll be able
# to validate. It looks like 12 cells total (since some overlap multiple cells)

# For this script, we can only use census years where all trees within the plot
# were measured. For example, if only half the plot was measured during a
# particular year, then we cannot use that year for calculating the total plot
# carbon mass for that particular validation date.
# Keep in mind that some NA values may be because the tree was recruited in a
# specific year (i.e. it didn't exist in early census years; in which case the
# NA value is valid).
# We should also check for any incorrect DBH entries for years where trees were
# already reported as dead.

# On closer inspection, it appears only 2014 has (new) recruits measured. This
# means that all the other years do not truly capture the TOTAL plot carbon mass.
# Therefore, we will subset the census data to use 2014 trees only.

# Check census years to check
names(tree_census_11_20)

# For each plot, we should check which census years have complete data
# In terms of date, some variation is fine, as long as it fits within the same month

simulation_plot_ids
selected_columns <- c(4:6, 12:15, 40:51, 64:75, 88)

OG2_720 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_720",
  c(selected_columns)
]
# Periods to use: 2014

OG2_721 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_721",
  c(selected_columns)
]
# Periods to use: 2014

OG2_722 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_722",
  c(selected_columns)
]
# Periods to use: 2014

OG2_723 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_723",
  c(selected_columns)
]
# Periods to use: 2014

OG2_724 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_724",
  c(selected_columns)
]
# Periods to use: 2014

OG2_725 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_725",
  c(selected_columns)
]
# Periods to use: 2014

OG2_726 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_726",
  c(selected_columns)
]
# Periods to use: 2014

OG2_727 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_727",
  c(selected_columns)
]
# Periods to use: 2014

OG2_728 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_728",
  c(selected_columns)
]
# Periods to use: 2014

# So, we can subset to 2014

names(tree_census_11_20)
tree_census_11_20 <- tree_census_11_20[
  tree_census_11_20$PlotID %in% simulation_plot_ids,
  c(4:6, 12:15, 17:21, 44, 68, 90, 91)
]

tree_census_11_20$DBH2014_mm_clean <-
  as.numeric(tree_census_11_20$DBH2014_mm_clean)

# - add wood density if using Riutta et al. (2018) (Chave) method (not used for now)
# - for Kenzo et al. (2009) method wood density is not required (so proceed)

# - then apply allometric equations from Kenzo et al. (2009)
# https://doi.org/10.1007/s10310-009-0149-1
# to the dbh values to obtain "observed" stem mass, leaf mass, aboveground mass,
# fine root mass.

#####

# Calculate sapwood carbon content (needed to convert wood density later on)

# Load wood nutrients data and clean up a bit

inagawa_data <- read_excel(
  "../../../../../data/primary/plant/traits_data/inagawa_nutrients_wood_density.xlsx",
  sheet = "Nutrients",
  col_names = FALSE
)

max(nrow(inagawa_data))
colnames(inagawa_data) <- inagawa_data[7, ]
inagawa_data <- inagawa_data[8:427, ]
names(inagawa_data)

inagawa_data <- inagawa_data[, c("Species", "TissueType", "C_total")]
colnames(inagawa_data) <- c("species", "TissueType", "C_total")

inagawa_data$C_total <- as.numeric(inagawa_data$C_total)

# Because we only have 10 unique species, we'll use the mean across species

temp <- inagawa_data[, c("species", "TissueType", "C_total")]
unique(temp$TissueType)
temp <- temp[temp$TissueType == "Wood", ]

temp <- temp %>%
  group_by(species) %>%
  mutate(C_total_mean = mean(as.numeric(C_total), na.rm = TRUE)) %>%
  ungroup()

temp <- temp[, c("species", "TissueType", "C_total_mean")]
temp <- unique(temp)

mean(temp$C_total_mean) # Use 45.6% carbon content for Wood

#####

# Load leaf carbon content dataset
both_tree_functional_traits <- read_excel(
  "../../../../../data/primary/plant/traits_data/both_tree_functional_traits.xlsx",
  sheet = "Tree_functional_traits",
  col_names = FALSE
)

both_data <- both_tree_functional_traits
max(nrow(both_data))
colnames(both_data) <- both_data[7, ]
both_data <- both_data[8:724, ]
names(both_data)

both_data <- both_data[,
  c(
    "forest_type",
    "forestplots_name",
    "branch_type",
    "tree_id",
    "C_perc"
  )
]

both_data$C_perc <- as.numeric(both_data$C_perc)
both_data <- na.omit(both_data)
mean(both_data$C_perc)
mean(both_data$C_perc[both_data$forestplots_name %in% c("MLA-01", "MLA-02")])
# Use 44.3% mean leaf carbon content

#####

# obs_stem_mass
# For allometric equations, see Kenzo et al. (2009)
# https://doi.org/10.1007/s10310-009-0149-1
# Stem dry biomass = 0.0822*dbh^2.48
# SE: a = 0.0152 and b = 0.08 (y = ax^b)
# carbon content used = 45.6%
# Calculate carbon mass for each tree. DBH is converted from millimetres to
# centimetres before applying the allometric equation.
# Returns carbon mass in kg C per tree.
calculate_allometric_carbon <- function(
  dbh_mm,
  coefficient,
  exponent,
  carbon_fraction
) {
  dbh_cm <- as.numeric(dbh_mm) / 10
  valid <- !is.na(dbh_cm) & dbh_cm > 0
  carbon_mass <- rep(NA_real_, length(dbh_cm))

  dry_mass <- coefficient * dbh_cm[valid]^exponent
  carbon_mass[valid] <- dry_mass * carbon_fraction

  carbon_mass
}

# Calculate one SE for the total mass of a plot. The same fitted parameters
# apply to every tree, so their uncertainty is shared rather than independent.
# The derivatives describe how much the total plot mass changes when parameter
# a or b changes. They are combined with the reported parameter SEs.
# Returns the SE of total plot carbon mass in kg C per plot, before area scaling.
calculate_plot_se <- function(
  dbh_mm,
  coefficient,
  exponent,
  coefficient_se,
  exponent_se,
  carbon_fraction
) {
  dbh_cm <- as.numeric(dbh_mm) / 10
  valid <- !is.na(dbh_cm) & dbh_cm > 0
  dbh_cm <- dbh_cm[valid]

  derivative_a <- carbon_fraction * sum(dbh_cm^exponent)
  derivative_b <- carbon_fraction *
    sum(
      coefficient * dbh_cm^exponent * log(dbh_cm)
    )

  sqrt(
    (derivative_a * coefficient_se)^2 +
      (derivative_b * exponent_se)^2
  )
}

total_stem_2014_kg_c_tree <- calculate_allometric_carbon(
  tree_census_11_20$DBH2014_mm_clean,
  coefficient = 0.0822,
  exponent = 2.48,
  carbon_fraction = 0.456
)

tree_census_11_20$obs_total_stem_mass_2014_kg_c_tree <- total_stem_2014_kg_c_tree

#####

# obs_leaf_mass
# For allometric equations, see Kenzo et al. (2009)
# https://doi.org/10.1007/s10310-009-0149-1
# Leaf dry biomass = 0.0442*dbh^1.67
# SE: a = 0.0148 and b = 0.14 (y = ax^b)
# carbon content used = 44.30682% (see Both et al., above)

total_leaf_2014_kg_c_tree <- calculate_allometric_carbon(
  tree_census_11_20$DBH2014_mm_clean,
  coefficient = 0.0442,
  exponent = 1.67,
  carbon_fraction = 0.4430682
)

tree_census_11_20$obs_total_leaf_mass_2014_kg_c_tree <- total_leaf_2014_kg_c_tree

#####

# Riutta et al. (2018) coarse-root allometry and carbon fraction, converted to
# fine roots using the Kenzo et al. (2015) coarse-to-fine biomass ratio.

# Calculation notes (from Table 4 in Kenzo et al., 2015, Balai Ringin site):
#   - Coarse root biomass (C): 38.8 ± 2.5 Mg ha^-1
#   - Total small/fine root biomass (F): 2.8 ± 0.5 Mg ha^-1 (depth <= 10 cm) +
#     3.0 ± 0.5 Mg ha^-1 (depth > 10 cm) = 5.8 Mg ha^-1
#   - Combined SE for F (assuming independence): sqrt(0.5^2 + 0.5^2) = 0.707 Mg ha^-1
#   - Ratio (R = C / F): 38.8 / 5.8 = 6.6897 (~6.69)
#   - Propagated SE (first-order Taylor approximation, zero covariance assumed):
#     R * sqrt((SE_C / C)^2 + (SE_F / F)^2) = 6.6897 * sqrt((2.5 / 38.8)^2 + (0.707 / 5.8)^2) = 0.922 (~0.92)

coarse_to_fine_ratio <- 6.69 #
coarse_to_fine_ratio_se <- 0.92
total_fine_root_2014_kg_c_tree <- calculate_allometric_carbon(
  tree_census_11_20$DBH2014_mm_clean,
  coefficient = 0.023,
  exponent = 2.59,
  carbon_fraction = 0.474
) /
  coarse_to_fine_ratio

tree_census_11_20$obs_total_fine_root_mass_2014_kg_c_tree <-
  total_fine_root_2014_kg_c_tree

#####

# Now calculate the mass and se per plot and standardize to kg per hectare

# Each OG plot is 25 m by 25 m. Scale its 625 m2 total by 10000 / 625 = 16.
plot_area_m2 <- 25 * 25
plot_to_hectare <- 10000 / plot_area_m2

tree_mass_columns <- c(
  "obs_total_stem_mass_2014_kg_c_tree",
  "obs_total_leaf_mass_2014_kg_c_tree",
  "obs_total_fine_root_mass_2014_kg_c_tree"
)

plot_mass_columns <- c(
  "obs_total_stem_mass_2014_kg_c_plot",
  "obs_total_leaf_mass_2014_kg_c_plot",
  "obs_total_fine_root_mass_2014_kg_c_plot"
)

hectare_mass_columns <- c(
  "obs_total_stem_mass_2014_kg_ha",
  "obs_total_leaf_mass_2014_kg_ha",
  "obs_total_fine_root_mass_2014_kg_ha"
)

plot_summary <- aggregate(
  tree_census_11_20[tree_mass_columns],
  by = list(PlotID = tree_census_11_20$PlotID),
  FUN = sum,
  na.rm = TRUE
)

# Aggregation gives kg C per plot; area scaling converts it to kg C per hectare.
names(plot_summary)[match(tree_mass_columns, names(plot_summary))] <-
  plot_mass_columns
plot_summary$plot_area_m2 <- plot_area_m2
plot_summary$plot_area_ha <- plot_area_m2 / 10000

plot_summary[plot_mass_columns] <-
  plot_summary[plot_mass_columns] * plot_to_hectare
names(plot_summary)[match(plot_mass_columns, names(plot_summary))] <-
  hectare_mass_columns

# Plot SEs use the shared-parameter calculation above, rather than treating
# each tree SE as independent. Apply the same area conversion to the SE.
# For allometric equations, see Kenzo et al. (2009)
# https://doi.org/10.1007/s10310-009-0149-1
plot_groups <- split(tree_census_11_20, tree_census_11_20$PlotID)

plot_summary$obs_total_stem_mass_2014_se_kg_ha <- vapply(
  plot_groups,
  function(plot_data) {
    calculate_plot_se(
      plot_data$DBH2014_mm_clean,
      coefficient = 0.0822,
      exponent = 2.48,
      coefficient_se = 0.0152,
      exponent_se = 0.08,
      carbon_fraction = 0.456
    ) *
      plot_to_hectare
  },
  numeric(1)
)

plot_summary$obs_total_leaf_mass_2014_se_kg_ha <- vapply(
  plot_groups,
  function(plot_data) {
    calculate_plot_se(
      plot_data$DBH2014_mm_clean,
      coefficient = 0.0442,
      exponent = 1.67,
      coefficient_se = 0.0148,
      exponent_se = 0.14,
      carbon_fraction = 0.4430682
    ) *
      plot_to_hectare
  },
  numeric(1)
)

plot_summary$obs_total_fine_root_mass_2014_se_kg_ha <-
  plot_summary$obs_total_fine_root_mass_2014_kg_ha *
  coarse_to_fine_ratio_se /
  coarse_to_fine_ratio

# Add census date as column

# The census date columns were forced to load as dates above.

# Use each plot's mean census date because each census lasted several days.
plot_dates <- aggregate(
  tree_census_11_20[c("Date_2014")],
  by = list(PlotID = tree_census_11_20$PlotID),
  FUN = mean,
  na.rm = TRUE
)
plot_dates <- plot_dates[match(plot_summary$PlotID, plot_dates$PlotID), ]

plot_summary$census_date_2014 <- plot_dates$Date_2014

# Add plot x and y before writing file
plot_coordinates <- unique(
  tree_census_11_20[c("PlotID", "centroid_x", "centroid_y")]
)
plot_summary$plot_x <-
  plot_coordinates$centroid_x[
    match(plot_summary$PlotID, plot_coordinates$PlotID)
  ]
plot_summary$plot_y <-
  plot_coordinates$centroid_y[
    match(plot_summary$PlotID, plot_coordinates$PlotID)
  ]

# Ordered with the predicted mass and its standard error for each year
variables <- c(
  "PlotID",
  "plot_area_m2",
  "plot_area_ha",
  "plot_x",
  "plot_y",
  "obs_total_stem_mass_2014_kg_ha",
  "obs_total_stem_mass_2014_se_kg_ha",
  "obs_total_leaf_mass_2014_kg_ha",
  "obs_total_leaf_mass_2014_se_kg_ha",
  "obs_total_fine_root_mass_2014_kg_ha",
  "obs_total_fine_root_mass_2014_se_kg_ha",
  "census_date_2014"
)

plot_summary <- plot_summary[, variables]

# Output directory and file path
output_dir <- "../../../../../data/derived/plant/output_data/validation/observed_data_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_file <- file.path(
  output_dir,
  "total_tree_standing_carbon_mass_maliau.csv"
)

# Write cleaned CSV file
write.csv(plot_summary, output_file, row.names = FALSE)
