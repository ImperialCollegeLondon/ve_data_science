#!/bin/bash

set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

PREP_ROOT="data/sensitivity/soil_litter_inputs"
DATA_DIR="${PREP_ROOT}/data"
OUT_ROOT="${PREP_ROOT}/out"
SCENARIO_COUNT_FILE="${DATA_DIR}/n_scenarios.txt"
COMPLETE_MARKER="${PREP_ROOT}/.build-complete"
LOCK_FILE="${PREP_ROOT}/.build.lock"
VALIDATOR="analysis/soil/sensitivity/input_data/validate_prepared_inputs.sh"
MAX_CONCURRENT_JOBS=100

if ! command -v flock >/dev/null 2>&1; then
  echo "flock is required to lock ${PREP_ROOT}."
  exit 1
fi

if [[ -L "${PREP_ROOT}" || -L "${DATA_DIR}" ||
      -L "${PREP_ROOT}/config" || -L "${LOCK_FILE}" ]]; then
  echo "Refusing to use symlinks in ${PREP_ROOT}."
  exit 1
fi

mkdir -p "${PREP_ROOT}"
exec 9>"${LOCK_FILE}"
if ! flock -n 9; then
  echo "Another preparation or submission command holds ${LOCK_FILE}."
  exit 1
fi

if [[ ! -f "${COMPLETE_MARKER}" ]]; then
  echo "Prepared inputs are incomplete: ${COMPLETE_MARKER} is missing."
  exit 1
fi

bash "${VALIDATOR}"

if [[ ! -f "${SCENARIO_COUNT_FILE}" ]]; then
  echo "Missing scenario count: ${SCENARIO_COUNT_FILE}"
  exit 1
fi

N_RUNS="$(cat "${SCENARIO_COUNT_FILE}")"
if [[ ! "${N_RUNS}" =~ ^[1-9][0-9]*$ ]]; then
  echo "Invalid scenario count in ${SCENARIO_COUNT_FILE}: ${N_RUNS}"
  exit 1
fi
if [[ -e "${OUT_ROOT}" ]]; then
  echo "Refusing to overwrite existing output directory: ${OUT_ROOT}"
  exit 1
fi

# Install the locked development VE version once before the array starts.
uv sync --locked --group dev
mkdir -p analysis/soil/sensitivity/input_data/pbs_logs
qsub -J "1-${N_RUNS}%${MAX_CONCURRENT_JOBS}" \
  analysis/soil/sensitivity/input_data/ve.sh
