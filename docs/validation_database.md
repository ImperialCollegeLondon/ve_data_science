# Build a schema-based validation database

This workflow uses YAML metadata to read source datasets, convert units, and
combine the data into one Parquet validation database.

## Workflow overview

<!-- markdownlint-disable MD013 -->

```mermaid
flowchart TD
  A["1. screen_dataset()<br/>Screen dataset and save one DOI YAML record"] --> B["2. add_schema()<br/>Add schema template for a 'proceed' record"]
  B --> C["3. Download source data and convert it to CSV"]
  C --> D["4. Complete schema: file path, variable mapping, units, keys, and spatial or temporal metadata"]
  D --> E{"5. Any VE-originated canonical variables that need a derived computation?"}
  E -- No --> F["6. build_validation_database()<br/>Build the harmonised validation database"]
  E -- Yes --> G["5. get_ve_variables.R<br/>Register the canonical variable and add its compute function"]
  G --> F
  F --> H["7. join_ve_outputs()<br/>Join VE outputs"]
  H --> I["8. weigh_validation_database.R<br/>Weigh observations by similarity to the simulation grid"]
```

<!-- markdownlint-enable MD013 -->

## Final validation database preview

The final output is a long table of one observation per row.
`build_validation_database()` harmonises source records into a standard schema,
and `join_ve_outputs()` adds VE-model output columns for the same spatial and
temporal context.

| Column | Meaning |
| --- | --- |
| `ID` | Stable observation ID generated from the source key. |
| `latitude`, `longitude` | Observation location in decimal degrees (WGS84) when available. For a bounding box, this is its centre unless set explicitly. |
| `latitude_min`, `latitude_max`, `longitude_min`, `longitude_max` | Observation bounding box in decimal degrees (WGS84). Point observations have zero width: each `_min` and `_max` equals the point. |
| `location_type` | Location classification such as a point or plot-level location. |
| `coordinate_source` | Where the coordinates came from: data columns, locations file, gazetteer fill, or missing. |
| `time_start`, `time_end` | Observation time window in UTC, stored as a half-open interval `[time_start, time_end)`. |
| `time_type` | Whether the timing is a whole-dataset window, instant, or interval. |
| `time_precision` | Temporal granularity, such as day, month, or year. |
| `time_source` | Where the time came from: source columns, fixed metadata, or missing. |
| `time_note` | Free-text note about the source time metadata. |
| `var_original` | Original variable name from the source dataset. |
| `value_original` | Raw observation value in the source unit. |
| `unit_original` | Unit used in the original source dataset. |
| `var_canonical` | Canonical variable name used for cross-dataset comparisons. |
| `unit_canonical` | Unit after conversion to the canonical unit. |
| `value_canonical` | Harmonised measurement value in the canonical unit. |
| `dataset` | Source dataset identifier from the YAML schema. |
| `value_VE_n` | Integer count of matched model values used for VE summaries; repeats count separately, not a count of field observations or distinct values. |

## Folder structure and path conventions

!!! note
    Run commands from the repository root. The workflow expects these folders to
    exist. The functions below do not create them.

<!-- markdownlint-disable MD013 -->

```text
ve_data_science/
├── data/derived/<module>/validation/sources/      # Step 1: one screening/schema YAML file per DOI
│   └── <doi>.yaml                                 # screening/schema YAML file
├── data/<primary or derived>/<module>/<author>_<year>/  # Step 2: source data, converted manually or preprocessed
│   └── <data sheet>.csv                           # source data file
├── data/derived/validation/                       # Step 5: VE-originated canonical variables with local compute functions
│   └── derived_variables.toml                     # derived-variable registry
├── data/derived/<module>/validation/database/     # Step 6: output Parquet dataset
│   └── <validation database>.parquet              # validation database
└── tools/R/R/
    ├── valdb.R                                    # aggregator and re-export module
    ├── valdb_screening.R                          # DOI and screening functions
    ├── valdb_build.R                              # database build and harmonization
    └── valdb_join_ve.R                            # VE output joining
```

<!-- markdownlint-enable MD013 -->

## How to load the key functions

These functions work with both `box::use()` and `source()`. The implementation
is split into three focused modules for maintainability; `valdb.R` aggregates
and re-exports them for backward compatibility.

With `box::use()`:

```r
box::use(tools/R/R/valdb)
```

With `source()`:

```r
source("tools/R/R/valdb.R")
```

After `box::use()`, call exported functions as `valdb$function_name()`.
After `source()`, call them as `function_name()`. If you call
`join_ve_outputs()` after `source()`, also source
`tools/R/R/get_ve_variables.R` so VE variable readers are available.

## 1) Data screening

[Back to workflow overview](#workflow-overview).

Use `screen_dataset()` to get DOI metadata and record whether a dataset should
proceed, be excluded, or be deferred.

```r
box::use(tools/R/R/valdb)

# setup path names
module_name <- "soil"
validation_root <- here::here(
  "data", "derived", module_name, "validation"
)
variables_derived <- here::here(
  "data", "derived", "validation", "derived_variables.toml"
)
sources_dir <- file.path(validation_root, "sources")
db_path <- file.path(validation_root, "database")

# run the screening function
valdb$screen_dataset(sources_dir = sources_dir)
```

The function asks for a DOI, a decision, a reason for the decision, and notes.
The available decisions are:

| Decision | Meaning |
| --- | --- |
| `proceed` | The source contains relevant validation data. |
| `exclude` | The source is unsuitable for the validation database. |
| `defer` | A decision requires more information or another opinion. |

Notes are required for `defer` decisions and when the selected reason is
`other`. DOI metadata must resolve through DOI content negotiation
(`rcrossref::cr_cn()`).

Each successful screening creates one file under `sources_dir`. The filename is
a stable ID automatically derived from the DOI, for example:

```text
doi-10-5281-zenodo-2024580.yaml
```

Existing DOI records are not overwritten. To change a screening decision,
delete the per-DOI YAML file. Then screen the dataset again.

## 2) Add a schema template for a `proceed` DOI record

[Back to workflow overview](#workflow-overview).

Use `add_schema()` only for a DOI record with
`screening.decision: proceed`.

`add_schema()` finds a screening record YAML file from
[Step 1](#1-data-screening) by DOI and adds one nested dataset template under
`datasets:`.

```r
valdb$add_schema(
  doi = "10.5281/zenodo.2024580",
  sources_dir = sources_dir
)
```

The DOI can use upper-case characters, a `doi:` prefix, or a DOI resolver URL.
The code normalises it before lookup. The record must already exist. The record
must have `screening.decision: proceed`. The record must not already contain a
schema. If these checks pass, the code adds the template. Then it opens only
that YAML file for manual editing.

The initial template always uses the nested `datasets` layout, even when the
DOI record currently contains only one dataset. If a DOI record covers more than
one dataset, add one nested entry under `datasets:` for each dataset and fill in
its schema fields separately. For example:

```yaml
datasets:
  - source_id: "author_year"
    data_file: "path/to/file_1.csv"
  - source_id: "author_year_2"
    data_file: "path/to/file_2.csv"
```

## 3) Download the dataset and convert it to CSV

[Back to workflow overview](#workflow-overview).

Download the dataset to `data/primary/<module>/<author>_<year>`. The soil
folder on this page is one example. `author_year` is the folder naming pattern.
If names conflict, use `author_year_2`. Continue in that pattern.

Use CSV files. If the published dataset uses another format, such as Excel or a
zip archive, convert the required data sheet to CSV. If the raw dataset needs
extra data wrangling, store the preprocessing script in
`analysis/<module>/validation/pre_processing/`. Write the processed CSV to
`data/derived/<module>/validation/datasets/<author>_<year>/`, for example
`analysis/soil/validation/pre_processing/nottingham_2021.R` writes to
`data/derived/soil/validation/datasets/nottingham_2021/`.

!!! tip
    Keep any location or coordinate files that come with the source dataset.
    For the default spatial workflow, export the source location table as
    `locations.csv` beside the measurement CSV.

## 4) Complete schema fields manually

[Back to workflow overview](#workflow-overview).

### How to edit the YAML file

1. Run `list_proceed_screening_records()` in the R console.
2. Copy the DOI from that list into `add_schema()`.
3. Open the YAML file in your IDE and edit it directly.

`add_schema()` adds a template to the screened record. It prints the full path
to the YAML file. Open that file directly in VS Code, Positron, vim, nano, or
your preferred IDE.

The template is an editable scaffold. It is not build-ready. Replace every
placeholder with values from the source dataset. Remove unused example entries.
Add one `variables` entry for each source column that you want to keep.

This step also controls later VE joins. For each entry under `variables`, check
`var_canonical`. If a source column maps to a standard VE canonical variable,
the join can use the existing VE variable metadata.

If a source column maps to a canonical variable that is available only through
local derived-variable support, the schema alone is not enough. You must add a
registry entry for that canonical variable in
[data/derived/validation/derived_variables.toml](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/data/derived/validation/derived_variables.toml).
You must also implement its reader in
[tools/R/R/get_ve_variables.R](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/tools/R/R/get_ve_variables.R).
See
[Step 5](#5-registry-for-ve-originated-canonical-variables-with-derived-computation).

For each dataset entry under `datasets:`, complete these **required** fields:

- `source_id` (for example, `dobert_2019`)
- `data_file` (path to the CSV file)
- `skip_rows` (use `0` when there are no non-data rows to skip)
- `variables` (original name, canonical name, original unit)
- `dedup_key`

These provenance fields are **optional**:

- `data_file_original` (path to the raw input file used to produce `data_file`)
- `preprocess_script` (path to the script that produced `data_file`)

When supplied, each must be a non-empty path to an existing file. The file
extension is not restricted. Valdb records these paths for provenance; but does
not execute the script. For example:

```yaml
data_file: data/derived/soil/example/processed.csv
data_file_original: data/primary/soil/example/raw.xlsx
preprocess_script: analysis/soil/example/preprocess.R
```

If no preprocessing was needed, omit these fields or leave them `null`.

`coordinates` and `temporal` are **optional blocks**. Use them when the dataset
includes spatial or temporal information that should be mapped into the
validation database. If you leave either block unused, remove the placeholder
entries rather than leaving partially completed values in place. If you omit the
`coordinates` or `temporal` blocks, the build still runs, but it warns and fills
the corresponding spatial or temporal fields in the output validation database
with `NA` values.

Example with one dataset, adapted from
`doi-10-5281-zenodo-2024580`:

```yaml
schema_version: 1
record_id: doi-10-5281-zenodo-2024580
doi: 10.5281/zenodo.2024580
screening:
  decision: proceed
  reason: relevant_validation_data
  notes: Contains soil nutrients, moisture, pH, bulk density etc.
  screened_at: "2026-08-14T02:33:27Z"
metadata:
  title: Landuse change and species invasion
  authors:
    - Döbert, Timm
    - Webber, Bruce L.
    - Sugau, John B.
    - Dickinson, Katherine J. M.
    - Didham, Raphael K.
  year: 2019
  publisher: Zenodo
  url: https://zenodo.org/record/2024580
  provider: doi_content_search
  retrieved_at: "2026-08-14T02:33:16Z"
datasets:
  - source_id: dobert_2019
    data_file: data/primary/soil/dobert_2019/DoebertTF_SAFE_PlotData.csv
    skip_rows: 9
    variables:
      soilN:
        var_canonical: total_soil_n_per_volume
        unit: mg cm^-3
        description: Total soil nitrogen content
      soilP:
        var_canonical: dissolved_phosphorus
        unit: ug cm^-3
        description: Plant available soil phosphorus content
    dedup_key: plot.code
    coordinates:
      from_file: data/primary/soil/dobert_2019/locations.csv
    temporal:
      format: "%d/%m/%Y"
      timezone: Asia/Kuching
      same_for_all_rows:
        start: 01/12/2011
        end: 31/03/2014
        precision: day
        note: Start and end dates specified in the Summary sheet of the original file.
```

`dedup_key` can be one source column name or several source column names. In
YAML, that means either one string such as `dedup_key: plot.code` or a list
such as:

```yaml
dedup_key:
  - site_id
  - sample_id
  - date
```

Together, those columns identify one observation. Use one column when one field
is already unique after import. Use several columns when uniqueness depends on a
combination such as site, sample, and date. The builder uses this key to check
for duplicate rows within a dataset.

To add another dataset from the same DOI, append another entry under
`datasets:` in the same YAML file. The build pipeline still uses one flat source
schema per dataset internally, keyed by unique `source_id`.

### Optional row-level filtering

Use `row_filter` to select and keep rows that meet your inclusion criteria.
The builder applies row filters before reading coordinates or times. Set it as
a YAML list of R expressions (quoted strings). Each expression must return TRUE
or FALSE for each row.

```yaml
row_filter:
  - "site == 'maliau_basin'"
  - "`NH4-N_KCl` >= 0"
  - "replicate != 'blank'"
  - "!is.na(value)"
```

How it works:

- `row_filter` is optional. If absent or null, no rows are filtered.
- Write each condition as you would inside `dplyr::filter()`, using column names
  from the source CSV (`data_file`), and enclose the whole condition in double
  quotes.
- All expressions are combined with AND.
- Column names with hyphens or special characters must be quoted with
  backticks inside the expression string, e.g., `` `NH4-N_KCl` ``.
- Rows with missing measurement values are removed later, after unit
  conversion.

The builder stops if an expression references a missing column or returns
non-logical values. Error messages name the source, the clause, and the problem.

### Assumptions and expectations

- Datasets and location files are CSV. The code uses `readr::read_csv()`.
- Known `var_canonical` names resolve against the canonical-variable metadata
  in `data_variables.toml` shipped with the VE installed by
  `uv sync --group dev` (the version locked in `uv.lock`, also used by
  `analysis/soil/validation/ve_run.sh`) and, when supplied, the local
  derived-variable registry in
  [data/derived/validation/derived_variables.toml](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/data/derived/validation/derived_variables.toml).
- Source and canonical units are interpreted and converted with the `units`
  package. Use unit strings that the `units` package can read. Malformed or
  dimensionally incompatible units are errors.
- Unknown canonical names produce a warning. Their observations and original
  units stay in the database. Canonical values and canonical units are missing.

### Spatial metadata

The builder fills coordinates in this order:

```mermaid
flowchart TD
  A[Need coordinates for a row] --> B{same_for_all_rows set?}
  B -- Yes --> C[Use blanket coordinates\ncoordinate_source: same_for_all_rows]
  B -- No --> D{latitude_column and\nlongitude_column set?}
  D -- Yes --> E[Read from data_file\ncoordinate_source: data_columns]
  D -- No --> F{locations file configured\nor locations.csv present?}
  F -- Yes --> G[Match rows and read coordinates\ncoordinate_source: locations_file]
  F -- No --> H{Gazetteer match available?}
  H -- Yes --> I[Use gazetteer centroid\ncoordinate_source: gazetteer_second_pass]
  H -- No --> J[Leave coordinates missing\ncoordinate_source: missing]
```

Each method sets `coordinate_source` to show which source the build used. Choose
only one of the following combination to use.

1. **Blanket coordinates** (`same_for_all_rows`): Use this method when one
   location applies to the whole dataset. Set both
   `same_for_all_rows.latitude` and `same_for_all_rows.longitude` to scalar
   values in WGS84 decimal degrees. If the dataset only gives a study area,
   set a bounding box instead with all four of `latitude_min`, `latitude_max`,
   `longitude_min`, and `longitude_max`. The box centre becomes `latitude` and
   `longitude` unless you also set them. Rows filled this way have
   `coordinate_source: same_for_all_rows`.

2. **Data-column coordinates** (`latitude_column`, `longitude_column`): Use this
   method when the source CSV contains latitude and longitude columns. Set both
   `latitude_column` and `longitude_column` to the original column names. The
   builder reads these columns directly from `data_file` and converts them to
   numeric WGS84 decimal degrees. Rows filled this way have
   `coordinate_source: data_columns`. Missing coordinate values are kept and
   marked as `missing`. If one or both coordinate columns are not configured,
   the builder falls back to the locations-file workflow.

3. **External locations file** (`from_file`, `match_data_column`,
   `match_location_column`, `latitude_column`, `longitude_column`): Use this
   method when coordinates are stored in a separate file. By default, the
   builder looks for `locations.csv` beside `data_file`. To use another file,
   set `from_file`. Match the data with `match_data_column` from `data_file`
   and `match_location_column` from the locations file. Read latitude and
   longitude from `latitude_column` and `longitude_column` in the locations
   file. The default names are `Latitude` and `Longitude`. A multi-column
   `dedup_key` requires an explicit `match_data_column`. Rows filled this way
   have `coordinate_source: locations_file`.

4. **Gazetteer second pass**: If rows still lack coordinates after the other
   methods, the builder matches the location key against
   `data/primary/site/gazetteer.geojson`. It fills missing coordinates from the
   centroid values (`centroid_x`, `centroid_y`). Rows filled this way have
   `coordinate_source: gazetteer_second_pass`.

!!! important
    All coordinate values must be WGS84 decimal degrees.

The builder does not accept invalid coordinates. Non-numeric or out-of-range
values stop the build. Rows with missing coordinates have
`coordinate_source: missing`.

### Temporal metadata

Temporal metadata can come from one `date_column`, from paired `start_column`
and `end_column` values, or from `same_for_all_rows.start` and
`same_for_all_rows.end`. Columns used for time metadata must also be kept by
`dedup_key` or `variables`. Optional `format`, `timezone`, and `precision`
settings control parsing. Supported precision values are `second`, `day`,
`month`, and `year`. Times are stored in UTC as half-open intervals
`[time_start, time_end)`. Source end values use the last inclusive precision
unit. The optional blanket `note` is stored in `time_note`.

A blanket `start` requires an explicit `same_for_all_rows.end`. Use `end: open`
for an intentionally unbounded interval; the stored `time_end` is then missing.
Paired `start_column` and `end_column` values must both be present in every
retained row. If either is missing, the build stops and reports the source ID
and the affected row numbers after any `row_filter` is applied. For
`date_column` observations, the builder still derives the end from `precision`.

#### Example: Coordinates from data columns

```yaml
coordinates:
  latitude_column: Latitude
  longitude_column: Longitude
```

The builder reads `Latitude` and `Longitude` directly from the source CSV
(`data_file`). It converts them to numeric WGS84 values.

#### Example: Blanket coordinates

```yaml
coordinates:
  same_for_all_rows:
    latitude: 4.3975
    longitude: 117.3659
```

All rows receive this single coordinate pair. The location is constant across
the dataset.

#### Example: Blanket bounding box

```yaml
coordinates:
  same_for_all_rows:
    latitude_min: 4.70
    latitude_max: 4.78
    longitude_min: 116.90
    longitude_max: 117.00
```

All rows receive this bounding box. Use it when a source names a study area
but gives no point coordinates. `join_ve_outputs()` then aggregates over every
VE cell that overlaps the box. Only rectangles are supported; polygons are not
supported yet.

#### Example: External locations file (default)

```yaml
coordinates:
  match_data_column: plot.code
  match_location_column: Location name
  latitude_column: Latitude
  longitude_column: Longitude
```

The builder looks for `locations.csv` beside `data_file`. It matches
`plot.code` from the data against `Location name` in the locations file. It
reads coordinates from the `Latitude` and `Longitude` columns in the locations
file. If the locations file has missing coordinates for some matches, those rows
are kept and marked as `missing`.

#### Example: External locations file (custom path)

```yaml
coordinates:
  from_file: data/primary/soil/dobert_2019/sites.csv
  match_data_column: plot.code
  match_location_column: site_id
  latitude_column: lat
  longitude_column: lon
```

The builder reads coordinates from the specified `from_file` path. It matches
column names as configured. If the locations file contains duplicated keys, the
build aborts. It does not inflate the number of observations.

For example:

```yaml
temporal:
  timezone: Asia/Kuching
  same_for_all_rows:
    start: 2011-01-01
    end: 2014-12-31
    precision: day
    note: Sampling period reported by the source
```

!!! note
    Use either per-row settings or `same_for_all_rows` in one temporal block.
    Do not mix them.

Remove unused inner entries when the schema is complete.

## 5) Registry for VE-originated canonical variables with derived computation

[Back to workflow overview](#workflow-overview).

`join_ve_outputs()` depends on
[tools/R/R/get_ve_variables.R](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/tools/R/R/get_ve_variables.R).
That file
provides `get_data_variables()` and `get_derived_variables()`. The second
function reads the VE configuration TOML file, computes VE-originated canonical
variables that are not stored directly in VE outputs, and returns them in the
same named-list shape as the direct VE variables.

The dependency chain is:

```mermaid
flowchart LR
  A[join_ve_outputs] --> B[get_ve_variables.R]
  B --> C[get_derived_variables]
  C --> D[data/derived/validation/derived_variables.toml]
  D --> E[Local registry of canonical names and compute functions]
  C --> F[Computed canonical-variable arrays]
  F --> A
```

The shared TOML file is the local registry for VE-originated canonical variables
that are computed from VE outputs rather than stored directly in them. Each
entry links one canonical variable name to the R function that computes it. If
you wrote a Python function, you still need an R wrapper via `reticulate()`.
When `join_ve_outputs()` sees one of those names, it can request the computed
canonical value instead of only looking for a variable stored directly in the VE
output files.

The current file lives at
[data/derived/validation/derived_variables.toml](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/data/derived/validation/derived_variables.toml).
Its entries follow this shape:

```toml
[[variable]]
name = "total_soil_n_per_volume"
description = "Total soil nitrogen per volume"
unit = "kg{N} m^-3"
function = "get_total_soil_n_per_volume"
```

For example, suppose you want to add a new VE-originated canonical variable
named `herbivore_density`. Its VE value must be derived from other VE outputs.
The end-to-end change looks like this:

1. Add a new `[[variable]]` block to
   [data/derived/validation/derived_variables.toml](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/data/derived/validation/derived_variables.toml):

   ```toml
   [[variable]]
   name = "herbivore_density"
   description = "Density of herbivore function group"
   unit = "km^-1"
   function = "get_herbivore_density"
   ```

2. Define the `get_herbivore_density()` R function in
   [tools/R/R/get_ve_variables.R](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/tools/R/R/get_ve_variables.R).
   The function
   must read the raw VE inputs it needs, compute the output in the right object
   class (for example, array or data frame), and return it with the expected VE
   dimensions.

!!! important
    Use the exact same `name` in both places: in the `name = ...` entry in
    [data/derived/validation/derived_variables.toml](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/data/derived/validation/derived_variables.toml)
    and in the `var_canonical: ...` entry in the schema in
    [Step 4](#4-complete-schema-fields-manually).

Update [Step 4](#4-complete-schema-fields-manually) when the new canonical
variable must be named in validation schemas. Update
[Step 7](#7-combine-the-validation-database-with-ve-outputs) when that canonical
variable must be computed from VE output files during scenario joins. In
practice, `join_ve_outputs()` uses the TOML registry and the R helper in
`get_ve_variables.R`. The build step uses the derived-variable table only to
recognise and validate canonical names.

## 6) Build the validation database

[Back to workflow overview](#workflow-overview).

After registering any VE-originated canonical variables, run:

```r
valdb$build_validation_database(
  variables_derived = variables_derived,
  sources_dir = sources_dir,
  db_path = db_path
)
```

This builds the validation database from the completed schemas in `sources_dir`
and writes one Parquet file per completed dataset entry to `db_path`.

!!! warning
    `db_path` is a local output directory, not a Git-tracked location in this
    repository. Parquet outputs are ignored by Git, so save them in your local
    repo working copy and, when you need to share or publish them, upload them
    via Globus rather than committing them to the repository.

What the above code does:

- Loads canonical variable metadata from the VE installed in the uv `dev`
  group and reports its version. Update it with
  `uv lock --upgrade-package virtual-ecosystem` then `uv sync --group dev`.
- Combines it with local metadata for VE-originated canonical variables that
  use a derived computation path when that table is supplied.
- Converts known variables between compatible units with `units`.
- Reads per-DOI records from `sources_dir` in sorted filename order.
- Flattens each record to one build source per dataset entry under `datasets`.
- Ignores screening-only records.
- Warns about dataset entries that still contain mandatory placeholders, then
  skips them.
- Applies optional dataset-level `row_filter` clauses with AND semantics before
  attaching coordinates and temporal metadata.
- Requires every schema record to retain a `proceed` screening decision.
- Writes Parquet output to `db_path`. The whole dataset is staged and then
  replaced, so removed or renamed datasets leave no stale partitions. The
  builder refuses to replace a `db_path` that contains anything other than
  `dataset=<name>/*.parquet` partitions.

!!! note
    A `proceed` decision alone does not make a record build-ready. The builder
    uses only completed dataset entries.

If no completed dataset schemas remain after screening-only and draft entries
are excluded, the build stops.

## 7) Combine the validation database with VE outputs

[Back to workflow overview](#workflow-overview).

Use
[analysis/soil/validation/build_soil_validation_database.R](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/build_soil_validation_database.R)
as a reference workflow.

`join_ve_outputs()` takes the validation database and VE scenario outputs from a
Zarr store. It joins the spatiotemporally aggregated VE outputs to each row. It
reads VE variables that are stored directly in the outputs and VE-originated
canonical variables that are computed from those outputs. It classifies each
observation by spatial and temporal overlap with the scenario bounds. It adds
the lower quantile `value_VE_q05`, median `value_VE_q50`, upper quantile
`value_VE_q95`, mean `value_VE_mean`, and weighted median
`value_VE_med_neg1`. It also adds integer `value_VE_n`, the count of matched
model values used for those summaries; repeated values count separately. It is
not a count of field observations, distinct values, or independent samples.
This count can be positive when the weighted median is unavailable, and is zero
when no values are available for the summaries. The weighted median is intended
for absolute percentage error scoring. It is `NA` when matched values are
non-positive or their weights do not have a finite, nonzero total. A warning
reports the number of affected matched rows.

The current implementation supports:

- full spatial and temporal matching (`spatial_within_temporal_within`)
- matching of bounding boxes that partly overlap the scenario
  (`spatial_partial_temporal_within`), using only the overlapping cells
- temporal-only matching for observations outside VE spatial bounds
  (`spatial_outside_temporal_within`)

Spatial matching treats every observation as a bounding box. A point is a box
of zero width, so it matches the cell that contains it. A larger box matches
every VE cell that it overlaps. Databases built before bounding boxes existed
are read as points.

Observations with missing spatial coordinates are classified as
`spatial_missing` and receive `NA` quantiles with a warning; they are not
treated as observations outside the scenario.

Other spatiotemporal classes return `NA` quantiles with a warning.

## 8) Weigh validation observations

[Back to workflow overview](#workflow-overview).

Weights show how well each validation observation represents the environment of
the `maliau_2` simulation grid. Each location-date window gets a weight between
0 and 1. Observations inside the grid get a weight of 1. Outside the grid, a
lower weight means a less similar environment.

!!! note
    The weighting workflow is a prototype for the soil module. Spatial-distance
    decay and land-use penalties are not yet applied (issues #816 and #853).

### Weighting pipeline

<!-- markdownlint-disable MD013 -->

```mermaid
flowchart TD
  A["profile_maliau_2.R<br/>Profile each maliau_2 grid cell"] --> D
  B["build_soil_validation_database.R<br/>Validation database joined to VE outputs"] --> C["profile_validation_database.R<br/>Profile each validation location-date window"]
  C --> D["weigh_validation_database.R<br/>Calculate weights and join them to the database"]
  B --> D
  D --> E["database_combined_weighted"]
```

| Order | Script | Main output |
| --- | --- | --- |
| 1 | [`analysis/site/profile_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/site/profile_maliau_2.R) | `data/derived/validation/maliau_portfolio.csv` |
| 2 | [`analysis/soil/validation/build_soil_validation_database.R`](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/build_soil_validation_database.R) | `data/derived/soil/validation/database_combined/` |
| 3 | [`analysis/soil/validation/profile_validation_database.R`](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/profile_validation_database.R) | `data/derived/soil/validation/soil_validation_portfolio.csv` |
| 4 | [`analysis/soil/validation/weigh_validation_database.R`](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/weigh_validation_database.R) | `data/derived/soil/validation/database_combined_weighted/` |

<!-- markdownlint-enable MD013 -->

Steps 1 and 2 are independent. Run each script from the repository root:

```bash
Rscript analysis/site/profile_maliau_2.R
Rscript analysis/soil/validation/build_soil_validation_database.R
Rscript analysis/soil/validation/profile_validation_database.R
Rscript analysis/soil/validation/weigh_validation_database.R
```

### Profile the environment

Both profiling scripts source
[`tools/R/R/validation_weight.R`](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/tools/R/R/validation_weight.R).
Its main function, `profile_validation_environment()`, does these steps:

- Accepts polygons, points, or longitude and latitude vectors in EPSG:4326.
- Buffers points by `point_radius_m` (default 5 m), because
  `mapme.biodiversity` accepts only polygons. The buffer is an extraction
  adapter, not a sampling footprint.
- Downloads and summarises remote-sensing resources with `mapme.biodiversity`.
  It caches the resources in `mapme.outdir` (`data/primary/validation`).
- Restricts temporal indicators to each observation window
  `[time_start, time_end)` in `time_zone`. Profiles without a window use the
  years 2010–2020.
- With `grid_rasters` from `read_validation_profile_grids()`, profiles features
  that share the same raster cells and time periods only once.
- With `soilgrids_path` from `prepare_local_validation_soilgrids()`, extracts
  SoilGrids values from a local crop instead of the global VRT. The first crop
  is slow; later runs reuse it.

The scripts then use `mapme.biodiversity::portfolio_long()` to flatten the
profiles to a long CSV, and `mapme.biodiversity::write_portfolio()` to save a
GeoPackage.

`profile_maliau_2.R` treats each 100 m grid cell as one profile. This keeps
the spatial combinations of covariates within the grid.

`profile_validation_database.R` keeps only observations whose window lies inside
the `maliau_2` simulation period. It then profiles each unique combination of
`longitude`, `latitude`, `time_start`, and `time_end`. With a full cache, 854
observations need 616 extraction requests and take about 17 minutes.

### Covariates and regional bounds

Gower distance divides each covariate difference by the covariate range.
The weighting helpers in `tools/R/R/validation_weight.R` use the fixed
`regional_validation_profile_bounds` as this range. Profile values outside
these bounds are clamped to the nearest bound, with a message naming the
affected covariates.

<!-- markdownlint-disable MD013 -->

| Covariate | Unit | Regional bounds |
| --- | --- | --- |
| `elevation_mean` | m | 0 to 1500 |
| `humanfootprint_mean` | index | 0 to 30 |
| `worldclim_prec_mean` | mm month⁻¹ | 50 to 560 |
| `soc_0_5cm_mean_mean` | g kg⁻¹ | 50 to 200 |

<!-- markdownlint-enable MD013 -->

All covariates have equal weight in `validation_covariate_weights`. Change
these values to give more weight to a covariate or group of covariates.

!!! warning
    This weighting method is experimental. Weights are not applied to reported
    scores until grouping, combination and low-total-weight rules are agreed
    (see `reports/validation_weights_safe.md`, #816 and #883). The choice of
    bounds is also still open for discussion (#816).

### Calculate the weights

1. Average each covariate over time within each profile.
2. Calculate the Gower distance from each validation profile to every Maliau
   grid cell with `proxy::dist(method = "Gower")`.
3. Average these distances over all grid cells to get `mean_distance`.
4. Check whether the observation lies inside the `maliau_2` bounding box from
   `maliau_grid_definition.toml` (`inside_grid`).
5. Calculate the final weight.

```text
gower_distance = sum_k(w_k * |x_k - y_k| / range_k) / sum_k(w_k)
mean_distance  = mean of gower_distance over all maliau_2 grid cells
weight         = 1                    if inside_grid
               = 1 - mean_distance    otherwise
```

Here, `x_k` and `y_k` are the values of covariate `k` for the validation profile
and the grid cell. `w_k` is the covariate weight and `range_k` is the width of
the regional bounds.

### Checks

The script stops with an error when:

- the bounds are not finite lower < upper pairs or do not match the covariate
  weights
- a Maliau grid cell has a mean distance to the grid outside `[0, 1]`
- a weight is missing or outside `[0, 1]`

Rows in `database_combined` whose observation window is not fully inside the
simulation window are kept, not dropped. `profile_validation_database.R`
prints per-dataset counts of `inside`, `partial`, `outside` and `missing`
windows and profiles only `inside` rows. The weighting script then warns,
lists unweighted rows per dataset and writes them with `weighted = FALSE` and
`weight = NA`. Exclude these rows before scoring.

### Outputs

<!-- markdownlint-disable MD013 -->

| Output | Content |
| --- | --- |
| `data/derived/soil/validation/soil_validation_weights.csv` | One row per location-date window with `mean_distance`, `inside_grid`, and `weight` |
| `data/derived/soil/validation/database_combined_weighted/` | `database_combined` with the three weight columns, as Parquet partitioned by `dataset` |

<!-- markdownlint-enable MD013 -->

!!! warning
    These outputs are ignored by Git. Upload them via Globus when you need to
    share them.

## Notes for users

- Keep schema edits small.
- Commit frequently.
- Prefer explicit relative paths from the repository root.
