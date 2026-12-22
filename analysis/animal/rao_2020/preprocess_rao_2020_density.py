"""
---
title: Preprocess Rao 2020 soil-monolith earthworm density

description: |
  Preprocesses Rao (2020) SAFE earthworm data (Land use effect on earthworms,
  https://doi.org/10.5281/zenodo.1198564) into a valdb-ready density table for
  the animal module. Earthworms were collected from four soil monoliths per
  second-order point (three 50 x 50 cm and one 25 x 25 cm, all 30 cm deep;
  Ewers et al. 2015, https://doi.org/10.1038/ncomms7836).

  For each point, counts and wet weights are summed over the four monoliths
  and divided by the total area sampled (0.8125 m2), as for Luke (2018)
  termite density.

virtual_ecosystem_module: Animal

author:
  - Siti Nor Baizurah

status: final

input_files:
  - name: template_Rao.xlsx
    path: data/primary/animal/rao_2020/
    description: |
      Rao (2020) SAFE workbook. EnvironmentalData has one row per monolith
      (earthworm count, wet weight, biomass per m2); TaxaData has one row per
      earthworm (life stage, functional group). Both have nine metadata rows
      above the column names. Locations lists the sampling points.

output_files:
  - name: rao_2020_earthworm_density.csv
    path: data/derived/animal/rao_2020/
    description: |
      One row per second-order point: site, sampling date, abundance and wet
      weight summed over monoliths, number of monoliths, total area sampled,
      density (individuals per m2 and per ha) and wet biomass (g per m2).
  - name: locations.csv
    path: data/derived/animal/rao_2020/
    description: |
      Locations sheet with lowercase column names, matched to the density
      table by the validation builder.

package_dependencies:
  - pandas
  - openpyxl

usage_notes: |
  Run from the repository root:
  python analysis/animal/rao_2020/preprocess_rao_2020_density.py

  Phases:
    1. Configure paths and constants.
    2. Read the EnvironmentalData, TaxaData and Locations sheets.
    3. Label each point by site.
    4. Check the sampling design and data consistency.
    5. Calculate density and biomass per point.
    6. Export the density table and locations.

  Sites: all points are kept. OG2 = maliau (old-growth), B and F = safe
  (logged forest), OP2 and OP3 = oil_palm, as for Luke (2018). Only the
  maliau rows are used for validation (row_filter in the yaml).

  Monolith areas: the letter in the monolith ID identifies the pit
  (A = 0.0625 m2; B, C, D = 0.25 m2), confirmed by Weight / Biomass.per.m2.
  In blocks B and F the IDs end in an extra number (e.g. B1A10), which is
  ignored.

  Abundance includes adults and juveniles, as VE cohorts include juveniles.
  Empty monoliths are kept as zeros.

  Monoliths with 0 individuals but some wet weight (possibly fragments):
  OG35A, OP33D, OP45A, OP64B. Count kept as 0, weight kept for biomass.

  Biomass is wet mass. Coordinates are filled from the gazetteer by the
  validation builder. No min-max scaling is applied here. The script does
  not update validation schemas.
---
"""  # noqa: D205, D212, D400, D415

from pathlib import Path

import pandas as pd

# Phase 1: Configure paths and constants.
module_name = "animal"
repo_root = Path(__file__).resolve().parents[3]

input_file = (
    repo_root / "data" / "primary" / module_name / "rao_2020" / "template_Rao.xlsx"
)
output_dir = repo_root / "data" / "derived" / module_name / "rao_2020"
output_file = output_dir / "rao_2020_earthworm_density.csv"
locations_file = output_dir / "locations.csv"

# Column names are on row 9 of the SAFE data sheets.
SAFE_HEADER_ROW = 9

# Monolith areas in m2 (Ewers et al. 2015).
LARGE_MONOLITH_AREA_M2 = 0.50 * 0.50  # pits B, C, D
SMALL_MONOLITH_AREA_M2 = 0.25 * 0.25  # pit A
MONOLITH_AREA_BY_LETTER = {
    "A": SMALL_MONOLITH_AREA_M2,
    "B": LARGE_MONOLITH_AREA_M2,
    "C": LARGE_MONOLITH_AREA_M2,
    "D": LARGE_MONOLITH_AREA_M2,
}
M2_PER_HECTARE = 10_000

# Site label for each block (same labels as the Luke 2018 termite data).
SITE_BY_BLOCK = {
    "OG2": "maliau",
    "B": "safe",
    "F": "safe",
    "OP2": "oil_palm",
    "OP3": "oil_palm",
}

# Phase 2: Read the EnvironmentalData, TaxaData and Locations sheets.
monoliths = pd.read_excel(
    input_file, sheet_name="EnvironmentalData", header=SAFE_HEADER_ROW
)
earthworms = pd.read_excel(input_file, sheet_name="TaxaData", header=SAFE_HEADER_ROW)
locations = pd.read_excel(input_file, sheet_name="Locations")

# Drop the row counter column.
monoliths = monoliths.drop(columns=monoliths.columns[0])
earthworms = earthworms.drop(columns=earthworms.columns[0])

required = {"Date", "SFE.monolith.point", "Monolith", "No.of.individuals"}
required |= {"Weight", "Biomass.per.m2"}
if not required.issubset(monoliths.columns):
    raise ValueError(f"EnvironmentalData must contain columns: {sorted(required)}")

# Phase 3: Label each point by site.
monoliths["block"] = monoliths["SFE.monolith.point"].str.split("_").str[0]
monoliths["site"] = monoliths["block"].map(SITE_BY_BLOCK)
if monoliths["site"].isna().any():
    unknown = sorted(monoliths.loc[monoliths["site"].isna(), "block"].unique())
    raise ValueError(f"Blocks without a site label: {unknown}")

# Phase 4: Check the sampling design and data consistency.
# Each point should have monoliths A-D.
monoliths["pit_letter"] = monoliths["Monolith"].str.extract(r"([A-D])\d*$")[0]
pits_per_point = monoliths.groupby("SFE.monolith.point")["pit_letter"].apply(set)
for point, pits in pits_per_point.items():
    if pits != set(MONOLITH_AREA_BY_LETTER):
        raise ValueError(f"Point {point} does not have monoliths A-D: {pits}")

monoliths["area_m2"] = monoliths["pit_letter"].map(MONOLITH_AREA_BY_LETTER)

# Weight / Biomass.per.m2 should match the monolith area.
has_biomass = monoliths["Biomass.per.m2"] > 0
recovered_area = (
    monoliths.loc[has_biomass, "Weight"] / monoliths.loc[has_biomass, "Biomass.per.m2"]
)
if not (recovered_area.round(4) == monoliths.loc[has_biomass, "area_m2"]).all():
    raise ValueError("Recovered monolith areas do not match the published sizes.")

# Counts should match the number of rows in TaxaData.
taxa_counts = earthworms.groupby("Monolith").size()
taxa_counts = monoliths["Monolith"].map(taxa_counts).fillna(0)
if not (taxa_counts == monoliths["No.of.individuals"]).all():
    raise ValueError("Monolith counts differ between EnvironmentalData and TaxaData.")

# One sampling date per point.
dates_per_point = monoliths.groupby("SFE.monolith.point")["Date"].nunique()
if (dates_per_point > 1).any():
    raise ValueError("Some points were sampled on more than one date.")

# Phase 5: Calculate density and biomass per point.
# Sum over the four monoliths at each point, then divide by total area.
density = monoliths.groupby("SFE.monolith.point", as_index=False).agg(
    site=("site", "first"),
    date=("Date", "first"),
    earthworm_abundance=("No.of.individuals", "sum"),
    wet_weight_g=("Weight", "sum"),
    sum_monoliths=("Monolith", "count"),
    total_area_m2=("area_m2", "sum"),
)
density = density.rename(columns={"SFE.monolith.point": "location"})
density["date"] = pd.to_datetime(density["date"]).dt.strftime("%d/%m/%Y")

density["density_m2"] = density["earthworm_abundance"] / density["total_area_m2"]
density["density_ha"] = density["density_m2"] * M2_PER_HECTARE
density["biomass_g_m2"] = density["wet_weight_g"] / density["total_area_m2"]

# Phase 6: Export the density table and locations.
output_dir.mkdir(parents=True, exist_ok=True)
density.sort_values("location").to_csv(output_file, index=False)

expected_location_columns = ["Location name", "New", "Latitude", "Longitude", "Type"]
if list(locations.columns) != expected_location_columns:
    raise ValueError("Locations sheet does not have the expected columns.")
locations.columns = ["location", "new", "latitude", "longitude", "type"]
locations.to_csv(locations_file, index=False)

print(density.to_string(index=False))
print(f"\nWrote earthworm density by second-order point to {output_file}")
print(f"Wrote sampling locations to {locations_file}")
