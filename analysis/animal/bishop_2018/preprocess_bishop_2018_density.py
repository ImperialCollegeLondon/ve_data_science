"""
---
title: Preprocess Bishop 2018 soil-pit ant abundance

description: |
  Sum soil-pit ant morphotype abundance by location and functional group,
  then divide by the sampled pit area to calculate density.

virtual_ecosystem_module: Animal
author: Nicholas Wei Cheng Tan
status: final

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
  - name: bishop_2018_ant_data.csv
    path: data/derived/animal/bishop_2018/
    description: |
      Functional-group abundance and density per cm2, with sampling effort
      and area, by location.

package_dependencies:
  - openpyxl

usage_notes: |
  Run from the repository root:
  python3 analysis/animal/bishop_2018/preprocess_bishop_2018_density.py
  Location prefixes OG and OP identify Maliau and oil palm; other locations
  are assigned to SAFE.
  Genus assignments use the SAFE trait matrix and user-reviewed Level 3
  functional groups.
  Pheidole.UnK.Maj is included; the missing Plagiolepis1 count at OP3_757 P12
  is treated as zero by assumption. Each P- or W-labelled sample is assumed
  to represent a 12 x 12 cm soil pit.
---
"""  # noqa: D205, D212, D400, D415

import csv
import re
import warnings
from collections import Counter
from datetime import datetime
from pathlib import Path

import openpyxl

REPO_ROOT = Path(__file__).resolve().parents[3]
INPUT_FILE = REPO_ROOT / "data/primary/animal/bishop_2018/template_Bishop.xlsx"
OUTPUT_DIR = REPO_ROOT / "data/derived/animal/bishop_2018"
LOCATIONS_FILE = OUTPUT_DIR / "locations.csv"
OUTPUT_FILE = OUTPUT_DIR / "bishop_2018_ant_data.csv"
PIT_AREA_CM2 = 12 * 12
SITE_BY_PREFIX = {"OG": "maliau", "OP": "oil_palm"}
LOCATION_HEADER = ("Location name", "New", "Latitude", "Longitude", "Type")
REQUIRED_FIELDS = {
    "Location",
    "Second.Order",
    "Quadrat.Number",
    "Sample",
    "Date",
}

# Diet and foraging strata come from the SAFE trait matrix. Nick reviewed the
# Level 3 assignments; mixed diets are simplified to one functional group.
fg_to_genera = {
    "omnivorous_ground_ants": [
        "Acanthomyrmex",  # Invertebrates and seeds; terrestrial.
        "Aphaenogaster",  # Carnivore and herbivore; terrestrial.
        "Cardiocondyla",  # Nectar, carrion, seeds and fruit; terrestrial.
        "Lophomyrmex",  # Carnivore and herbivore; terrestrial.
        "Loweriella",  # Carnivore and herbivore; terrestrial.
        "Monomorium",  # Invertebrates and nectar; terrestrial.
        "Myrmecina",  # Carnivore and herbivore; terrestrial.
        "Pheidole",  # Invertebrates, carrion and seeds; terrestrial.
        "Meranoplus",  # Invertebrates, carrion, seeds and faeces; terrestrial.
        "Paratrechina",  # Invertebrates, carrion, fruit and faeces; terrestrial.
        "Solenopsis",  # Invertebrates, nectar and faeces; terrestrial.
        "Lordomyrma",  # Diet missing; assumed ground omnivore.
        "Mayriella",  # Diet missing; assumed ground omnivore.
    ],
    # Soil omnivores are absent from the supplied Level 3 groups.
    "omnivorous_soil_ants": [
        "Acropyga",  # Carnivore, herbivore and saprophage; subterranean.
        "Dorylus",  # Invertebrates and fruit; subterranean.
        "Epelysidris",  # Diet missing; assumed soil omnivore.
    ],
    # The supplied Level 3 groups lack ground-canopy omnivores.
    "omnivorous_ground_canopy_ants": [
        "Camponotus",  # Carnivore, herbivore and saprophage; ground and canopy.
        "Ochetellus",  # Carnivore, herbivore and saprophage; ground and canopy.
        "Polyrachis",  # Polyrhachis in trait matrix; ground-canopy omnivore.
    ],
    # The supplied Level 3 groups lack ground-canopy carnivores.
    # Assigned carnivore-saprophages without plant traits to carnivores.
    "carnivorous_ground_canopy_invertebrates": [
        "Anochetus",  # Invertebrates; ground and canopy.
        "Platythyrea",  # Invertebrates; ground and canopy.
        "Pristomyrmex",  # Invertebrates and carrion; ground and canopy.
        "Dolichoderus",  # Carnivore and saprophage; ground and canopy.
        "Iridomyrmex",  # Carnivore and saprophage; ground and canopy.
        "Plagiolepis",  # Carnivore and saprophage; ground and canopy.
        "Tetramorium",  # Carnivore and saprophage; ground and canopy.
    ],
    "omnivorous_canopy_ants_wasps": [
        "Echinopla",  # Carnivore and herbivore; arboreal.
        "Tetraponera",  # Carnivore, herbivore and saprophage; arboreal.
        "Crematogaster",  # Herbivore and saprophage
    ],
    "carnivorous_canopy_invertebrates": [
        "Cladomyrma",  # Arboreal coprophage
        "Tapinoma",  # Carnivore and saprophage; arboreal.
        "Technomyrmex",  # Carnivore and saprophage; arboreal.
    ],
    "carnivorous_ground_invertebrates": [
        "Aenictus",  # Invertebrates; terrestrial.
        "Amblyopone",  # Invertebrates; terrestrial.
        "Calyptomyrmex",  # Invertebrates; terrestrial.
        "Carebara",  # Invertebrates and carrion; terrestrial.
        "Centromyrmex",  # Invertebrates; subterranean.
        "Cerapachys",  # Invertebrates; terrestrial.
        "Cryptopone",  # Invertebrates; subterranean.
        "Dacetinops",  # Invertebrates; terrestrial.
        "Discothyrea",  # Invertebrates; terrestrial.
        "Eurhopalothrix",  # Invertebrates; terrestrial.
        "Gnamptogenys",  # Invertebrates; terrestrial.
        "Hypoponera",  # Invertebrates and carrion; terrestrial.
        "Leptogenys",  # Invertebrates; terrestrial.
        "Mystrium",  # Invertebrates; terrestrial.
        "Odontoponera",  # Invertebrates and carrion; terrestrial.
        "Pachycondyla",  # Invertebrates and carrion; terrestrial.
        "Pheidologeton",  # Invertebrates; terrestrial.
        "Ponera",  # Invertebrates; terrestrial.
        "Proatta",  # Invertebrates and carrion; terrestrial.
        "Probolomyrmex",  # Invertebrates; terrestrial.
        "Proceratinum",  # Taxa sheet parent Proceratium; terrestrial carnivore.
        "Protanilla",  # Invertebrates; terrestrial.
        "Strumigenys",  # Invertebrates; terrestrial.
        "Vollenhovia",  # Carnivore; terrestrial.
        "Myrmicaria",  # Carnivore and saprophage; terrestrial.
        "Nylanderia",  # Carnivore and saprophage; terrestrial.
        "Paraparatrechina",  # Carnivore and saprophage; terrestrial.
        "Pseudolasius",  # Terrestrial coprophage
    ],
    "fungivorous_ground_invertebrates": [
        "Euprenolepis",  # Fungi; terrestrial.
    ],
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
if header[8:12] != ("Total.Ants", "Total.Workers", "Juveniles", "Queens"):
    raise ValueError("RawAbundanceData has unexpected abundance summary columns.")

locations = location_rows[1:]
location_names = [row[0] for row in locations]
if any(not isinstance(name, str) or not name.strip() for name in location_names) or len(
    set(location_names)
) != len(location_names):
    raise ValueError("Locations sheet has missing or duplicate location names.")

# process the abundance rows and map them to sites using location prefixes
records: list[dict[str, object]] = []
for row_number, values in enumerate(abundance_rows[10:], start=11):
    record = dict(zip(header, values, strict=True))
    location = record["Location"]
    if not isinstance(location, str) or location not in location_names:
        raise ValueError(f"Unknown location at row {row_number}.")
    record["site"] = SITE_BY_PREFIX.get(location[:2], "safe")
    records.append(record)

# map morphotypes to functional groups based on their genus
genus_to_fg: dict[str, str] = {}
for functional_group, genera in fg_to_genera.items():
    for genus in genera:
        if genus in genus_to_fg:
            raise ValueError(f"Genus {genus} is assigned to multiple groups.")
        genus_to_fg[genus] = functional_group

# map unique morphotypes to functional groups based on their genus
morphotype_to_fg: dict[str, str] = {}
found_genera: set[str] = set()
for morphotype in header[12:]:
    if morphotype == "Pheidole.UnK.Maj":
        genus = "Pheidole"
    else:
        match = re.fullmatch(r"([A-Za-z]+)\d+(?:\.[A-Za-z0-9]+)*", morphotype)
        if not match:
            raise ValueError(f"Unrecognised morphotype column: {morphotype!r}")
        genus = match.group(1)
    if genus not in genus_to_fg:
        raise ValueError(f"No functional group for genus {genus}.")
    found_genera.add(genus)
    morphotype_to_fg[morphotype] = genus_to_fg[genus]

unused_genera = set(genus_to_fg) - found_genera
if unused_genera:
    raise ValueError(f"Mapped genera absent from workbook: {sorted(unused_genera)}")

# aggregate abundances by location and functional group
abundances: dict[str, dict[str, int]] = {}
sampling_dates: dict[str, str] = {}
sites: dict[str, str] = {}
sample_counts: Counter[str] = Counter()
seen_samples: set[tuple[str, str]] = set()
for row_number, record in enumerate(records, start=11):
    location = record["Location"]
    sample = record["Sample"]
    site = record["site"]
    date = record["Date"]
    if not isinstance(location, str) or not isinstance(site, str):
        raise ValueError(f"Invalid location or site at row {row_number}.")
    if not isinstance(sample, str) or not sample.strip():
        raise ValueError(f"Invalid sample at row {row_number}.")
    if (location, sample) in seen_samples:
        raise ValueError(f"Duplicate sample {sample} at location {location}.")
    if not isinstance(date, datetime):
        raise ValueError(f"Invalid sampling date at row {row_number}.")
    sampling_date = date.strftime("%d/%m/%Y")
    if location in sampling_dates and sampling_dates[location] != sampling_date:
        raise ValueError(f"Multiple sampling dates at location {location}.")
    if location in sites and sites[location] != site:
        raise ValueError(f"Multiple sites at location {location}.")
    seen_samples.add((location, sample))
    sampling_dates[location] = sampling_date
    sites[location] = site
    sample_counts[location] += 1
    if location not in abundances:
        abundances[location] = dict.fromkeys(fg_to_genera, 0)
    for morphotype, functional_group in morphotype_to_fg.items():
        value = record[morphotype]
        if (
            location == "OP3_757"
            and sample == "P12"
            and morphotype == "Plagiolepis1"
            and value == "NA"
        ):
            warnings.warn(
                "Assuming missing Plagiolepis1 count at OP3_757 P12 is zero.",
                stacklevel=1,
            )
            value = 0
        if not isinstance(value, int) or isinstance(value, bool) or value < 0:
            raise ValueError(
                f"Invalid count for {morphotype} at row {row_number}: {value!r}."
            )
        abundances[location][functional_group] += value

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
with LOCATIONS_FILE.open("w", newline="", encoding="utf-8") as destination:
    writer = csv.writer(destination)
    writer.writerow(["location", "new", "latitude", "longitude", "type"])
    writer.writerows(locations)

with OUTPUT_FILE.open("w", newline="", encoding="utf-8") as destination:
    writer = csv.writer(destination)
    writer.writerow(
        [
            "location",
            "site",
            "date",
            "sample_count",
            "pit_area_cm2",
            "total_pit_area_cm2",
        ]
        + [f"abundance_{group}" for group in fg_to_genera]
        + [f"density_cm2_{group}" for group in fg_to_genera]
    )
    for location in sorted(abundances):
        total_pit_area = sample_counts[location] * PIT_AREA_CM2
        densities = [
            abundances[location][group] / total_pit_area for group in fg_to_genera
        ]
        writer.writerow(
            [
                location,
                sites[location],
                sampling_dates[location],
                sample_counts[location],
                PIT_AREA_CM2,
                total_pit_area,
                *(abundances[location][group] for group in fg_to_genera),
                *densities,
            ]
        )

site_counts = Counter(record["site"] for record in records)
print(f"Read {len(records)} observations by site: {dict(site_counts)}")
print(
    f"Wrote functional-group densities for {len(abundances)} locations to {OUTPUT_FILE}"
)
print(f"Wrote sampling locations to {LOCATIONS_FILE}")
