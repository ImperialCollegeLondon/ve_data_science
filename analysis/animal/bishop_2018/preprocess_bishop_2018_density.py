"""
---
title: Preprocess Bishop 2018 soil-pit ant abundance

description: |
  Extract soil-pit ant observations, assign sites and export the sampling
  locations. Functional-group aggregation and density calculation will follow.

virtual_ecosystem_module: Animal
author: Copilot
status: wip

input_files:
  - name: template_Bishop.xlsx
    path: data/primary/animal/bishop_2018/
    description: |
      Bishop (2018) SAFE workbook containing RawAbundanceData and Locations.

output_files:
  - name: locations.csv
    path: data/derived/animal/bishop_2018/
    description: |
      Sampling locations with column names compatible with the validation schema.

package_dependencies:
  - openpyxl

usage_notes: |
  Run from the repository root:
  python3 analysis/animal/bishop_2018/preprocess_bishop_2018_density.py
  This first stage exports locations but does not yet calculate ant densities.
---
"""  # noqa: D205, D212, D400, D415

import csv
from collections import Counter
from pathlib import Path

import openpyxl

REPO_ROOT = Path(__file__).resolve().parents[3]
INPUT_FILE = REPO_ROOT / "data/primary/animal/bishop_2018/template_Bishop.xlsx"
OUTPUT_DIR = REPO_ROOT / "data/derived/animal/bishop_2018"
LOCATIONS_FILE = OUTPUT_DIR / "locations.csv"
SITE_BY_HABITAT = {"OG": "maliau", "SF": "safe", "OP": "oil_palm"}
LOCATION_HEADER = ("Location name", "New", "Latitude", "Longitude", "Type")
REQUIRED_FIELDS = {
    "Habitat.Type",
    "Location",
    "Second.Order",
    "Quadrat.Number",
    "Sample",
    "Date",
}


workbook = openpyxl.load_workbook(INPUT_FILE, read_only=True, data_only=True)
try:
    abundance_rows = list(workbook["RawAbundanceData"].iter_rows(values_only=True))
    location_rows = list(workbook["Locations"].iter_rows(values_only=True))
finally:
    workbook.close()

# check that the abundance_rows and location_rows have the expected structure
if len(abundance_rows) < 11:
    raise ValueError("RawAbundanceData is missing its header or observations.")
header = abundance_rows[9]
if (
    any(not isinstance(field, str) or not field for field in header)
    or len(set(header)) != len(header)
    or not REQUIRED_FIELDS.issubset(header)
):
    raise ValueError("RawAbundanceData has invalid or missing column names.")
if not location_rows or location_rows[0] != LOCATION_HEADER:
    raise ValueError("Locations sheet does not have the expected columns.")

locations = location_rows[1:]
location_names = [row[0] for row in locations]
if any(not isinstance(name, str) or not name.strip() for name in location_names) or len(
    set(location_names)
) != len(location_names):
    raise ValueError("Locations sheet has missing or duplicate location names.")

# process the abundance rows and map them to sites based on habitat type
records: list[dict[str, object]] = []
for row_number, values in enumerate(abundance_rows[10:], start=11):
    record = dict(zip(header, values, strict=True))
    habitat = record["Habitat.Type"]
    if not isinstance(habitat, str) or habitat not in SITE_BY_HABITAT:
        raise ValueError(f"Invalid habitat {habitat!r} at row {row_number}.")
    if record["Location"] not in location_names:
        raise ValueError(f"Unknown location at row {row_number}.")
    record["site"] = SITE_BY_HABITAT[habitat]
    records.append(record)

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
with LOCATIONS_FILE.open("w", newline="", encoding="utf-8") as destination:
    writer = csv.writer(destination)
    writer.writerow(["location", "new", "latitude", "longitude", "type"])
    writer.writerows(locations)

site_counts = Counter(record["site"] for record in records)
print(f"Read {len(records)} observations by site: {dict(site_counts)}")
print(f"Wrote sampling locations to {LOCATIONS_FILE}")
