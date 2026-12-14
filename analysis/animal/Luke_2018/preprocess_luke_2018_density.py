"""
---
title: Preprocess Luke 2018 soil-pit termite density

description: |
  Sum adult termite abundance across soil pits at each second-order point,
  divide by sampled pit area, and min-max scale density within each site.

virtual_ecosystem_module: Animal
author: Nicholas Wei Cheng Tan
status: final

input_files:
  - name: Luke_Termites_SoilPits.csv
    path: data/primary/animal/Luke_2018/
    description: |
      Luke (2018) soil-pit counts with nine metadata records before the header.

output_files:
  - name: luke_2018_termite_density.csv
    path: data/derived/animal/Luke_2018/
    description: |
      One row per second-order point, with site, sampling date, adult totals,
      sampling effort, density per cm2 and per hectare, and site-scaled density.

package_dependencies: pathlib

usage_notes: |
  Run from the repository root:
  python3 analysis/animal/Luke_2018/preprocess_luke_2018_density.py
  Pit area = 3.14 * 6 * 6 = 113.04 cm2. Count only No..of.termites;
  juveniles are excluded and genus/Unknown counts must not be added again.
  Locations starting OG belong to maliau, OP to oil_palm, and the rest to safe.
  Scaling uses each site's own minimum and maximum. Constant density within
  a site raises an error. Each location must have one sampling date.
  The script does not update validation schemas.
---
"""  # noqa: D205, D212, D400, D415

import csv
from datetime import datetime
from pathlib import Path

# calcualte circular pit area with radius 6 cm, round up to 2 decimal places
PIT_AREA_CM2 = round(3.14 * 6 * 6, 2)
CM2_PER_HECTARE = 100_000_000
REPO_ROOT = Path(__file__).resolve().parents[3]
INPUT_FILE = REPO_ROOT / "data/primary/animal/Luke_2018/Luke_Termites_SoilPits.csv"
OUTPUT_FILE = REPO_ROOT / "data/derived/animal/Luke_2018/luke_2018_termite_density.csv"

totals: dict[str, int] = {}
pit_counts: dict[str, int] = {}
sampling_dates: dict[str, str] = {}
seen_pits: set[tuple[str, int]] = set()
with INPUT_FILE.open(newline="", encoding="utf-8-sig") as source:
    metadata = csv.reader(source)
    for _ in range(9):
        if next(metadata, None) is None:
            raise ValueError("Input is missing metadata records and data header.")
    reader = csv.DictReader(source)
    required = {"2nd.order.point", "Pit.number", "No..of.termites", "Date"}
    if not required.issubset(reader.fieldnames or []):
        raise ValueError(f"Input must contain columns: {sorted(required)}")
    for row_number, row in enumerate(reader, start=11):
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
            raise ValueError(
                f"Negative adult count or invalid pit at record {row_number}."
            )
        if (location, pit) in seen_pits:
            raise ValueError(f"Duplicate pit {pit} at second-order point {location}.")
        try:
            sampling_date = datetime.strptime(row["Date"], "%d/%m/%Y").strftime(
                "%d/%m/%Y"
            )
        except (TypeError, ValueError) as error:
            raise ValueError(
                f"Invalid sampling date at record {row_number}."
            ) from error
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

site_minimums: dict[str, float] = {}
site_maximums: dict[str, float] = {}
for site in sorted(set(sites.values())):
    site_densities = [
        density for location, density in densities.items() if sites[location] == site
    ]
    site_minimums[site] = min(site_densities)
    site_maximums[site] = max(site_densities)
    if site_minimums[site] == site_maximums[site]:
        raise ValueError(
            f"Min-max scaling is undefined when all densities in {site} are equal."
        )

OUTPUT_FILE.parent.mkdir(parents=True, exist_ok=True)
with OUTPUT_FILE.open("w", newline="", encoding="utf-8") as destination:
    writer = csv.writer(destination)
    writer.writerow(
        [
            "Location",
            "site",
            "Date",
            "Sum - No..of.termites",
            "Count - No..of.termites",
            "PitArea",
            "TotalPitArea",
            "Density(cm2)",
            "Density(ha)",
            "ScaledDensity",
        ]
    )
    for location in sorted(totals):
        density = densities[location]
        site = sites[location]
        minimum = site_minimums[site]
        maximum = site_maximums[site]

        writer.writerow(
            [
                location,
                site,
                sampling_dates[location],
                totals[location],
                pit_counts[location],
                PIT_AREA_CM2,
                # total pit area for the current location
                pit_counts[location] * PIT_AREA_CM2,
                # density = adult abundance / total pit area, in individuals/cm²
                density,
                density * CM2_PER_HECTARE,
                (density - minimum) / (maximum - minimum),
            ]
        )
print(f"Pit area = 3.14 * 6 * 6 = {PIT_AREA_CM2:.2f} cm2")
print(f"Wrote termite density by second-order point to {OUTPUT_FILE}")
