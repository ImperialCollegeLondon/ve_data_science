"""
---
title: Preprocess Luke 2018 soil-pit termite density

description: |
  Sum adult termite abundance across soil pits at each second-order point,
  divide by sampled pit area to give density.

virtual_ecosystem_module: Animal
author: Nicholas Wei Cheng Tan
status: final

input_files:
  - name: template_Luke_Termites.xlsx
    path: data/primary/animal/luke_2018/
    description: |
      Luke (2018) SAFE workbook. The SoilPits sheet holds the soil-pit counts
      (nine metadata rows above the column names) and the Locations sheet holds
      the sampling locations.

output_files:
  - name: luke_2018_termite_density.csv
    path: data/derived/animal/luke_2018/
    description: |
      One row per second-order point, with site, sampling date, adult totals,
      sampling effort, and density per cm2 and per hectare.
  - name: locations.csv
    path: data/derived/animal/luke_2018/
    description: |
      The Locations sheet exported unchanged apart from lowercase column
      names. It is matched to the density table by the validation builder.

package_dependencies:
  - openpyxl

usage_notes: |
  Run from the repository root:
  python3 analysis/animal/luke_2018/preprocess_luke_2018_density.py
  Pit area = 3.14 * 6 * 6 = 113.04 cm2. Count only No..of.termites;
  juveniles are excluded and genus/Unknown counts must not be added again.
  Locations starting OG belong to maliau, OP to oil_palm, and the rest to safe.
  Each location must have one sampling date. The Locations sheet has no
  latitude or longitude values, so the validation builder fills coordinates
  from the gazetteer.
  The script does not update validation schemas.
---
"""  # noqa: D205, D212, D400, D415

import csv
from datetime import datetime
from pathlib import Path

import openpyxl

# calcualte circular pit area with radius 6 cm, round up to 2 decimal places
PIT_AREA_CM2 = round(3.14 * 6 * 6, 2)
CM2_PER_HECTARE = 100_000_000
REPO_ROOT = Path(__file__).resolve().parents[3]
INPUT_FILE = REPO_ROOT / "data/primary/animal/luke_2018/template_Luke_Termites.xlsx"
OUTPUT_DIR = REPO_ROOT / "data/derived/animal/luke_2018"
OUTPUT_FILE = OUTPUT_DIR / "luke_2018_termite_density.csv"
LOCATIONS_FILE = OUTPUT_DIR / "locations.csv"

# Split the workbook into the soil-pit counts and the sampling locations.
workbook = openpyxl.load_workbook(INPUT_FILE, read_only=True, data_only=True)
soil_pit_rows = list(workbook["SoilPits"].iter_rows(values_only=True))
location_rows = list(workbook["Locations"].iter_rows(values_only=True))
workbook.close()

# The SoilPits sheet has nine metadata rows above its column names.
if len(soil_pit_rows) < 10:
    raise ValueError("SoilPits sheet is missing metadata rows and column names.")
header = soil_pit_rows[9]
required = {"2nd.order.point", "Pit.number", "No..of.termites", "Date"}
if not required.issubset(header):
    raise ValueError(f"SoilPits sheet must contain columns: {sorted(required)}")

totals: dict[str, int] = {}
pit_counts: dict[str, int] = {}
sampling_dates: dict[str, str] = {}
seen_pits: set[tuple[str, int]] = set()
for row_number, values in enumerate(soil_pit_rows[10:], start=11):
    row = dict(zip(header, values))
    location = (row["2nd.order.point"] or "").strip()
    if not location or location == "NA":
        raise ValueError(f"Missing second-order point at record {row_number}.")
    try:
        adults = int(row["No..of.termites"])
        pit = int(row["Pit.number"])
    except (TypeError, ValueError) as error:
        raise ValueError(
            f"Invalid adult count or pit number at record {row_number}."
        ) from error
    if adults < 0 or pit < 1:
        raise ValueError(f"Negative adult count or invalid pit at record {row_number}.")
    if (location, pit) in seen_pits:
        raise ValueError(f"Duplicate pit {pit} at second-order point {location}.")
    date_value = row["Date"]
    if not isinstance(date_value, datetime):
        raise ValueError(f"Invalid sampling date at record {row_number}.")
    sampling_date = date_value.strftime("%d/%m/%Y")
    if location in sampling_dates and sampling_dates[location] != sampling_date:
        raise ValueError(f"Multiple sampling dates at location {location}.")
    sampling_dates[location] = sampling_date
    # Mark this pit as seen for the current location
    seen_pits.add((location, pit))
    # Calculate abundance- sum `No..of.termites` across pits at each location.
    totals[location] = totals.get(location, 0) + adults
    pit_counts[location] = pit_counts.get(location, 0) + 1
    # Exclude juveniles; do not add `Unknown` or genus counts, which overlap adults.

if not totals:
    raise ValueError("Input contains no pit observations.")
# calculate densities for each location
densities = {
    location: total / (pit_counts[location] * PIT_AREA_CM2)
    for location, total in totals.items()
}
sites: dict[str, str] = {}
for location in densities:
    if location.startswith("OG"):
        sites[location] = "maliau"
    elif location.startswith("OP"):
        sites[location] = "oil_palm"
    else:
        sites[location] = "safe"

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
with OUTPUT_FILE.open("w", newline="", encoding="utf-8") as destination:
    writer = csv.writer(destination)
    writer.writerow(
        [
            "location",
            "site",
            "date",
            "adult_termite_abundance",
            "sum_pits",
            "pit_area_cm2",
            "total_pit_area_cm2",
            "density_cm2",
            "density_ha",
        ]
    )
    for location in sorted(totals):
        density = densities[location]

        writer.writerow(
            [
                location,
                sites[location],
                sampling_dates[location],
                totals[location],
                pit_counts[location],
                PIT_AREA_CM2,
                # total pit area for the current location
                pit_counts[location] * PIT_AREA_CM2,
                # density = adult abundance / total pit area, in individuals/cm²
                density,
                density * CM2_PER_HECTARE,
            ]
        )

# Export the Locations sheet with lowercase column names, beside the density table.
if tuple(location_rows[0]) != ("Location name", "New", "Latitude", "Longitude", "Type"):
    raise ValueError("Locations sheet does not have the expected columns.")
with LOCATIONS_FILE.open("w", newline="", encoding="utf-8") as destination:
    writer = csv.writer(destination)
    writer.writerow(["location", "new", "latitude", "longitude", "type"])
    writer.writerows(location_rows[1:])

print(f"Pit area = 3.14 * 6 * 6 = {PIT_AREA_CM2:.2f} cm2")
print(f"Wrote termite density by second-order point to {OUTPUT_FILE}")
print(f"Wrote sampling locations to {LOCATIONS_FILE}")
