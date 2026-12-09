#!/bin/bash

set -euo pipefail

PREP_ROOT="${1:-data/sensitivity/soil_litter_inputs}"
DATA_DIR="${PREP_ROOT}/data"
CONFIG_DIR="${PREP_ROOT}/config"
SCENARIO_COUNT_FILE="${DATA_DIR}/n_scenarios.txt"

if [[ ! -f "${SCENARIO_COUNT_FILE}" ]]; then
  echo "Missing scenario count: ${SCENARIO_COUNT_FILE}"
  exit 1
fi

N_RUNS="$(cat "${SCENARIO_COUNT_FILE}")"
if [[ ! "${N_RUNS}" =~ ^[1-9][0-9]*$ ]]; then
  echo "Invalid scenario count in ${SCENARIO_COUNT_FILE}: ${N_RUNS}"
  exit 1
fi

fixed_files=(
  "n_scenarios.txt"
  "sobol_matrix.rds"
  "elevation_maliau_10x10_mean.nc"
  "era5_maliau_10x10_2010_2020_mean.nc"
  "plant_input_data_maliau_2_mean.nc"
  "cohort_data_1_cm_maliau_2.csv"
  "animal_functional_groups_Maliau_level5.csv"
  "plant_pft_definitions_maliau_2.csv"
  "example_enzyme_parameters.csv"
  "example_microbial_groups.csv"
)

for filename in "${fixed_files[@]}"; do
  if [[ ! -f "${DATA_DIR}/${filename}" || -L "${DATA_DIR}/${filename}" ]]; then
    echo "Missing prepared input: ${DATA_DIR}/${filename}"
    exit 1
  fi
done

for index in $(seq 1 "${N_RUNS}"); do
  filename="${DATA_DIR}/soil_litter_data_${index}.nc"
  if [[ ! -f "${filename}" || -L "${filename}" ]]; then
    echo "Missing prepared input: ${filename}"
    exit 1
  fi
done

expected_data_entries=$((${#fixed_files[@]} + N_RUNS))
actual_data_entries="$(find "${DATA_DIR}" -mindepth 1 -maxdepth 1 | wc -l)"
if [[ "${actual_data_entries}" -ne "${expected_data_entries}" ]]; then
  echo "Unexpected entries in ${DATA_DIR}: expected ${expected_data_entries}," \
    "got ${actual_data_entries}"
  exit 1
fi

if [[ ! -f "${CONFIG_DIR}/config.toml" ||
      -L "${CONFIG_DIR}/config.toml" ]]; then
  echo "Missing prepared config: ${CONFIG_DIR}/config.toml"
  exit 1
fi

actual_config_entries="$(find "${CONFIG_DIR}" -mindepth 1 -maxdepth 1 | wc -l)"
if [[ "${actual_config_entries}" -ne 1 ]]; then
  echo "Unexpected entries in ${CONFIG_DIR}: expected 1, got ${actual_config_entries}"
  exit 1
fi
