#!/usr/bin/env bash
set -euo pipefail

scenario_dir=data/scenarios/maliau/maliau_2
config_dir="$scenario_dir/config/main"
mkdir -p "$scenario_dir/out"
uv run --group dev ve_run \
	"$config_dir/core_config.toml" \
	"$config_dir/litter_config.toml" \
	"$config_dir/soil_config.toml" \
	"$config_dir/abiotic_simple_config.toml" \
	"$config_dir/animal_config.toml" \
	"$config_dir/plant_config.toml" \
	"$config_dir/hydrology_config.toml" \
	-o "$scenario_dir/out" \
	--logfile "$scenario_dir/out/logfile.log"
