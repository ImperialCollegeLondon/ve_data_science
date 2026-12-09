#!/bin/bash
#PBS -l select=1:ncpus=64:mem=64gb
#PBS -l walltime=0:30:00
#PBS -j oe
#PBS -o analysis/soil/sensitivity/input_data/pbs_logs/

set -euo pipefail

PBS_O_WORKDIR="${PBS_O_WORKDIR:?PBS_O_WORKDIR is required}"
PROJECT_ROOT="$(git -C "${PBS_O_WORKDIR}" rev-parse --show-toplevel)"
cd "${PROJECT_ROOT}"

PREP_ROOT="data/sensitivity/soil_litter_inputs"
DATA_DIR="${PREP_ROOT}/data"
CONFIG_DIR="${PREP_ROOT}/config"
COMPLETE_MARKER="${PREP_ROOT}/.build-complete"
LOCK_FILE="${PREP_ROOT}/.build.lock"
VALIDATOR="analysis/soil/sensitivity/input_data/validate_prepared_inputs.sh"

if ! command -v flock >/dev/null 2>&1; then
  echo "flock is required to lock ${PREP_ROOT}."
  exit 1
fi

if [[ -L "${PREP_ROOT}" || -L "${DATA_DIR}" || -L "${CONFIG_DIR}" ||
      -L "${LOCK_FILE}" ]]; then
  echo "Refusing to use symlinks in ${PREP_ROOT}."
  exit 1
fi

mkdir -p "${PREP_ROOT}"
exec 9>"${LOCK_FILE}"
if ! flock -n 9; then
  echo "Another preparation or submission command holds ${LOCK_FILE}."
  exit 1
fi

on_exit() {
  local status=$?
  trap - EXIT
  if [[ "${status}" -ne 0 ]]; then
    rm -f "${COMPLETE_MARKER}"
  fi
  exit "${status}"
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

rm -f "${COMPLETE_MARKER}"

module load tools/prod
module load R/4.6.1-gfbf-2026.1
module load netCDF/4.10.0-gompi-2026.1

if ! command -v Rscript >/dev/null 2>&1; then
  echo "Rscript is unavailable; load the project's R environment before submitting."
  exit 1
fi

rm -rf "${DATA_DIR}" "${CONFIG_DIR}"
mkdir -p "${DATA_DIR}" "${CONFIG_DIR}"

Rscript analysis/soil/sensitivity/input_data/build_data_sensitivity.R
Rscript analysis/soil/sensitivity/input_data/build_config_sensitivity.R
bash "${VALIDATOR}"
touch "${COMPLETE_MARKER}"

# submit this from the ve_data_science root directory with:
# cd ve_data_science
# Install the scoped R packages as described in README.md first.
# mkdir -p analysis/soil/sensitivity/input_data/pbs_logs
# qsub analysis/soil/sensitivity/input_data/build_data_and_config.sh
