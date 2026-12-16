# Soil and litter input sensitivity analysis

This workflow generates a Sobol design, runs Virtual Ecosystem (VE) on CX3,
and prepares outputs for [sensitivity.qmd](sensitivity.qmd). This setup covers
only the scripts in this directory and the helper functions they call. It does
not restore the repository-wide R environment or require `renv` or `uvr`.

Run commands from the **root of a personal HPC checkout** of `ve_data_science`,
not from this directory. See [HPC setup](../../../../docs/hpc_setup.md) for
access and checkout instructions.

## Connect and prepare the checkout

```bash
ssh userid@login.cx3.hpc.imperial.ac.uk
```

Clone the repository into your personal HPC directory if needed. From the
checkout root, prepare Python and the PBS log directory:

```bash
uv sync --locked --group dev
mkdir -p analysis/soil/sensitivity/input_data/pbs_logs
```

Python uses the VE development commit pinned in the repository's `uv.lock`.
Use the same lock file locally and on CX3 to test the same build. Do not change
`.venv` while array jobs use it. See
[uv setup](../../../../docs/uv_setup.md).

## Set up R on CX3

The R jobs use normal R startup settings. No shell exports or `qsub -v` are
needed. Use the same R module for installation and both R jobs. Before using
this default-library setup, ensure the HPC checkout's `.Rprofile` does not
activate `renv` and `.Renviron` does not redirect library paths. Startup files
are no longer bypassed and can change which packages the jobs load.
The installer creates R's default user library if needed. This library is
shared with other workflows using that R version; do not update its packages
while jobs use them.

### Packages needed by this workflow

| Stage | Direct R packages, including called helpers |
| --- | --- |
| Prepare data and configuration | `tidyverse`, `sensobol`, `tidync`, `RNetCDF`, `toml`, `tomledit`, `mirai`, `carrier`, `here`, `reshape2`, `cli` |
| Post-process Zarr outputs | `tidyverse`, `mirai`, `carrier`, `arrow`, `pizzarr`, `here`, `reshape2`, `cli` |

Install only these packages and their required dependencies. The scripts load
`tidyverse`, so its imports are required. `purrr::in_parallel()` also requires
`carrier >= 0.3.0` and `mirai >= 2.5.1`; these are purrr `Suggests`, so they
must be installed explicitly when `Suggests` are excluded. Other optional
`Suggests`, report-only packages, and unrelated packages from `renv.lock` are
not required. This scoped setup installs current repository versions, not the
versions pinned in `renv.lock`.

### Build environment

The existing R jobs load `R/4.6.1-gfbf-2026.1` and
`netCDF/4.10.0-gompi-2026.1`. Confirm their availability before installing:

```bash
module load tools/prod
module spider R/4.6.1-gfbf-2026.1
module spider netCDF/4.10.0-gompi-2026.1
module spider CMake/3.31.11-GCCcore-15.2.0
module spider Rust/1.94.1-GCCcore-15.2.0
module spider OpenSSL/3
module spider HarfBuzz/14.2.0-GCCcore-15.2.0
module spider FriBidi/1.0.16-GCCcore-15.2.0
```

The Rust, HarfBuzz, and FriBidi versions match the GCCcore 15.2 stack used by
the R, CMake, and NetCDF modules below. OpenSSL/3 is available; check its
prerequisites with `module spider OpenSSL/3`. Some libraries may already come
with R or NetCDF.

| Dependency | Purpose |
| --- | --- |
| CMake >= 3.26 and C++20 compiler | Build Arrow locally; CMake also builds bundled libuv for `fs` |
| NetCDF C development libraries | `RNetCDF`, `tidync` |
| Rust >= 1.91, Cargo, OpenSSL development library | `pizzarr`; Rust and Cargo also build `tomledit` |
| HarfBuzz, FriBidi, Fontconfig, FreeType | `textshaping`, `systemfonts`, `ragg`, imported by `tidyverse` |
| PNG, JPEG, TIFF, WebP development libraries | `ragg` and its image support |
| libcurl and libxml2 development libraries | `curl`, `xml2`, imported by `tidyverse` |

### Install once on a compute node

Add any missing module loads identified above to this job before submitting.
The example uses the same R and NetCDF versions as the workflow jobs and
installs all required R packages into the default user library.

Arrow's C++ library is built locally for compatibility with CX3's system
libraries, with Parquet enabled. The CMake override selects bundled
`uriparser`'s overflow-checked `realloc` fallback, avoiding dependence on
`reallocarray` declaration visibility in system headers. The `fs` package uses
bundled static libuv. Keep these build settings inside the submitted job,
before `Rscript`; they are not required in the ordinary workflow jobs.

The override is supported by
[Arrow 26.0.1's build script][arrow-build] and uses the existing
[uriparser 1.0.2 allocation fallback][uriparser-memory]. This configuration
still requires verification on CX3 through the package-load and Parquet checks
included below.

```bash
qsub <<'EOF'
#!/bin/bash
#PBS -l select=1:ncpus=4:mem=32gb
#PBS -l walltime=24:00:00
#PBS -j oe
#PBS -o analysis/soil/sensitivity/input_data/pbs_logs/
set -euo pipefail
cd "${PBS_O_WORKDIR:?PBS_O_WORKDIR is required}"
module load tools/prod
module load R/4.6.1-gfbf-2026.1
module load CMake/3.31.11-GCCcore-15.2.0
module load Rust/1.94.1-GCCcore-15.2.0
module load OpenSSL/3
module load HarfBuzz/14.2.0-GCCcore-15.2.0
module load FriBidi/1.0.16-GCCcore-15.2.0
module load netCDF/4.10.0-gompi-2026.1
module list
export MAKEFLAGS=-j4
export OMP_NUM_THREADS=1
export OPENBLAS_NUM_THREADS=1
export LIBARROW_BINARY=false
export LIBARROW_BUILD=true
export ARROW_USE_PKG_CONFIG=false
export ARROW_PARQUET=ON
export EXTRA_CMAKE_FLAGS="${EXTRA_CMAKE_FLAGS:-} -DHAVE_REALLOCARRAY:BOOL=OFF"
export USE_BUNDLED_LIBUV=1
Rscript -e '
  lib <- path.expand(Sys.getenv("R_LIBS_USER"))
  dir.create(lib, recursive = TRUE, showWarnings = FALSE)
  stopifnot(dir.exists(lib), file.access(lib, 2L) == 0L)
  .libPaths(c(lib, .libPaths()))
  packages <- c("tidyverse", "sensobol", "tidync", "RNetCDF", "toml",
                "tomledit", "mirai", "carrier", "here", "reshape2", "cli",
                "arrow", "pizzarr")
  install.packages(
    packages,
    lib = lib,
    repos = c(CRAN = "https://cloud.r-project.org",
              zarr = "https://zarr-developers.r-universe.dev"),
    dependencies = c("Depends", "Imports", "LinkingTo"),
    Ncpus = 1L,
    type = "source"
  )
  for (package in packages) library(package, character.only = TRUE)
  stopifnot(
    packageVersion("purrr") >= numeric_version("1.1.0"),
    packageVersion("carrier") >= numeric_version("0.3.0"),
    packageVersion("mirai") >= numeric_version("2.5.1")
  )
  print(vapply(packages, find.package, character(1)))
  test_file <- tempfile(fileext = ".parquet")
  arrow::write_parquet(data.frame(value = 1L), test_file)
  stopifnot(identical(
    as.data.frame(arrow::read_parquet(test_file)), data.frame(value = 1L)
  ))
  unlink(test_file)
  print(sessionInfo())
'
EOF
```

Save the job ID and wait for installation to finish. Inspect the PBS log and
require `Exit_status = 0` from `qstat -x -f <job_id>` before proceeding. The job
loads every required package and checks a Parquet write/read round trip; these
checks must complete successfully even if `install.packages()` only warns
about installation failures. If a workflow reports that `carrier` is required
for parallel map, resubmit this installation job with the same R module, wait
for a successful package-load check, and then rerun the failed workflow stage.

## 1. Stage input data

The scripts use Maliau inputs under
`data/scenarios/maliau/maliau_2/data/main/` and the Git-tracked grid definition
`data/derived/site/maliau/maliau_grid_definition.toml`.

`git pull` first. Git supplies the grid definition; the command below copies
the other eleven non-Git inputs from shared RDS. Confirm all eleven source files
are present and match the selected dataset and VE version in `uv.lock`. If an
input is unavailable through Globus or absent from shared RDS, obtain it from
its data owner before running this all-file command.

```bash
rsync -tv --files-from=- \
  /rds/general/project/virtual_rainforest/live/ve_data_science/ ./ <<'EOF'
data/scenarios/maliau/maliau_2/data/main/soil_maliau.nc
data/scenarios/maliau/maliau_2/data/main/litter_maliau.nc
data/scenarios/maliau/maliau_2/data/main/elevation_maliau_10x10.nc
data/scenarios/maliau/maliau_2/data/main/era5_maliau_10x10_2010_2020.nc
data/scenarios/maliau/maliau_2/data/main/plant_input_data_maliau_2.nc
data/scenarios/maliau/maliau_2/data/main/cohort_data_1_cm_maliau_2.csv
data/scenarios/maliau/maliau_2/data/main/animal_functional_groups_Maliau_level1.csv
data/scenarios/maliau/maliau_2/data/main/plant_pft_definitions_maliau_2.csv
data/scenarios/maliau/maliau_2/data/main/plant_constants_maliau_2.csv
data/scenarios/maliau/maliau_2/data/main/example_enzyme_parameters.csv
data/scenarios/maliau/maliau_2/data/main/example_microbial_groups.csv
EOF
```

## 2. Prepare inputs and configuration on CX3

Submit:

```bash
qsub analysis/soil/sensitivity/input_data/build_data_and_config.sh
```

If installed packages need shared libraries from extra modules, add the same
runtime module loads to `build_data_and_config.sh` and
`post_process_outputs.sh`. Build tools such as CMake and Cargo are not needed
for ordinary package loading.

The job takes an exclusive lock, then replaces
`data/sensitivity/soil_litter_inputs/data/` and
`data/sensitivity/soil_litter_inputs/config/`. This removes stale numbered
inputs and configuration from earlier test runs. Existing output under `out/`
is not changed. Do not rebuild while an array job may still read these inputs.

The job writes the Sobol matrix, `n_scenarios.txt`, numbered NetCDF inputs,
fixed inputs, and `data/sensitivity/soil_litter_inputs/config/config.toml`.
The current design uses base sample size 100 and seed 777. Its 64 R workers
match the PBS CPU request; adjust both together if changing resources. The
`SA_WORKERS` environment variable overrides the worker count for local tests.

A successful job validates the exact data and config file set, then creates
`data/sensitivity/soil_litter_inputs/.build-complete`. Failed or interrupted
jobs leave no completion marker. Wait for successful completion before
submitting VE. Inspect the PBS log and exit status with
`qstat -x -f <job_id>`. Keep the checkout and R library unchanged while jobs
use them.

## Optional: test one VE run locally before submitting

A single local run catches failures that would affect every array task, such
as invalid configuration, unresolved data paths, or model errors. It does not
catch failures caused by specific input values, CX3-specific problems, or
quota limits. Run it on a local checkout, from the repository root, in Bash
(Git Bash works on Windows). It needs R with the packages listed above,
including `carrier >= 0.3.0`, and the input data from step 1.

Install the same locked VE development build used on CX3 before the run:

```bash
uv sync --locked --group dev
```

To test a newer development commit, update the lock separately with
`uv sync --group dev --upgrade-package virtual-ecosystem`, then use that
updated `uv.lock` on CX3. Updating the lock can change other dependencies too.

Build the inputs locally with fewer R workers. `SA_WORKERS` overrides the 64
workers used on CX3; two workers keep the local machine responsive. The build
writes about 5,000 small NetCDF files and takes a few minutes.

```bash
P=data/sensitivity/soil_litter_inputs
rm -rf "$P/data" "$P/config"
mkdir -p "$P/data" "$P/config"
SA_WORKERS=2 Rscript analysis/soil/sensitivity/input_data/build_data_sensitivity.R
Rscript analysis/soil/sensitivity/input_data/build_config_sensitivity.R
bash analysis/soil/sensitivity/input_data/validate_prepared_inputs.sh
```

Check the configuration and data paths without running the model. The output
directory must already exist:

```bash
mkdir -p "$P/validate_only"
uv run --locked --no-sync ve_run "$P/config/config.toml" \
  -p SOIL_LITTER_DATA="$P/data/soil_litter_data_1.nc" \
  --validate-config-only -o "$P/validate_only"
rm -rf "$P/validate_only"
```

Run array task 1 exactly as PBS would, with one thread:

```bash
export PBS_O_WORKDIR="$(pwd)" PBS_ARRAY_INDEX=1
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1
time bash analysis/soil/sensitivity/input_data/ve.sh
```

The test passes if `ve.sh` exits with status 0, `$P/out/array_subJob_1/logfile.log`
has no errors, and `model_data.zarr` contains time index 24. Investigate
warnings and implausible outputs even when the run completes. Record the run
time, peak memory, and the file count and size of `model_data.zarr`. Compare
these, multiplied by the value in `n_scenarios.txt` where relevant, with the
1-hour and 4 GB task request and your CX3 quota.

Delete local `$P/out/` afterwards. The submitter refuses to run if it exists.

## 3. Submit the VE array

Check storage space and file-count quota. Each run preserves a Zarr store,
which can contain many files. `out/` must not exist: the submitter refuses to
reuse it. Move old output aside only after its jobs stop, and preserve its
matching inputs and Sobol matrix.

```bash
quota
bash analysis/soil/sensitivity/input_data/submit_ve_array.sh
```

The submitter requires the completion marker and validates the exact prepared
file set before it runs `uv sync --locked --group dev`. It then submits one PBS
array task per scenario, with at most 100 tasks running concurrently. Save the
array job ID. Each task runs [ve.sh](ve.sh), selects its one-based input index,
and requests one CPU, 4 GB, and one hour. The task runs the locked VE development
build and stops at update 24. The report currently selects time index 24; confirm
that this endpoint is appropriate for the analysis.

Keep the checkout, `uv.lock`, and `.venv` unchanged until every task finishes.
Monitor with `qstat -u "$USER"` and inspect completed status with
`qstat -x -f <job_id>`. Each task writes to
`data/sensitivity/soil_litter_inputs/out/array_subJob_<index>/`, including
`model_data.zarr` and `logfile.log`. Joined PBS stdout and stderr appear under
`analysis/soil/sensitivity/input_data/pbs_logs/` after tasks finish. Check exit
statuses and logs, not only the presence of a Zarr directory. Preserve partial
outputs when investigating failures; an existing task directory prevents retry.

The generic HPC runner converts and removes Zarr output. Do not substitute it
for this runner without adapting post-processing.

## 4. Post-process and analyse

Wait until every array task succeeds, then submit:

```bash
qsub analysis/soil/sensitivity/input_data/post_process_outputs.sh
```

The job requests 128 CPUs, 512 GB, and 12 hours, matching its 128 R workers.
It requires the matching Sobol matrix and one `model_data.zarr` per scenario.
It checks scenario indices and writes
`data/sensitivity/soil_litter_inputs/out/all_continuous_data_merged.parquet`.
Inspect the PBS log and exit status before using the Parquet file.

Render the report on a non-HPC machine with Quarto and the report packages
installed, from the repository root. Report-only packages are not part of the
CX3 installation. Run the command locally:

```bash
quarto render analysis/soil/sensitivity/input_data/sensitivity.qmd --execute-dir .
```

Use this README's sequence rather than the report's older full-restore and
submission examples. The report contains unresolved scientific choices,
including the endpoint, input bounds, and uncertainty assessment.
