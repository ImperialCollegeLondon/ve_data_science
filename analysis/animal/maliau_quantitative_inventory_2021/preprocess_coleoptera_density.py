"""
---
title: Preprocess Maliau Quantitative Inventory Coleoptera density

description: |
  Aggregate beetle counts from destructively sampled deadwood by plot and
  functional group, and divide by an assumed 50 m by 1 m transect area.

virtual_ecosystem_module: Animal
status: in progress

input_files:
  - name: NHM_Quantitative_Inventory.xlsx
    path: data/primary/animal/maliau_quantitative_inventory_2021/
    description: Source workbook containing Coleoptera, Locations and Summary sheets.

output_files:
  - name: coleoptera_density.csv
    path: data/derived/animal/maliau_quantitative_inventory_2021/
    description: |
      One row per plot, with abundance and approximate density per square metre
      for each functional group.
  - name: locations.csv
    path: data/derived/animal/maliau_quantitative_inventory_2021/
    description: Original plot-centre locations, with standardised column names.

package_dependencies:
  - openpyxl

usage_notes: |
  Run this script with Python from the repository root.
  The workbook describes the taxon columns as numbers of taxa, but they are
  interpreted here as individual counts per taxon, as specified for this
  analysis. Confirm this interpretation against the source documentation.
  The workbook describes a 100 m transect through each plot. We instead assume
  50 m was sampled: most distances are within 0-50 m, and SAFE_Plot_1
  observations occur between 60 and 93.4 m. This interpretation is unverified.
  Deadwood items crossing each transect were destructively sampled; a 1 m width
  is assumed, not measured. The result is not necessarily an unbiased estimate
  of total ground density. Survey dates are dataset-wide; coordinates are plot
  centres. Ground habitat for all recorded taxa was assigned by Nick.
  Diets and functional-group assignments are:
    - Carabinae: invertebrate prey (trait matrix), carnivorous ground.
    - Cerylonidae: fungi (trait matrix), fungivorous ground.
    - Corylophidae: fungi (assigned by Nick), fungivorous ground.
    - Scolytinae: fruit (trait matrix), herbivorous ground (assigned by Nick).
    - Elateridae: roots (trait matrix), herbivorous ground (assigned by Nick).
    - Endomychidae: deadwood (trait matrix), herbivorous ground (assigned by Nick).
    - Georissidae: detritus (assigned by Nick), detritivorous ground litter fauna.
    - Hydrophilidae: organic matter and omnivory (assigned by Nick),
      detritivorous ground litter fauna (assigned by Nick). The trait matrix
      marks this family aquatic and carnivorous.
    - Limnichidae: foliage (trait matrix), herbivorous ground.
    - Aleocharinae, Osoriinae, Oxytelinae, Pselaphinae, Scydmaeninae:
      carnivory and fungi (trait matrix), omnivorous ground (assigned by Nick).
    - Tenebrionidae and Leiochrini: fungi (trait matrix), fungivorous ground.
  The diet trait source is the user-provided
  TraitMatrix_SAFE_Functional_Groups_template.csv. The provisional
  omnivorous_ground_invertebrates group is not present in the supplied Level 3
  model FG definitions. The assigned herbivorous ground group is defined there
  as foliage-feeding, unlike fruit-, root-, or deadwood-feeding taxa.
---
"""  # noqa: D205, D212, D400, D415

import csv
from collections import Counter
from datetime import datetime
from pathlib import Path

import openpyxl

REPO_ROOT = Path(__file__).resolve().parents[3]
INPUT_FILE = (
    REPO_ROOT
    / "data/primary/animal/maliau_quantitative_inventory_2021"
    / "NHM_Quantitative_Inventory.xlsx"
)
OUTPUT_DIR = REPO_ROOT / "data/derived/animal/maliau_quantitative_inventory_2021"
TRANSECT_LENGTH_M = 50
ASSUMED_WIDTH_M = 1
TRANSECT_AREA_M2 = TRANSECT_LENGTH_M * ASSUMED_WIDTH_M

taxon_to_fg = {
    "Carabinae": "carnivorous_ground_invertebrates",
    "Cerylonidae": "fungivorous_ground_invertebrates",
    "Corylophidae": "fungivorous_ground_invertebrates",
    "Scolytinae": "herbivorous_ground_invertebrates",
    "Elateridae": "herbivorous_ground_invertebrates",
    "Endomychidae": "herbivorous_ground_invertebrates",
    "Georissidae": "detritivorous_ground_litter_fauna",
    "Hydrophilidae": "detritivorous_ground_litter_fauna",
    "Limnichidae": "herbivorous_ground_invertebrates",
    "Aleocharinae": "omnivorous_ground_invertebrates",
    "Osoriinae": "omnivorous_ground_invertebrates",
    "Oxytelinae": "omnivorous_ground_invertebrates",
    "Pselaphinae": "omnivorous_ground_invertebrates",
    "Scydmaeninae": "omnivorous_ground_invertebrates",
    "Tenebrionidae": "fungivorous_ground_invertebrates",
    "Leiochrini": "fungivorous_ground_invertebrates",
}


workbook = openpyxl.load_workbook(INPUT_FILE, read_only=True, data_only=True)
# extract start and end date from the Summary sheet
summary = {
    row[0]: row[1]
    for row in workbook["Summary"].iter_rows(values_only=True)
    if row[0] in {"Start date", "End date"}
}
coleoptera = list(workbook["Coleoptera"].iter_rows(values_only=True))
locations = list(workbook["Locations"].iter_rows(values_only=True))
workbook.close()

start = summary.get("Start date")
end = summary.get("End date")
if not isinstance(start, datetime) or not isinstance(end, datetime) or end < start:
    raise ValueError("Summary must contain a valid survey start and end date.")

if len(coleoptera) < 11 or coleoptera[9][1:4] != (
    "Plot",
    "TransectDistance",
    "DeadwoodID",
):
    raise ValueError("Coleoptera sheet has unexpected column names or no data.")
taxa = coleoptera[9][4:]
if (
    not taxa
    or any(not isinstance(taxon, str) or not taxon.strip() for taxon in taxa)
    or len(set(taxa)) != len(taxa)
):
    raise ValueError("Coleoptera taxon column names must be non-empty and unique.")
if set(taxa) != set(taxon_to_fg):
    raise ValueError(
        "Coleoptera taxa do not match the functional-group mapping: "
        f"unmapped={sorted(set(taxa) - set(taxon_to_fg))}, "
        f"absent={sorted(set(taxon_to_fg) - set(taxa))}."
    )

if not locations or locations[0] != (
    "Location name",
    "New",
    "Latitude",
    "Longitude",
    "Type",
):
    raise ValueError("Locations sheet has unexpected column names.")
location_rows = [row for row in locations[1:] if row[0] is not None]
location_names = [row[0] for row in location_rows]
if len(set(location_names)) != len(location_names):
    raise ValueError("Locations sheet contains duplicate plot names.")

counts: Counter[tuple[str, str]] = Counter()
deadwood_counts: Counter[str] = Counter()
seen_items: set[str] = set()
missing_distance = 0
for row_number, row in enumerate(coleoptera[10:], start=11):
    plot, distance, deadwood_id = row[1:4]
    if not isinstance(plot, str) or not plot.strip() or plot not in location_names:
        raise ValueError(f"Unknown or missing plot at Coleoptera row {row_number}.")
    if "_Plot_" not in plot or not plot.split("_Plot_", 1)[0]:
        raise ValueError(f"Cannot determine site for plot {plot!r}.")
    if not isinstance(deadwood_id, str) or not deadwood_id.strip():
        raise ValueError(f"Missing deadwood ID at Coleoptera row {row_number}.")
    if deadwood_id in seen_items:
        raise ValueError(f"Duplicate deadwood ID {deadwood_id!r}.")
    seen_items.add(deadwood_id)
    if distance is None or distance == "NA":
        missing_distance += 1
    deadwood_counts[plot] += 1
    for taxon, value in zip(taxa, row[4:], strict=True):
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            raise ValueError(
                f"Invalid count for {taxon} at Coleoptera row {row_number}."
            )
        counts[plot, taxon_to_fg[taxon]] += value

if not deadwood_counts:
    raise ValueError("Coleoptera sheet contains no sampled deadwood items.")

functional_groups = sorted(set(taxon_to_fg.values()))
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
with (OUTPUT_DIR / "coleoptera_density.csv").open(
    "w", newline="", encoding="utf-8"
) as destination:
    writer = csv.writer(destination)
    writer.writerow(
        [
            "location",
            "site",
            "sampled_deadwood_items",
            "transect_length_m",
            "assumed_width_m",
            "assumed_area_m2",
            "density_m2",
            "survey_start",
            "survey_end",
        ]
        + [f"abundance_{fg}" for fg in functional_groups]
        + [f"density_m2_{fg}" for fg in functional_groups]
    )
    for plot in sorted(deadwood_counts):
        site = plot.split("_Plot_", 1)[0].lower()
        writer.writerow(
            [
                plot,
                site,
                deadwood_counts[plot],
                TRANSECT_LENGTH_M,
                ASSUMED_WIDTH_M,
                TRANSECT_AREA_M2,
                start.date().isoformat(),
                end.date().isoformat(),
            ]
            + [counts[plot, fg] for fg in functional_groups]
            + [counts[plot, fg] / TRANSECT_AREA_M2 for fg in functional_groups]
        )

with (OUTPUT_DIR / "locations.csv").open(
    "w", newline="", encoding="utf-8"
) as destination:
    writer = csv.writer(destination)
    writer.writerow(["location", "new", "latitude", "longitude", "type"])
    writer.writerows(location_rows)

print(
    f"Processed {len(deadwood_counts)} plots and {len(seen_items)} deadwood "
    f"items; included {missing_distance} item(s) with missing transect distance."
)
print(f"Wrote Coleoptera density and locations to {OUTPUT_DIR}")
