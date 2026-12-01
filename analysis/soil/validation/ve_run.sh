#!/usr/bin/env bash
scenario_dir=data/scenarios/maliau/maliau_2
uv run --group dev ve_run \
	"$scenario_dir/config/main/core_config.toml" \
	"$scenario_dir/config/main/litter_config.toml" \
	"$scenario_dir/config/main/soil_config.toml" \
	"$scenario_dir/config/main/abiotic_simple_config.toml" \
	"$scenario_dir/config/main/animal_config.toml" \
	"$scenario_dir/config/main/plant_config.toml" \
	"$scenario_dir/config/main/hydrology_config.toml" \
	--to-netcdf \
	-o "$scenario_dir/out" \
	--logfile "$scenario_dir/out/logfile.log"
