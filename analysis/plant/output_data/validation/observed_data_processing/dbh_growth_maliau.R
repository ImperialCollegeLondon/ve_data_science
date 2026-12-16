#| ---
#| title: dbh_growth_maliau
#|
#| description: |
#|   Prepares observed plot-level DBH growth and basal area for SAFE Project
#|   old-growth plots selected against the Maliau 2 grid. It follows trees first
#|   recorded in 2011 across the 2011, 2014, 2015, 2017 and 2019 censuses,
#|   annualises DBH growth using plot-specific census dates, and calculates
#|   basal area per hectare for each census year.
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
#|       SAFE Project tree census for 2011-2020. This script uses the DBH
#|       measurements and first-recorded year for old-growth trees across the
#|       2011, 2014, 2015, 2017 and 2019 censuses. Source:
#|       https://doi.org/10.5281/zenodo.14882506
#|   - name: pfts_maximum_height_maliau.csv
#|     path: data/derived/plant/input_data/data_library
#|     description: |
#|       Taxon-PFT lookup, including maximum-height assignments. Used to attach
#|       PFTs for intermediate summaries; PFT-specific summaries are not written
#|       to the output CSV.
#|   - name: maliau_grid_definition.toml
#|     path: data/derived/site/maliau
#|     description: Maliau 2 grid bounds used to select intersecting OG plots.
#|   - name: gazetteer.geojson
#|     path: data/primary/site
#|     description: SAFE plot centroid coordinates used for the grid-intersection filter.
#|
#| output_files:
#|   - name: dbh_growth_maliau.csv
#|     path: data/derived/plant/output_data/validation/observed_data_processing
#|     description: |
#|       One row per selected OG plot. Contains mean and standard deviation of
#|       annualised DBH growth for each census interval and total basal area per
#|       hectare for each census year, for trees first recorded in 2011.
#|     variables:
#|       - name: PlotID
#|         type: character
#|         units: dimensionless
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: null
#|         description: SAFE identifier for each observed census plot.
#|       - name: centroid_x
#|         type: numeric
#|         units: degrees longitude
#|         spatial_extent: One centroid for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: null
#|         description: Plot centroid longitude in WGS84.
#|       - name: centroid_y
#|         type: numeric
#|         units: degrees latitude
#|         spatial_extent: One centroid for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: null
#|         description: Plot centroid latitude in WGS84.
#|       - name: plot_area_m2
#|         type: numeric
#|         units: m2
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: null
#|         description: Area of each OG census plot.
#|       - name: plot_area_ha
#|         type: numeric
#|         units: ha
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: null
#|         description: Area of each OG census plot in hectares.
#|       - name: Date_2011
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Date of the 2011 census.
#|         description: Plot-specific date of the 2011 census.
#|       - name: Date_2014
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Date of the 2014 census.
#|         description: Plot-specific date of the 2014 census.
#|       - name: Date_2015
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Date of the 2015 census.
#|         description: Plot-specific date of the 2015 census.
#|       - name: Date_2017
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Date of the 2017 census.
#|         description: Plot-specific date of the 2017 census.
#|       - name: Date_2019
#|         type: date
#|         units: ISO 8601 date
#|         spatial_extent: One value per selected OG plot.
#|         temporal_extent: Date of the 2019 census.
#|         description: Plot-specific date of the 2019 census.
#|       - name: interval_11_14_yr
#|         type: numeric
#|         units: year
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Per-plot interval between Date_2011 and Date_2014.
#|         description: Elapsed duration between the plot's census dates in years.
#|       - name: interval_14_15_yr
#|         type: numeric
#|         units: year
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Per-plot interval between Date_2014 and Date_2015.
#|         description: Elapsed duration between the plot's census dates in years.
#|       - name: interval_15_17_yr
#|         type: numeric
#|         units: year
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Per-plot interval between Date_2015 and Date_2017.
#|         description: Elapsed duration between the plot's census dates in years.
#|       - name: interval_17_19_yr
#|         type: numeric
#|         units: year
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: Per-plot interval between Date_2017 and Date_2019.
#|         description: Elapsed duration between the plot's census dates in years.
#|       - name: dbh_growth_11_14_mm_yr_mean
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2011 to 2014.
#|         description: Mean annualised DBH growth among measured trees.
#|       - name: dbh_growth_11_14_mm_yr_sd
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2011 to 2014.
#|         description: Standard deviation of annualised DBH growth among measured trees.
#|       - name: dbh_growth_14_15_mm_yr_mean
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2014 to 2015.
#|         description: Mean annualised DBH growth among measured trees.
#|       - name: dbh_growth_14_15_mm_yr_sd
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2014 to 2015.
#|         description: Standard deviation of annualised DBH growth among measured trees.
#|       - name: dbh_growth_15_17_mm_yr_mean
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2015 to 2017.
#|         description: Mean annualised DBH growth among measured trees.
#|       - name: dbh_growth_15_17_mm_yr_sd
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2015 to 2017.
#|         description: Standard deviation of annualised DBH growth among measured trees.
#|       - name: dbh_growth_17_19_mm_yr_mean
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2017 to 2019.
#|         description: Mean annualised DBH growth among measured trees.
#|       - name: dbh_growth_17_19_mm_yr_sd
#|         type: numeric
#|         units: mm year-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728.
#|         temporal_extent: 2017 to 2019.
#|         description: Standard deviation of annualised DBH growth among measured trees.
#|       - name: total_basal_area_11_plot_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728, scaled to one hectare.
#|         temporal_extent: 2011 census.
#|         description: Total basal area of measured trees in the 2011 cohort.
#|       - name: total_basal_area_14_plot_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728, scaled to one hectare.
#|         temporal_extent: 2014 census.
#|         description: Total basal area of measured trees in the 2011 cohort.
#|       - name: total_basal_area_15_plot_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728, scaled to one hectare.
#|         temporal_extent: 2015 census.
#|         description: Total basal area of measured trees in the 2011 cohort.
#|       - name: total_basal_area_17_plot_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728, scaled to one hectare.
#|         temporal_extent: 2017 census.
#|         description: Total basal area of measured trees in the 2011 cohort.
#|       - name: total_basal_area_19_plot_m2_ha
#|         type: numeric
#|         units: m2 ha-1
#|         spatial_extent: One value for each selected plot OG2_720 to OG2_728, scaled to one hectare.
#|         temporal_extent: 2019 census.
#|         description: Total basal area of measured trees in the 2011 cohort.
#|
#| package_dependencies:
#|   - readxl
#|   - sf
#|   - toml
#|   - dplyr
#|
#| usage_notes: |
#|   Run this script directly or through master_observed_data_processing.R;
#|   input and output paths are relative to this script's directory. Plots are
#|   selected by whether their gazetteer centroids fall within the Maliau 2
#|   bounds; if none fall inside, all OG plots are retained. Growth is
#|   annualised using plot-specific census dates, and missing measurements are
#|   excluded. Basal area is scaled from each 25 m by 25 m plot to one hectare.
#|   PFT-specific summaries and basal-area fractions are calculated but not
#|   exported.
#| ---

# Load required packages
library(readxl)
library(sf)
library(toml)
library(dplyr)

# Steps:

# - load census data and clean up

date_columns <- c(64:75)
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

pfts_maximum_height_maliau <- read.csv(
  "../../../../../data/derived/plant/input_data/data_library/pfts_maximum_height_maliau.csv"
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

# As seen below, only 2014 has (new) recruits measured. This means that all the
# other years do not truly capture the TOTAL amount of trees. Therefore, for the
# basal area fraction, we will subset to 2011 trees only and track their basal
# area growth across 2011-2014-2015-2017-2019.

# Check census years to check
names(tree_census_11_20)

# For each plot, we should check which census years have complete data
# In terms of date, some variation is fine, as long as it fits within the same month

simulation_plot_ids
selected_columns <- c(4:6, 12:15, 17:21, 40:51, 64:75, 88)

OG2_720 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_720",
  c(selected_columns)
]

# New notes:
# The trees initially measured in 2011 were remeasured in 2014, 2015, 2017 and 2019.
# The new recruits in 2014 were never remeasured afterwards.
# Some other trees (not part of the above) were only measured in 2019,
# but their dbh is too large for them to be new recruits. Some of these are part
# of the pre 2019 trees because their tag got lost, but it's not possible to
# link these to their original tag. Hence, these are excluded, since we cannot
# link to the correct census period, and cannot calculate dbh growth for these
# trees post 2019 either.
# Some trees have data starting in 2014 but are not marked as new 2014 recruits.

# Order based on Dead_year_IND
# 2707-1 dead in 2014
# 2715-1 dead in 2017
# 2716-1 dead in 2017
# 2717-1 dead in 2017
# Checked and ok, no unexpected dbh values (i.e., post period reported as dead)
# Then order based on first record year to check if trees not reported as dead
# still have dbh values in 2019.

OG2_721 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_721",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_722 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_722",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_723 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_723",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_724 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_724",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_725 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_725",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_726 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_726",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_727 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_727",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

OG2_728 <- tree_census_11_20[
  tree_census_11_20$PlotID == "OG2_728",
  c(selected_columns)
]
# Periods to use: 2011, 2014, 2015, 2017, 2019
# Only keep the trees with first record year being 2011

# Trees measured in 2011 were remeasured in 2014, 2015, 2017 and 2019
# 2014 trees contain 2011 trees with new recruits, however, these 2014 recruits
# were not remeasured, so we cannot obtain mortality from them
# Hence, we can really only focus on the 2011 trees, and track the mortality for
# these initial trees

# So, we can subset to trees measured in 2011 only
names(tree_census_11_20)
tree_census_11_20 <- tree_census_11_20[
  tree_census_11_20$PlotID %in% simulation_plot_ids,
  c(4:6, 12:15, 17:21, 40:51, 64:75, 90, 91)
]

str(tree_census_11_20)

tree_census_11_20$Dead_year_IND <- as.numeric(
  tree_census_11_20$Dead_year_IND
)
tree_census_11_20$Dead_period_IND <- as.numeric(
  tree_census_11_20$Dead_period_IND
)
tree_census_11_20$FirstRecord_year_IND <- as.numeric(
  tree_census_11_20$FirstRecord_year_IND
)
tree_census_11_20$NewRecruit_year_IND <- as.numeric(
  tree_census_11_20$NewRecruit_year_IND
)

tree_census_11_20$DBH2011_mm_clean <- as.numeric(
  tree_census_11_20$DBH2011_mm_clean
)
tree_census_11_20$DBH2014_mm_clean <- as.numeric(
  tree_census_11_20$DBH2014_mm_clean
)
tree_census_11_20$DBH2015_mm_clean <- as.numeric(
  tree_census_11_20$DBH2015_mm_clean
)
tree_census_11_20$DBH2017_mm_clean <- as.numeric(
  tree_census_11_20$DBH2017_mm_clean
)
tree_census_11_20$DBH2019_mm_clean <- as.numeric(
  tree_census_11_20$DBH2019_mm_clean
)

# Note that we need to exclude the NA's specifically, otherwise these get added
# as empty (NA) rows.
tree_census_11_20 <- tree_census_11_20[
  !is.na(tree_census_11_20$FirstRecord_year_IND) &
    tree_census_11_20$FirstRecord_year_IND == 2011,
]

# Note that different plots have different dates for their census
# This matters when calculating the dbh growth per unit time
# So, for each of these periods: "2011_2014","2014_2015","2015_2017","2017_2019"
# we need to calculate the respective time between the censuses and use this
# to express annualised radial growth for each tree

# Calculate interval length between consecutive censuses and convert to years
tree_census_11_20$interval_11_14_yr <-
  as.numeric(
    (tree_census_11_20$Date_2014 - tree_census_11_20$Date_2011) / 365.25
  )
tree_census_11_20$interval_14_15_yr <-
  as.numeric(
    (tree_census_11_20$Date_2015 - tree_census_11_20$Date_2014) / 365.25
  )
tree_census_11_20$interval_15_17_yr <-
  as.numeric(
    (tree_census_11_20$Date_2017 - tree_census_11_20$Date_2015) / 365.25
  )
tree_census_11_20$interval_17_19_yr <-
  as.numeric(
    (tree_census_11_20$Date_2019 - tree_census_11_20$Date_2017) / 365.25
  )

# Now calculate the dbh growth per census interval, then standardize the growth
# per interval to a value per year by accounting for the interval duration.
# Note that any remaining NA's here are because the tree died in that respective
# census period.

tree_census_11_20$dbh_growth_11_14 <-
  tree_census_11_20$DBH2014_mm_clean - tree_census_11_20$DBH2011_mm_clean
tree_census_11_20$dbh_growth_14_15 <-
  tree_census_11_20$DBH2015_mm_clean - tree_census_11_20$DBH2014_mm_clean
tree_census_11_20$dbh_growth_15_17 <-
  tree_census_11_20$DBH2017_mm_clean - tree_census_11_20$DBH2015_mm_clean
tree_census_11_20$dbh_growth_17_19 <-
  tree_census_11_20$DBH2019_mm_clean - tree_census_11_20$DBH2017_mm_clean

tree_census_11_20$dbh_growth_11_14_mm_yr <-
  tree_census_11_20$dbh_growth_11_14 / tree_census_11_20$interval_11_14_yr
tree_census_11_20$dbh_growth_14_15_mm_yr <-
  tree_census_11_20$dbh_growth_14_15 / tree_census_11_20$interval_14_15_yr
tree_census_11_20$dbh_growth_15_17_mm_yr <-
  tree_census_11_20$dbh_growth_15_17 / tree_census_11_20$interval_15_17_yr
tree_census_11_20$dbh_growth_17_19_mm_yr <-
  tree_census_11_20$dbh_growth_17_19 / tree_census_11_20$interval_17_19_yr

# Now calculate mean plot level interval dbh growth (so one value per plot
# representing the mean annualised dbh growth in mm per year)

tree_census_11_20 <- tree_census_11_20 %>%
  group_by(PlotID) %>%
  mutate(
    across(
      c(
        dbh_growth_11_14_mm_yr,
        dbh_growth_14_15_mm_yr,
        dbh_growth_15_17_mm_yr,
        dbh_growth_17_19_mm_yr
      ),
      list(
        mean = ~ if (all(is.na(.x))) NA_real_ else mean(.x, na.rm = TRUE),
        sd = ~ if (sum(!is.na(.x)) < 2) NA_real_ else sd(.x, na.rm = TRUE)
      ),
      .names = "{.col}_{.fn}"
    )
  ) %>%
  ungroup()

# Then also calculate the same value but split per PFT (so one value per PFT,
# per plot representing the mean annualised PFT dbh growth in mm per year)

# Note that in order to do this we must apply the PFT species classification to
# the census data. Once loaded, assign a PFT to tree_census _11_20 trees based
# on our classification found in pfts_maximum_height_maliau.
tree_census_11_20$pft_name <- pfts_maximum_height_maliau$pft_name_h_max_taxa[
  match(tree_census_11_20$TaxaName, pfts_maximum_height_maliau$taxa_name)
]

# Note that trees with pft_name = NA means that their taxa name doesn't match
# the pft species classification. Hence, since in this case it's not possible
# to assign a PFT, we exclude these from PFT mean values.
# This is not ideal, but it's still meaningful to compare these PFT mean values
# with those in the VE outputs to get an idea of PFT differences in dbh growth.

tree_census_11_20 <- tree_census_11_20 %>%
  group_by(PlotID, pft_name) %>%
  mutate(
    across(
      c(
        dbh_growth_11_14_mm_yr,
        dbh_growth_14_15_mm_yr,
        dbh_growth_15_17_mm_yr,
        dbh_growth_17_19_mm_yr
      ),
      list(
        mean = ~ if (is.na(first(pft_name)) || all(is.na(.x))) {
          NA_real_
        } else {
          mean(.x, na.rm = TRUE)
        },
        sd = ~ if (is.na(first(pft_name)) || sum(!is.na(.x)) < 2) {
          NA_real_
        } else {
          sd(.x, na.rm = TRUE)
        }
      ),
      .names = "{.col}_pft_{.fn}"
    )
  ) %>%
  ungroup()

#####

# Next, calculate the basal area growth per tree, then standardize the basal area
# growth per interval to a value per year and per hectare by accounting for the
# interval duration as well as the cell area.

# Each OG plot is 25 m by 25 m. Scale its 625 m2 total by 10000 / 625 = 16.
plot_area_m2 <- 25 * 25
plot_to_hectare <- 10000 / plot_area_m2

tree_census_11_20$plot_area_m2 <- plot_area_m2
tree_census_11_20$plot_area_ha <- plot_area_m2 / 10000

# Start by calculating the reference 2011 total plot basal area
tree_census_11_20$basal_area_11_mm2 <-
  pi * (tree_census_11_20$DBH2011_mm_clean / 2)^2

tree_census_11_20$basal_area_11_mm2_ha <-
  tree_census_11_20$basal_area_11_mm2 * plot_to_hectare

tree_census_11_20 <- tree_census_11_20 %>%
  group_by(PlotID) %>%
  mutate(
    total_basal_area_11_plot_mm2_ha = sum(basal_area_11_mm2_ha, na.rm = TRUE)
  ) %>%
  ungroup()

# Next, calculate the basal area for the other periods, then standardise per
# hectare
tree_census_11_20$basal_area_14_mm2 <-
  pi * (tree_census_11_20$DBH2014_mm_clean / 2)^2
tree_census_11_20$basal_area_15_mm2 <-
  pi * (tree_census_11_20$DBH2015_mm_clean / 2)^2
tree_census_11_20$basal_area_17_mm2 <-
  pi * (tree_census_11_20$DBH2017_mm_clean / 2)^2
tree_census_11_20$basal_area_19_mm2 <-
  pi * (tree_census_11_20$DBH2019_mm_clean / 2)^2

tree_census_11_20$basal_area_14_mm2_ha <-
  tree_census_11_20$basal_area_14_mm2 * plot_to_hectare
tree_census_11_20$basal_area_15_mm2_ha <-
  tree_census_11_20$basal_area_15_mm2 * plot_to_hectare
tree_census_11_20$basal_area_17_mm2_ha <-
  tree_census_11_20$basal_area_17_mm2 * plot_to_hectare
tree_census_11_20$basal_area_19_mm2_ha <-
  tree_census_11_20$basal_area_19_mm2 * plot_to_hectare

# Then calculate the total plot basal area
tree_census_11_20 <- tree_census_11_20 %>%
  group_by(PlotID) %>%
  mutate(
    total_basal_area_14_plot_mm2_ha = sum(basal_area_14_mm2_ha, na.rm = TRUE),
    total_basal_area_15_plot_mm2_ha = sum(basal_area_15_mm2_ha, na.rm = TRUE),
    total_basal_area_17_plot_mm2_ha = sum(basal_area_17_mm2_ha, na.rm = TRUE),
    total_basal_area_19_plot_mm2_ha = sum(basal_area_19_mm2_ha, na.rm = TRUE)
  ) %>%
  ungroup()

# Then calculate the growth in total plot basal area
tree_census_11_20$total_ba_growth_11_14_mm2_ha_yr <-
  (tree_census_11_20$total_basal_area_14_plot_mm2_ha -
    tree_census_11_20$total_basal_area_11_plot_mm2_ha) /
  tree_census_11_20$interval_11_14_yr
tree_census_11_20$total_ba_growth_14_15_mm2_ha_yr <-
  (tree_census_11_20$total_basal_area_15_plot_mm2_ha -
    tree_census_11_20$total_basal_area_14_plot_mm2_ha) /
  tree_census_11_20$interval_14_15_yr
tree_census_11_20$total_ba_growth_15_17_mm2_ha_yr <-
  (tree_census_11_20$total_basal_area_17_plot_mm2_ha -
    tree_census_11_20$total_basal_area_15_plot_mm2_ha) /
  tree_census_11_20$interval_15_17_yr
tree_census_11_20$total_ba_growth_17_19_mm2_ha_yr <-
  (tree_census_11_20$total_basal_area_19_plot_mm2_ha -
    tree_census_11_20$total_basal_area_17_plot_mm2_ha) /
  tree_census_11_20$interval_17_19_yr

# To get the change in total plot basal area, take the specific year
# total plot basal area, then subtract the initial total plot basal area and then
# divide this by the initial total plot basal area to get the fractional in- or
# decrease in total plot basal area relative to the initial 2011 total plot basal
# area.
tree_census_11_20$total_ba_fraction_11_14 <-
  (tree_census_11_20$total_basal_area_14_plot_mm2_ha -
    tree_census_11_20$total_basal_area_11_plot_mm2_ha) /
  tree_census_11_20$total_basal_area_11_plot_mm2_ha

tree_census_11_20$total_ba_fraction_11_15 <-
  (tree_census_11_20$total_basal_area_15_plot_mm2_ha -
    tree_census_11_20$total_basal_area_11_plot_mm2_ha) /
  tree_census_11_20$total_basal_area_11_plot_mm2_ha

tree_census_11_20$total_ba_fraction_11_17 <-
  (tree_census_11_20$total_basal_area_17_plot_mm2_ha -
    tree_census_11_20$total_basal_area_11_plot_mm2_ha) /
  tree_census_11_20$total_basal_area_11_plot_mm2_ha

tree_census_11_20$total_ba_fraction_11_19 <-
  (tree_census_11_20$total_basal_area_19_plot_mm2_ha -
    tree_census_11_20$total_basal_area_11_plot_mm2_ha) /
  tree_census_11_20$total_basal_area_11_plot_mm2_ha

# Calculate the same fractional changes for each PFT within each plot.
tree_census_11_20 <- tree_census_11_20 %>%
  left_join(
    tree_census_11_20 %>%
      filter(!is.na(pft_name)) %>%
      group_by(PlotID, pft_name) %>%
      summarise(
        across(
          c(
            basal_area_11_mm2_ha,
            basal_area_14_mm2_ha,
            basal_area_15_mm2_ha,
            basal_area_17_mm2_ha,
            basal_area_19_mm2_ha
          ),
          ~ sum(.x, na.rm = TRUE),
          .names = "total_{.col}_pft"
        ),
        .groups = "drop"
      ) %>%
      mutate(
        total_ba_fraction_11_14_pft = (total_basal_area_14_mm2_ha_pft -
          total_basal_area_11_mm2_ha_pft) /
          total_basal_area_11_mm2_ha_pft,
        total_ba_fraction_11_15_pft = (total_basal_area_15_mm2_ha_pft -
          total_basal_area_11_mm2_ha_pft) /
          total_basal_area_11_mm2_ha_pft,
        total_ba_fraction_11_17_pft = (total_basal_area_17_mm2_ha_pft -
          total_basal_area_11_mm2_ha_pft) /
          total_basal_area_11_mm2_ha_pft,
        total_ba_fraction_11_19_pft = (total_basal_area_19_mm2_ha_pft -
          total_basal_area_11_mm2_ha_pft) /
          total_basal_area_11_mm2_ha_pft
      ),
    by = c("PlotID", "pft_name")
  )

#####

# Final clean up, variable selection and write file
names(tree_census_11_20)

# Keep relevant only for now until we know which ones are not needed for validation
variables <- c(
  "PlotID",
  #"TagStem_latest",
  #"Stem_suffix",
  #"Dead_year_IND",
  #"Dead_period_IND",
  #"FirstRecord_year_IND",
  #"NewRecruit_year_IND",
  #"Family",
  #"Genus",
  #"Species",
  #"TaxaName",
  #"TaxaLevel",
  #"DBH2011_mm_clean",
  #"DBH2012_mm_clean",
  #"DBH2012B_mm_clean",
  #"DBH2013_mm_clean",
  #"DBH2014_mm_clean",
  #"DBH2014B_mm_clean",
  #"DBH2015_mm_clean",
  #"DBH2016_mm_clean",
  #"DBH2017_mm_clean",
  #"DBH2018_mm_clean",
  #"DBH2019_mm_clean",
  #"DBH2020_mm_clean",
  "Date_2011",
  #"Date_2012",
  #"Date_2012B",
  #"Date_2013",
  "Date_2014",
  #"Date_2014B",
  "Date_2015",
  #"Date_2016",
  "Date_2017",
  #"Date_2018",
  "Date_2019",
  #"Date_2020",
  "centroid_x",
  "centroid_y",
  "interval_11_14_yr",
  "interval_14_15_yr",
  "interval_15_17_yr",
  "interval_17_19_yr",
  #"dbh_growth_11_14",
  #"dbh_growth_14_15",
  #"dbh_growth_15_17",
  #"dbh_growth_17_19",
  #"dbh_growth_11_14_mm_yr",
  #"dbh_growth_14_15_mm_yr",
  #"dbh_growth_15_17_mm_yr",
  #"dbh_growth_17_19_mm_yr",
  "dbh_growth_11_14_mm_yr_mean",
  "dbh_growth_11_14_mm_yr_sd",
  "dbh_growth_14_15_mm_yr_mean",
  "dbh_growth_14_15_mm_yr_sd",
  "dbh_growth_15_17_mm_yr_mean",
  "dbh_growth_15_17_mm_yr_sd",
  "dbh_growth_17_19_mm_yr_mean",
  "dbh_growth_17_19_mm_yr_sd",
  "pft_name",
  "dbh_growth_11_14_mm_yr_pft_mean",
  "dbh_growth_11_14_mm_yr_pft_sd",
  "dbh_growth_14_15_mm_yr_pft_mean",
  "dbh_growth_14_15_mm_yr_pft_sd",
  "dbh_growth_15_17_mm_yr_pft_mean",
  "dbh_growth_15_17_mm_yr_pft_sd",
  "dbh_growth_17_19_mm_yr_pft_mean",
  "dbh_growth_17_19_mm_yr_pft_sd",
  #"basal_area_11",
  #"basal_area_11_mm2",
  #"basal_area_14_mm2",
  #"basal_area_15_mm2",
  #"basal_area_17_mm2",
  #"basal_area_19_mm2",
  "plot_area_m2",
  "plot_area_ha",
  #"basal_area_11_mm2_ha",
  #"basal_area_14_mm2_ha",
  #"basal_area_15_mm2_ha",
  #"basal_area_17_mm2_ha",
  #"basal_area_19_mm2_ha",
  "total_basal_area_11_plot_mm2_ha",
  "total_basal_area_14_plot_mm2_ha",
  "total_basal_area_15_plot_mm2_ha",
  "total_basal_area_17_plot_mm2_ha",
  "total_basal_area_19_plot_mm2_ha",
  "total_ba_growth_11_14_mm2_ha_yr",
  "total_ba_growth_14_15_mm2_ha_yr",
  "total_ba_growth_15_17_mm2_ha_yr",
  "total_ba_growth_17_19_mm2_ha_yr",
  "total_ba_fraction_11_14",
  "total_ba_fraction_11_15",
  "total_ba_fraction_11_17",
  "total_ba_fraction_11_19",
  "total_basal_area_11_mm2_ha_pft",
  "total_basal_area_14_mm2_ha_pft",
  "total_basal_area_15_mm2_ha_pft",
  "total_basal_area_17_mm2_ha_pft",
  "total_basal_area_19_mm2_ha_pft",
  "total_ba_fraction_11_14_pft",
  "total_ba_fraction_11_15_pft",
  "total_ba_fraction_11_17_pft",
  "total_ba_fraction_11_19_pft"
)

dbh_growth_summary <- tree_census_11_20[, variables]

#####

# Add a few quick figures to explore the patterns across variables

names(dbh_growth_summary)

# Summary notes:
# - at first sight, basal area fraction doesn't look that insightful
# - no clear pattern across PFTs - seems quite random/noisy
# - the best validation targets seem to be the mean dbh growth (mm per year) and
# standardised plot basal area (mm2 per hectare)
# - these 2 targets are related but not entirely, the mean dbh growth can be the
# same but total plot basal area can be very different - so these 2 targets can
# and should be validated separately.

# The most useful one to look at is this one:

# Plot total basal area - col per plot

plot(
  dbh_growth_summary$total_basal_area_11_plot_mm2_ha ~ dbh_growth_summary$Date_2011,
  xlim = c(
    min(dbh_growth_summary$Date_2011),
    max(dbh_growth_summary$Date_2019)
  ),
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_14_plot_mm2_ha ~ dbh_growth_summary$Date_2014,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_15_plot_mm2_ha ~ dbh_growth_summary$Date_2015,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_17_plot_mm2_ha ~ dbh_growth_summary$Date_2017,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_19_plot_mm2_ha ~ dbh_growth_summary$Date_2019,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)

# See other figures below (less relevant)

#####

# Below are all plots

# Plot dbh growth - col per plot

plot(
  dbh_growth_summary$dbh_growth_11_14_mm_yr_mean ~ dbh_growth_summary$Date_2014,
  xlim = c(
    min(dbh_growth_summary$Date_2011),
    max(dbh_growth_summary$Date_2019)
  ),
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$dbh_growth_14_15_mm_yr_mean ~ dbh_growth_summary$Date_2015,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$dbh_growth_15_17_mm_yr_mean ~ dbh_growth_summary$Date_2017,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$dbh_growth_17_19_mm_yr_mean ~ dbh_growth_summary$Date_2019,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)

# Plot dbh growth - col per PFT

plot(
  dbh_growth_summary$dbh_growth_11_14_mm_yr_pft_mean ~ dbh_growth_summary$Date_2014,
  xlim = c(
    min(dbh_growth_summary$Date_2011),
    max(dbh_growth_summary$Date_2019)
  ),
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)
points(
  dbh_growth_summary$dbh_growth_14_15_mm_yr_pft_mean ~ dbh_growth_summary$Date_2015,
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)
points(
  dbh_growth_summary$dbh_growth_15_17_mm_yr_pft_mean ~ dbh_growth_summary$Date_2017,
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)
points(
  dbh_growth_summary$dbh_growth_17_19_mm_yr_pft_mean ~ dbh_growth_summary$Date_2019,
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)

# Plot total basal area - col per plot

plot(
  dbh_growth_summary$total_basal_area_11_plot_mm2_ha ~ dbh_growth_summary$Date_2011,
  xlim = c(
    min(dbh_growth_summary$Date_2011),
    max(dbh_growth_summary$Date_2019)
  ),
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_14_plot_mm2_ha ~ dbh_growth_summary$Date_2014,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_15_plot_mm2_ha ~ dbh_growth_summary$Date_2015,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_17_plot_mm2_ha ~ dbh_growth_summary$Date_2017,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_basal_area_19_plot_mm2_ha ~ dbh_growth_summary$Date_2019,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)

# Plot total ba fraction - col per plot

plot(
  dbh_growth_summary$total_ba_fraction_11_14 ~ dbh_growth_summary$Date_2014,
  xlim = c(
    min(dbh_growth_summary$Date_2011),
    max(dbh_growth_summary$Date_2019)
  ),
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_ba_fraction_11_15 ~ dbh_growth_summary$Date_2015,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_ba_fraction_11_17 ~ dbh_growth_summary$Date_2017,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)
points(
  dbh_growth_summary$total_ba_fraction_11_19 ~ dbh_growth_summary$Date_2019,
  col = as.factor(dbh_growth_summary$PlotID),
  pch = 16
)

# Plot total ba fraction - col per PFT

plot(
  dbh_growth_summary$total_ba_fraction_11_14_pft ~ dbh_growth_summary$Date_2014,
  xlim = c(
    min(dbh_growth_summary$Date_2011),
    max(dbh_growth_summary$Date_2019)
  ),
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)
points(
  dbh_growth_summary$total_ba_fraction_11_15_pft ~ dbh_growth_summary$Date_2015,
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)
points(
  dbh_growth_summary$total_ba_fraction_11_17_pft ~ dbh_growth_summary$Date_2017,
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)
points(
  dbh_growth_summary$total_ba_fraction_11_19_pft ~ dbh_growth_summary$Date_2019,
  col = as.factor(dbh_growth_summary$pft_name),
  pch = 16
)

#####

# Reduce variables even further to only keep plot level mean dbh growth (mm per
# year) and standardised plot basal area (mm2 per hectare)

variables <- c(
  "PlotID",
  #"TagStem_latest",
  #"Stem_suffix",
  #"Dead_year_IND",
  #"Dead_period_IND",
  #"FirstRecord_year_IND",
  #"NewRecruit_year_IND",
  #"Family",
  #"Genus",
  #"Species",
  #"TaxaName",
  #"TaxaLevel",
  #"DBH2011_mm_clean",
  #"DBH2012_mm_clean",
  #"DBH2012B_mm_clean",
  #"DBH2013_mm_clean",
  #"DBH2014_mm_clean",
  #"DBH2014B_mm_clean",
  #"DBH2015_mm_clean",
  #"DBH2016_mm_clean",
  #"DBH2017_mm_clean",
  #"DBH2018_mm_clean",
  #"DBH2019_mm_clean",
  #"DBH2020_mm_clean",
  "Date_2011",
  #"Date_2012",
  #"Date_2012B",
  #"Date_2013",
  "Date_2014",
  #"Date_2014B",
  "Date_2015",
  #"Date_2016",
  "Date_2017",
  #"Date_2018",
  "Date_2019",
  #"Date_2020",
  "centroid_x",
  "centroid_y",
  "interval_11_14_yr",
  "interval_14_15_yr",
  "interval_15_17_yr",
  "interval_17_19_yr",
  #"dbh_growth_11_14",
  #"dbh_growth_14_15",
  #"dbh_growth_15_17",
  #"dbh_growth_17_19",
  #"dbh_growth_11_14_mm_yr",
  #"dbh_growth_14_15_mm_yr",
  #"dbh_growth_15_17_mm_yr",
  #"dbh_growth_17_19_mm_yr",
  "dbh_growth_11_14_mm_yr_mean",
  "dbh_growth_11_14_mm_yr_sd",
  "dbh_growth_14_15_mm_yr_mean",
  "dbh_growth_14_15_mm_yr_sd",
  "dbh_growth_15_17_mm_yr_mean",
  "dbh_growth_15_17_mm_yr_sd",
  "dbh_growth_17_19_mm_yr_mean",
  "dbh_growth_17_19_mm_yr_sd",
  #"pft_name",
  ##"dbh_growth_11_14_mm_yr_pft_mean",
  ##"dbh_growth_11_14_mm_yr_pft_sd",
  ##"dbh_growth_14_15_mm_yr_pft_mean",
  ##"dbh_growth_14_15_mm_yr_pft_sd",
  ##"dbh_growth_15_17_mm_yr_pft_mean",
  ##"dbh_growth_15_17_mm_yr_pft_sd",
  ##"dbh_growth_17_19_mm_yr_pft_mean",
  ##"dbh_growth_17_19_mm_yr_pft_sd",
  #"basal_area_11",
  #"basal_area_11_mm2",
  #"basal_area_14_mm2",
  #"basal_area_15_mm2",
  #"basal_area_17_mm2",
  #"basal_area_19_mm2",
  "plot_area_m2",
  "plot_area_ha",
  #"basal_area_11_mm2_ha",
  #"basal_area_14_mm2_ha",
  #"basal_area_15_mm2_ha",
  #"basal_area_17_mm2_ha",
  #"basal_area_19_mm2_ha",
  "total_basal_area_11_plot_mm2_ha",
  "total_basal_area_14_plot_mm2_ha",
  "total_basal_area_15_plot_mm2_ha",
  "total_basal_area_17_plot_mm2_ha",
  "total_basal_area_19_plot_mm2_ha"
  ##"total_ba_growth_11_14_mm2_ha_yr",
  ##"total_ba_growth_14_15_mm2_ha_yr",
  ##"total_ba_growth_15_17_mm2_ha_yr",
  ##"total_ba_growth_17_19_mm2_ha_yr",
  ##"total_ba_fraction_11_14",
  ##"total_ba_fraction_11_15",
  ##"total_ba_fraction_11_17",
  ## "total_ba_fraction_11_19",
  ##"total_basal_area_11_mm2_ha_pft",
  ##"total_basal_area_14_mm2_ha_pft",
  ##"total_basal_area_15_mm2_ha_pft",
  ##"total_basal_area_17_mm2_ha_pft",
  ##"total_basal_area_19_mm2_ha_pft",
  ##"total_ba_fraction_11_14_pft",
  ##"total_ba_fraction_11_15_pft",
  ##"total_ba_fraction_11_17_pft",
  ##"total_ba_fraction_11_19_pft"
)

dbh_growth_summary <- dbh_growth_summary[, variables]

dbh_growth_summary <- unique(dbh_growth_summary)

# Convert and rename the total basal area from mm2 to m2
dbh_growth_summary$total_basal_area_11_plot_m2_ha <-
  dbh_growth_summary$total_basal_area_11_plot_mm2_ha / 1000000
dbh_growth_summary$total_basal_area_14_plot_m2_ha <-
  dbh_growth_summary$total_basal_area_14_plot_mm2_ha / 1000000
dbh_growth_summary$total_basal_area_15_plot_m2_ha <-
  dbh_growth_summary$total_basal_area_15_plot_mm2_ha / 1000000
dbh_growth_summary$total_basal_area_17_plot_m2_ha <-
  dbh_growth_summary$total_basal_area_17_plot_mm2_ha / 1000000
dbh_growth_summary$total_basal_area_19_plot_m2_ha <-
  dbh_growth_summary$total_basal_area_19_plot_mm2_ha / 1000000

# Exclude the mm2 columns from the summary
dbh_growth_summary <- dbh_growth_summary[,
  !names(dbh_growth_summary) %in%
    c(
      "total_basal_area_11_plot_mm2_ha",
      "total_basal_area_14_plot_mm2_ha",
      "total_basal_area_15_plot_mm2_ha",
      "total_basal_area_17_plot_mm2_ha",
      "total_basal_area_19_plot_mm2_ha"
    )
]

# Output directory and file path
output_dir <- "../../../../../data/derived/plant/output_data/validation/observed_data_processing"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_file <- file.path(output_dir, "dbh_growth_maliau.csv")

# Write cleaned CSV file
write.csv(dbh_growth_summary, output_file, row.names = FALSE)
