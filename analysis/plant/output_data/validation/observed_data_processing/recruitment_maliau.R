#| ---
#| title: recruitment_maliau
#|
#| description: |
#|   Prepares observed seedling recruitment counts for SAFE old-growth plots
#|   selected within the Maliau 2 grid. It uses seedling censuses from 2012,
#|   2015 and 2017, retains seedlings with mean DBH at or below 10 mm, and
#|   standardises each plot's census count to one hectare. These are census-year
#|   counts, not annual recruitment rates.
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
#|   - name: seedling_census_12_17.xlsx
#|     path: data/primary/plant/tree_census
#|     description: |
#|       SAFE seedling census data for 2012, 2015 and 2017, including surveys
#|       around the 2015-16 El Niño drought. The script uses plot, tree type,
#|       census number and two DBH measurements. Source:
#|       https://doi.org/10.5281/zenodo.1400564
#|
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau 2 grid bounds used to select intersecting OG plots.
#|   - name: gazetteer.geojson
#|     path: data/primary/site
#|     description: SAFE plot centroid coordinates used for the grid-intersection filter.
#|
#| output_files:
#|   - name: recruitment_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       One summary record per selected OG plot, containing its identifier,
#|       centroid and area, plus the 2012, 2015 and 2017 counts of seedlings
#|       with mean DBH at or below 10 mm, standardised to one hectare.
#|     variables:
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: null
#|         description: SAFE identifier for each observed census plot.
#|       - name: centroid_x
#|         type: numeric
#|         units: degrees longitude
#|         spatial_extent: One centroid per selected OG plot.
#|         temporal_extent: null
#|         description: Plot centroid longitude in WGS84.
#|       - name: centroid_y
#|         type: numeric
#|         units: degrees latitude
#|         spatial_extent: One centroid per selected OG plot.
#|         temporal_extent: null
#|         description: Plot centroid latitude in WGS84.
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
#|       - name: recruitment_count_1cm_12_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: One value per selected OG plot, standardised to one hectare.
#|         temporal_extent: 2012 census.
#|         description: Count of seedlings with mean DBH at or below 10 mm per hectare in the 2012 census.
#|       - name: recruitment_count_1cm_15_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: One value per selected OG plot, standardised to one hectare.
#|         temporal_extent: 2015 census.
#|         description: Count of seedlings with mean DBH at or below 10 mm per hectare in the 2015 census.
#|       - name: recruitment_count_1cm_17_ha
#|         type: numeric
#|         units: count ha-1
#|         spatial_extent: One value per selected OG plot, standardised to one hectare.
#|         temporal_extent: 2017 census.
#|         description: Count of seedlings with mean DBH at or below 10 mm per hectare in the 2017 census.
#|
#|
#| package_dependencies:
#|   - readxl
#|   - sf
#|   - toml
#|   - dplyr
#|
#| usage_notes: |
#|   Run directly or through master_observed_data_processing.R from this
#|   script's directory because input and output paths are relative. The script
#|   keeps census 1 for 2012 because census 2 repeats the same trees, excludes
#|   vines and rows with missing mean DBH, and retains trees with mean DBH at or
#|   below 10 mm. Plots are selected by gazetteer centroid within the Maliau 2
#|   bounds; if none fall inside, all candidate OG plots are retained. Counts
#|   represent census-year snapshots, not annual rates, and are scaled from the
#|   5 m by 5 m seedling plot to one hectare.
#| ---

# Load required packages
library(readxl)
library(sf)
library(toml)
library(dplyr)

# Steps:

# - load census data and clean up

seedling_census_12_17 <- read_excel(
  "../../../../../data/primary/plant/tree_census/seedling_census_12_17.xlsx",
  sheet = "Censuses",
  skip = 9,
  col_names = TRUE
)

names(seedling_census_12_17)

# Check unique OG plots and subset to all OG plots
unique(seedling_census_12_17$Plot)

OG_plots <- c(
  "OG1_711",
  "OG1_712",
  "OG1_713",
  "OG1_714",
  "OG1_715",
  "OG1_716",
  "OG1_717",
  "OG1_718",
  "OG1_719",
  "OG2_720",
  "OG2_721",
  "OG2_722",
  "OG2_723",
  "OG2_724",
  "OG2_725",
  "OG2_726",
  "OG2_727",
  "OG2_728"
)

seedling_census_12_17 <-
  seedling_census_12_17[seedling_census_12_17$Plot %in% OG_plots, ]

# type" should always be "t" (tree) - there are several vines so exclude these
unique(seedling_census_12_17$type)
sum(seedling_census_12_17$type == "v")
seedling_census_12_17 <-
  seedling_census_12_17[seedling_census_12_17$type == "t", ]

# Note that census 1 and 2 focus on the same trees, so because we don't want to
# count these double we will exclude census 2
# We could take the mean across both but they contain the same number, so it
# wouldn't make a difference in this case, hence just exclude.
seedling_census_12_17 <-
  seedling_census_12_17[seedling_census_12_17$census %in% c(1, 3, 4), ]


# Add a year to the census number, 1 and 2 = 2012, 3 = 2015, 4 = 2017
seedling_census_12_17$census_year <- NA
seedling_census_12_17$census_year[seedling_census_12_17$census %in% c(1)] <-
  2012
seedling_census_12_17$census_year[seedling_census_12_17$census %in% c(3)] <-
  2015
seedling_census_12_17$census_year[seedling_census_12_17$census %in% c(4)] <-
  2017

# Clean up unused columns
names(seedling_census_12_17)
seedling_census_12_17 <-
  seedling_census_12_17[, c("Plot", "census_year", "tag", "Da", "Db")]

seedling_census_12_17$census_year <- as.numeric(
  seedling_census_12_17$census_year
)
seedling_census_12_17$Da <- as.numeric(seedling_census_12_17$Da)
seedling_census_12_17$Db <- as.numeric(seedling_census_12_17$Db)

# Calculate the mean between Da and Db and use this to filter above/below 1 cm.
# Exclude rows with NA for mean_dbh
seedling_census_12_17$mean_dbh_mm <-
  (seedling_census_12_17$Da + seedling_census_12_17$Db) / 2

seedling_census_12_17 <-
  seedling_census_12_17[!is.na(seedling_census_12_17$mean_dbh_mm), ]

# Because the census data focuses on seedlings <= 1cm dbh we will exclude any
# sporadic measurements with dbh above this threshold. In the comparison with
# predicted VE outputs we will then also subset to trees below this threshold.
# Note that dbh is shown in mm - hence exclude mean_dbh_mm greater than 10 mm.

# Note that this did exclude 503 / 1168 seedlings, which is a lot.

seedling_census_12_17 <-
  seedling_census_12_17[seedling_census_12_17$mean_dbh_mm <= 10, ]

#####

# - load maliau_2 grid definition and SAFE gazetteer, then define which OG plots
# are located within the maliau_2 grid (if none fit then use average across all OG plots)
# - based on the above, subset census to relevant OG plots only

grid_definition <-
  read_toml(
    "../../../../../data/derived/site/maliau/maliau_grid_definition.toml"
  )

safe_gazetteer <-
  st_read("../../../../../data/primary/site/gazetteer.geojson", quiet = TRUE)

# Unique PlotID
OG_PlotID <- unique(seedling_census_12_17$Plot)

# Copy x and y from gazetteer to census data
seedling_census_12_17$centroid_x <- NA
seedling_census_12_17$centroid_y <- NA

for (i in unique(OG_PlotID)) {
  seedling_census_12_17$centroid_x[seedling_census_12_17$Plot == i] <-
    safe_gazetteer$centroid_x[safe_gazetteer$location == i]
  seedling_census_12_17$centroid_y[seedling_census_12_17$Plot == i] <-
    safe_gazetteer$centroid_y[safe_gazetteer$location == i]
}

# Define which OG_PlotID falls within maliau_2 grid
# Bounds are ordered as minimum longitude, minimum latitude, maximum longitude,
# and maximum latitude.
maliau_2_bounds <- unlist(grid_definition$Scenario$maliau_2$wgs84_bounds)

in_simulation_grid <- with(
  seedling_census_12_17,
  centroid_x >= maliau_2_bounds[1] &
    centroid_y >= maliau_2_bounds[2] &
    centroid_x <= maliau_2_bounds[3] &
    centroid_y <= maliau_2_bounds[4]
)

simulation_plot_ids <- unique(seedling_census_12_17$Plot[which(
  in_simulation_grid
)])
# Keep all OG plots when the gazetteer has no plot inside the grid.
if (length(simulation_plot_ids) == 0) {
  simulation_plot_ids <- OG_PlotID
}

print(simulation_plot_ids)

# We can see that 9 OG2 plots are included in the maliau_2 scenario
# Below we subset the tree census to focus on these 9 plots
seedling_census_12_17 <-
  seedling_census_12_17[seedling_census_12_17$Plot %in% simulation_plot_ids, ]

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

#####

# Now count the recruits for each census_year, and standardise this count to
# a value per hectare. Each plot is 5m x 5m. This standardised count of recruits
# will represent the overall count of seedlings <= 1cm dbh "at any point in time"
# during the respective year - and will be compared with the mean VE outputs for
# the timesteps within the respective year.

# Each plot is 5 m by 5 m. Scale its 25 m2 total by 10000 / 25 = 400.
plot_area_m2 <- 5 * 5
plot_to_hectare <- 10000 / plot_area_m2

seedling_census_12_17$plot_area_m2 <- plot_area_m2
seedling_census_12_17$plot_area_ha <- plot_area_m2 / 10000

seedling_census_12_17$recruitment_count_12 <- NA
seedling_census_12_17$recruitment_count_15 <- NA
seedling_census_12_17$recruitment_count_17 <- NA

for (i in unique(seedling_census_12_17$Plot)) {
  recruitment_count_data <-
    seedling_census_12_17[seedling_census_12_17$Plot == i, ]

  # First calculate the raw count
  seedling_census_12_17$recruitment_count_12[seedling_census_12_17$Plot == i] <-
    nrow(recruitment_count_data[recruitment_count_data$census_year == 2012, ])
  seedling_census_12_17$recruitment_count_15[seedling_census_12_17$Plot == i] <-
    nrow(recruitment_count_data[recruitment_count_data$census_year == 2015, ])
  seedling_census_12_17$recruitment_count_17[seedling_census_12_17$Plot == i] <-
    nrow(recruitment_count_data[recruitment_count_data$census_year == 2017, ])
}

# Then standardise the count to per hectare
seedling_census_12_17$recruitment_count_12_ha <-
  seedling_census_12_17$recruitment_count_12 * plot_to_hectare
seedling_census_12_17$recruitment_count_15_ha <-
  seedling_census_12_17$recruitment_count_15 * plot_to_hectare
seedling_census_12_17$recruitment_count_17_ha <-
  seedling_census_12_17$recruitment_count_17 * plot_to_hectare

#####

# Final clean up, variable selection and write file
names(seedling_census_12_17)

# Rename "Plot" to "PlotID" to match other scripts
names(seedling_census_12_17)[names(seedling_census_12_17) == "Plot"] <- "PlotID"

# Add 1cm dbh to names for clarity
names(seedling_census_12_17)[
  names(seedling_census_12_17) == "recruitment_count_12_ha"
] <- "recruitment_count_1cm_12_ha"
names(seedling_census_12_17)[
  names(seedling_census_12_17) == "recruitment_count_15_ha"
] <- "recruitment_count_1cm_15_ha"
names(seedling_census_12_17)[
  names(seedling_census_12_17) == "recruitment_count_17_ha"
] <- "recruitment_count_1cm_17_ha"

# Keep relevant only for now until we know which ones are not needed for validation
variables <- c(
  "PlotID",
  "centroid_x",
  "centroid_y",
  "plot_area_m2",
  "plot_area_ha",
  "recruitment_count_1cm_12_ha",
  "recruitment_count_1cm_15_ha",
  "recruitment_count_1cm_17_ha"
)

recruitment_summary <- seedling_census_12_17[, variables]
recruitment_summary <- unique(recruitment_summary)

# Output directory and file path
output_dir <- "../../../../../data/derived/plant/output_data/validation/observed_data_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_file <- file.path(output_dir, "recruitment_maliau.csv")

# Write cleaned CSV file
write.csv(recruitment_summary, output_file, row.names = FALSE)
