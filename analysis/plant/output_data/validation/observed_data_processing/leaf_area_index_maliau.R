#| ---
#| title: leaf_area_index_maliau
#|
#| description: |
#|   Creates observed LAI validation rows for SAFE old-growth plots selected
#|   within the Maliau 2 grid. It assigns the primary-forest mean and standard
#|   deviation reported by Pfeifer et al. (2016) to each selected plot and adds
#|   plot identifiers, centroids and plot area. It does not use plot-level LAI
#|   measurements.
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
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau 2 grid bounds used to select plots by centroid.
#|   - name: gazetteer.geojson
#|     path: data/primary/site
#|     description: SAFE plot centroid coordinates used for the grid-intersection filter.
#|
#| output_files:
#|   - name: leaf_area_index_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       One record per selected SAFE OG plot, containing its identifier,
#|       gazetteer centroid and area, plus the same primary-forest LAI mean and
#|       standard deviation from Pfeifer et al. (2016).
#|     variables:
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: One value for each selected OG plot.
#|         temporal_extent: null
#|         description: SAFE identifier for each observed plot.
#|       - name: centroid_x
#|         type: numeric
#|         units: degrees longitude
#|         spatial_extent: One centroid for each selected OG plot.
#|         temporal_extent: null
#|         description: Plot centroid longitude in WGS84.
#|       - name: centroid_y
#|         type: numeric
#|         units: degrees latitude
#|         spatial_extent: One centroid for each selected OG plot.
#|         temporal_extent: null
#|         description: Plot centroid latitude in WGS84.
#|       - name: plot_area_m2
#|         type: numeric
#|         units: m2
#|         spatial_extent: One value for each selected OG plot.
#|         temporal_extent: null
#|         description: Area of each OG plot, used to match plots to grid cells.
#|       - name: leaf_area_index_mean
#|         type: numeric
#|         units: m2 m-2
#|         spatial_extent: Primary-forest summary repeated for each selected OG plot.
#|         temporal_extent: null
#|         description: Mean leaf area index for primary forest from Pfeifer et al. (2016).
#|       - name: leaf_area_index_sd
#|         type: numeric
#|         units: m2 m-2
#|         spatial_extent: Primary-forest summary repeated for each selected OG plot.
#|         temporal_extent: null
#|         description: |
#|           Standard deviation of leaf area index for primary forest from
#|           Pfeifer et al. (2016).
#|
#| package_dependencies:
#|   - sf
#|   - toml
#|
#| usage_notes: |
#|   Run directly or through master_observed_data_processing.R from this
#|   script's directory because input and output paths are relative. The script
#|   begins with the defined OG1/OG2 plots and selects those whose gazetteer
#|   centroids fall within Maliau 2 bounds; if none fall inside, it retains all
#|   candidate plots. The literature LAI mean and SD are repeated across plots;
#|   rows are not independent observations and the SD is not plot-level
#|   uncertainty. The measurement period is not recorded. LAI is an area ratio
#|   (m2 leaf per m2 ground area) and is not standardised per hectare.
#| ---

# Load required packages
library(sf)
library(toml)

# Steps:

# There is no actual dataset because we take the data straight from the paper
# by Pfeifer et al. (2016):
# https://doi.org/10.1016/j.rse.2016.01.014

# However, we know that the paper focuses on OG1 and OG2 plots, so we'll list
# those here:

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

# The paper also provides the following data for leaf area index for primary forest:

leaf_area_index_mean <- 4.43 # Unit is m2/m2
leaf_area_index_median <- 4.46 # Unit is m2/m2
leaf_area_index_sd <- 0.5 # Unit is m2/m2

# Create a dataframe with vars PlotID, leaf_area_index_mean and leaf_area_index_sd
# Then assign the same value for each plot row.
leaf_area_index_data <- data.frame(
  PlotID = OG_plots,
  leaf_area_index_mean = leaf_area_index_mean,
  leaf_area_index_sd = leaf_area_index_sd
)

# Note that LAI doesn't need standardizing to per hectare because it's a ratio
# with units m2 leaf per m2 ground area.

# Each OG plot is 25 m by 25 m. The plot area is kept so that the plots can be
# matched to the grid cells they overlap.
leaf_area_index_data$plot_area_m2 <- 25 * 25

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
OG_PlotID <- unique(leaf_area_index_data$PlotID)

# Copy x and y from gazetteer to census data
leaf_area_index_data$centroid_x <- NA
leaf_area_index_data$centroid_y <- NA

for (i in unique(OG_PlotID)) {
  leaf_area_index_data$centroid_x[leaf_area_index_data$PlotID == i] <-
    safe_gazetteer$centroid_x[safe_gazetteer$location == i]
  leaf_area_index_data$centroid_y[leaf_area_index_data$PlotID == i] <-
    safe_gazetteer$centroid_y[safe_gazetteer$location == i]
}

# Define which OG_PlotID falls within maliau_2 grid
# Bounds are ordered as minimum longitude, minimum latitude, maximum longitude,
# and maximum latitude.
maliau_2_bounds <- unlist(grid_definition$Scenario$maliau_2$wgs84_bounds)

in_simulation_grid <- with(
  leaf_area_index_data,
  centroid_x >= maliau_2_bounds[1] &
    centroid_y >= maliau_2_bounds[2] &
    centroid_x <= maliau_2_bounds[3] &
    centroid_y <= maliau_2_bounds[4]
)

simulation_plot_ids <- unique(leaf_area_index_data$PlotID[which(
  in_simulation_grid
)])
# Keep all OG plots when the gazetteer has no plot inside the grid.
if (length(simulation_plot_ids) == 0) {
  simulation_plot_ids <- OG_PlotID
}

print(simulation_plot_ids)

# We can see that 9 OG2 plots are included in the maliau_2 scenario
# Below we subset the tree census to focus on these 9 plots
leaf_area_index_data <-
  leaf_area_index_data[leaf_area_index_data$PlotID %in% simulation_plot_ids, ]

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

# Final clean up, variable selection and write file
names(leaf_area_index_data)

# Keep relevant only for now until we know which ones are not needed for validation
variables <- c(
  "PlotID",
  "centroid_x",
  "centroid_y",
  "plot_area_m2",
  "leaf_area_index_mean",
  "leaf_area_index_sd"
)

leaf_area_index_summary <- leaf_area_index_data[, variables]
leaf_area_index_summary <- unique(leaf_area_index_summary)

# Output directory and file path
output_dir <- "../../../../../data/derived/plant/output_data/validation/observed_data_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_file <- file.path(output_dir, "leaf_area_index_maliau.csv")

# Write cleaned CSV file
write.csv(leaf_area_index_summary, output_file, row.names = FALSE)
