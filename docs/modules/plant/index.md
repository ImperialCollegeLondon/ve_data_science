# Plants

<!-- markdownlint-disable MD046 -->
<!-- The admonition syntax within mkdocs confuses markdownlint, because it thinks the
indented content of the admonition is code. -->

<!--
HOW TO FILL IN THIS PAGE

This page was created from templates/docs/module_landing_template.md. Replace
every [bracketed] placeholder, and delete these comments as you fill each section in.
When the page is complete, delete the "Draft" note at the top of the page.

The purpose of your module landing page is to create a "site map" for your
documentation, scripts and notebooks. It explains how everything fits together and
links to the files that hold the details. The scripts and notebooks themselves
describe how they work internally, in their metadata headers and comments, so this
page only needs a brief description of each file and how it is used. Each section
below has a table where you can provide a link and brief description of these files.

The page has six sections:

1. Module overview: the general approach of the module, with links to the VE docs.
2. Input data: formats, special considerations, the pipeline and the files that
   prepare the inputs.
3. Output data: the outputs you work with and the files that process them.
4. Calibration: the files and tools used to calibrate the module.
5. Validation: the files and tools used to validate the module.
6. Other: any testing or tools that do not fit the sections above.

Not needed:

1. Information on the sites or site-specific considerations. Please leave this for
   the Study sites page (docs/background/study_sites.md).
2. Any substantial repeats of the VE docs. Just include a link.
3. Detailed information about your methods. Please put this in your script and
   notebook comments, and link to the files from here.

If a section does not apply to your module yet, keep the heading and write one line
saying so, for example "No calibration has been done for this module yet."

FILE TABLES

Sections 2 to 6 each list files in a table. For each file, give:

- File: the path, linked to the file on GitHub. Link to a folder if several files
  do one job together.
- What it does: one sentence on its purpose.
- How it is used: when it is run and how it connects to other files. Say if it is
  part of a pipeline or used together with another file, for example "Run after
  model_safe.R; its output is read by input_data_maliau_2.R", or "Sourced by all
  scripts in this folder". Name any shared function from tools/ that it relies on.

List the files in the order they are run.
-->

## Module overview

<!--
Give a short overview of how this repository has interpreted and worked with the VE
for your module. Key questions can include:

- Which VE models does this module cover (for example soil and litter)?
- What is the general approach of the module?
- What is the current state of the work, and what is planned?

The links to the VE theory and implementation pages for this module are already
listed below. Link to them rather than explaining the model.
-->

This repository parameterises the Virtual Ecosystem plants module by building a
reusable input-data library and generating scenario-specific plant inputs from primary
data. It also provides workflows for exploring model outputs and validating model
predictions against observed plant data.

For more info on how the plants model itself works, see the VE documentation:

* [Plant theory](https://virtual-ecosystem.readthedocs.io/en/latest/virtual_ecosystem/theory/plants/plant_theory.html)
* [Plants model implementation](https://virtual-ecosystem.readthedocs.io/en/latest/virtual_ecosystem/implementation/plants_implementation.html)

To build the plant input-data library, run `master_data_library.R`. It runs the
individual data-generation scripts in `analysis/plant/input_data/data_library/`,
which require primary plant data available on Globus at `data/primary/plant/`.

The library contains CSV files used to create scenario-specific inputs. Run
`master_scenarios.R` to generate the plant CSV and NetCDF files required for a
scenario simulation. Each script documents its own steps and logic, and the master
scripts generate YAML summaries of the library and scenario workflows.

After a simulation has run, use the exploration scripts for an initial review of its
output data.

The plant validation workflow is orchestrated by `master_all_validation.R`, which
runs these steps in order:

* Process observed validation data with `master_observed_data_processing.R`.
* Process predicted VE outputs with `master_predicted_outputs_processing.R`.
* Refresh observed-to-predicted variable mappings with `master_variable_mapping.R`.
* Regenerate comparison CSV files with `master_comparisons.R`.
* Update the plant validation tracker with `master_validation_tracker.R`.

After the comparison CSVs have been regenerated, run
`observed_predicted_summary_maliau_2.R` to refresh the observed-versus-predicted
summary plot. This script is run separately from `master_all_validation.R`.

## Input data

<!--
Give a brief overview of the input data formats (link to the VE docs where
appropriate) and any special considerations about source or format. For example: is
the data spatially explicit? Continuous or categorical? Gridded or per plot?

Then give an overview of your pipeline. A figure is a good option: the flowchart
below renders as a diagram on the website. Edit the boxes to match your files, or
delete it if a figure does not help.
-->

The plant inputs combine tabular census and trait observations with LiDAR-derived
spatial data. Primary inputs include SAFE Project tree-census, trait, carbon-balance
and subcanopy data, plus Maliau LiDAR rasters under `data/primary/plant/`. The workflow
first creates a reusable plant data library, then uses that library with the Maliau grid
definition and LiDAR data to generate scenario-specific VE plant inputs. For details on
the processing steps and logic, see the [plant data-library page](data_library.md) and
the [Maliau plant scenarios page](scenarios.md). Each page links to its generated YAML
summary for script run order, inputs, outputs and assumptions.

Thick arrows show the order in which a master script runs its child scripts. Thin
arrows show data flow between scripts and folders.

```mermaid
flowchart TD
  A["Primary plant data<br/>data/primary/plant/"]
  M1["master_data_library.R"]
  M2["master_scenarios.R"]
  Meta["Master metadata catalogues<br/>analysis/plant/input_data/metadata/"]

  subgraph Library["Plant data library"]
    C1["1. pfts_maliau.R"] ==> C2["2. t_model_maliau.R"]
    C2 ==> C3["3. pfts_maximum_height_maliau.R"]
    C3 ==> C4["4. stoichiometry_maliau.R"]
    C4 ==> C5["5. subcanopy_maliau.R"]
    C5 ==> C6["6. reproduction_maliau.R"]
    C6 ==> C7["7. pft_cohort_data_maliau.R"]

    C1 --> C3
    C1 --> C4
    C2 --> C7
    C3 --> C7
  end

  M1 ==> C1
  A --> C1
  A --> C2
  A --> C3
  A --> C4
  A --> C5
  A --> C6
  A --> C7

  C1 --> D["Plant data-library outputs<br/>data/derived/plant/input_data/data_library/"]
  C2 --> D
  C3 --> D
  C4 --> D
  C5 --> D
  C6 --> D
  C7 --> D
  M1 --> Meta

  subgraph Scenarios["Maliau 2 plant scenarios"]
    H1["1. plant_cohort_data_maliau_2.R"] ==> H2["2. plant_input_data_maliau_2.R"]
    H2 ==> H3["3. plant_pft_definitions_maliau_2.R"]
    H3 ==> H4["4. plant_constants_maliau_2.R"]
  end

  F["Maliau grid definition<br/>data/derived/site/maliau/"]
  G["Plant LiDAR rasters<br/>data/primary/plant/lidar/"]
  I["Maliau 2 scenario inputs<br/>data/scenarios/maliau/maliau_2/data/main/"]

  M2 ==> H1
  F --> H1
  F --> H2
  G --> H1
  G --> H2
  D --> H1
  D --> H2
  D --> H3
  D --> H4

  H1 --> I
  I -- "1 cm cohort CSV" --> H2
  H2 --> I
  H3 --> I
  H4 --> I
  M2 --> Meta
```

### Data library scripts

| File | What it does | How it is used |
| --- | --- | --- |
| [`master_data_library.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/master_data_library.R) | Runs the PFT, trait, stoichiometry, subcanopy and cohort scripts in dependency order and generates the combined data-library metadata catalogue. | Run from this directory to regenerate all plant data-library CSV files and metadata. Update an individual script directly for a single output. |
| [`pfts_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/pfts_maliau.R) | Assigns PFTs to SAFE census taxa using genus-level rules followed by species-level literature classifications. | Run directly or through `master_data_library.R`; the taxa-PFT lookup supplies downstream T-model and cohort workflows. |
| [`t_model_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/t_model_maliau.R) | Builds PFT-level T-model, trait-derived and literature-based parameters for the plant module. | Run after `pfts_maliau.R` to generate `t_model_maliau.csv` for maximum-height and scenario workflows. |
| [`pfts_maximum_height_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/pfts_maximum_height_maliau.R) | Completes the taxon-PFT lookup by assigning unclassified taxa from species or genus maximum height. | Run after `pfts_maliau.R` and `t_model_maliau.R`; its output supplies PFT assignments and maximum heights to cohort workflows. |
| [`stoichiometry_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/stoichiometry_maliau.R) | Builds PFT-level C:N, C:P and lignin values for stem, foliage, reproductive and fine-root biomass pools. | Run after `pfts_maliau.R` to generate `stoichiometry_maliau.csv`; use literature proxies where PFT-specific observations are unavailable. |
| [`subcanopy_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/subcanopy_maliau.R) | Builds subcanopy vegetation and seedbank constants and plot-level carbon masses. | Run after `stoichiometry_maliau.R`; use the constants for Maliau scenario configuration and the plot data for spatial prediction. |
| [`reproduction_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/reproduction_maliau.R) | Records alternative reproductive-to-leaf and propagule/non-propagule allocation estimates. | Run directly or through `master_data_library.R`; downstream workflows select an approach using the variable, approach and source fields. |
| [`pft_cohort_data_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/data_library/pft_cohort_data_maliau.R) | Creates plot-level and regional mean PFT cohort distributions from 2011 OG1-OG3 census records. | Run after PFT and height classification; outputs feed `plant_cohort_data_maliau_2.R`. |

### Scenario scripts

| File | What it does | How it is used |
| --- | --- | --- |
| [`master_scenarios.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/scenarios/master_scenarios.R) | Runs the Maliau scenario cohort, initial-state, PFT-definition and constants scripts in order and generates a combined metadata catalogue. | Run from this directory to regenerate the Maliau 2 plant scenario inputs and metadata. Individual scripts may be run directly for one output. |
| [`plant_cohort_data_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/scenarios/plant_cohort_data_maliau_2.R) | Predicts basal area from field plots and LiDAR canopy height, then produces PFT/DBH cohort distributions across the Maliau 2 grid. | Run first by `master_scenarios.R`; its 10 cm and 1 cm CSV outputs feed scenario initialisation. |
| [`plant_input_data_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/scenarios/plant_input_data_maliau_2.R) | Builds the Maliau 2 NetCDF initial-state file for propagules, subcanopy vegetation and subcanopy seedbank carbon. | Run after cohort generation; propagules use PFT by x by y dimensions, while subcanopy variables use element by x by y dimensions. |
| [`plant_pft_definitions_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/scenarios/plant_pft_definitions_maliau_2.R) | Combines T-model, stoichiometry and reproductive allocation values into the Maliau 2 PFT definition table. | Run after the data-library outputs are generated; writes `plant_pft_definitions_maliau_2.csv`. |
| [`plant_constants_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/input_data/scenarios/plant_constants_maliau_2.R) | Builds the single-row Maliau 2 plant constants table from subcanopy, T-model and stoichiometry values. | Run after the data-library outputs are generated; writes `plant_constants_maliau_2.csv`. |

## Output data

<!--
Give a brief description of the module outputs you work with and any special
considerations, such as variables that must be converted or aggregated before they
can be compared with observations. Then list the notebooks and scripts that process
the outputs.
-->

Output formats depend on the simulation configuration. The Maliau 2 workflows
currently use `model_data.nc` for gridded model outputs and
`plants_cohort_data.csv` for cohort-level data. Validation processing consumes
these files to create the standardised comparison datasets described below.

The exploration script reads the NetCDF `outputs` group, reports available
variables, units and dimensions, and identifies the plant variables exposed by
the installed Virtual Ecosystem package. It also writes time-series plots to a
PDF beside the NetCDF file.

| File | What it does | How it is used |
| --- | --- | --- |
| [`explore_plant_outputs_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/exploration/explore_plant_outputs_maliau_2.R) | Inspects NetCDF output variables, units and dimensions, identifies plant variables, and creates per-cell time-series plots. | Run after a simulation from this script's directory. It reads `model_data.nc` and `plants_cohort_data.csv`, requires the repository `.venv` with xarray and Virtual Ecosystem available through reticulate, and writes `ve_output_figures.pdf` beside the NetCDF file. Update the input paths for another simulation. |

## Calibration

<!--
Give a short overview of any calibration or sensitivity analysis for this module,
then list the notebooks, tools and other documentation used.
-->

No plant calibration scripts are currently added to this repository.

## Validation

Plant validation compares observed Maliau field data with processed outputs from
Maliau 2 VE simulations. `master_all_validation.R` processes both data sources,
catalogues variable mappings, creates comparison CSV files and regenerates the
plant validation tracker. It does not run the summary-plot script; run the raw-
value summary separately after comparison CSVs are available. For details on
the processing steps and logic, see the [observed_data_processing page](observed_data_processing.md),
[predicted_outputs_processing page](predicted_outputs_processing.md),
[variable mapping page](variable_mapping.md), and
[comparisons page](comparisons.md). Each page links to its generated YAML
catalogue for script order, inputs, outputs and assumptions.

Thick arrows show the order in which `master_all_validation.R` runs the master
scripts. Thin arrows show data flow. Dotted arrows show steps that are run
separately or links that are not regenerated by the workflow.

```mermaid
flowchart TD
  A["master_all_validation.R"] ==> B["1. master_observed_data_processing.R"]
  B ==> C["2. master_predicted_outputs_processing.R"]
  C ==> D["3. master_variable_mapping.R"]
  D ==> E["4. master_comparisons.R"]
  E ==> F["5. master_validation_tracker.R"]
  E -.-> G["observed_predicted_summary_maliau_2.R<br/>(run separately)"]

  P["Observed primary data<br/>data/primary/plant/ and data/primary/site/"] --> B
  Lib["Plant data library<br/>data/derived/plant/input_data/data_library/"] --> B
  S["Maliau grid definition<br/>data/derived/site/maliau/"] --> B
  S --> C
  S --> E
  O["Maliau 2 simulation outputs<br/>data/scenarios/maliau/maliau_2/out/"] --> C

  B --> H["data/derived/plant/output_data/validation/observed_data_processing/"]
  H --> C
  H --> E
  C --> I["data/derived/plant/output_data/validation/predicted_outputs_processing/"]
  I --> E

J["Variable mapping YAML configs<br/>
    analysis/plant/output_data/validation/variable_mapping/"] --> D
  J --> E

  B --> N["Master metadata catalogues<br/>analysis/plant/output_data/validation/metadata/"]
  C --> N
  D --> N
  E --> N
  N -- "observed measurement periods" --> C
  N -- "observed measurement periods" --> E

  E --> K["data/derived/plant/output_data/validation/comparisons/"]
  K --> F
  K --> G
  F --> L["docs/plant_validation_tracker.md"]
  G --> M["analysis/plant/output_data/validation/metadata/observed_predicted_summary/"]
  M -. "embedded PNG, not regenerated by tracker" .-> L
```

### Validation workflow masters

| File | What it does | How it is used |
| --- | --- | --- |
| [`master_all_validation.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/master_all_validation.R) | Runs the individual validation master scripts in order and synchronises the full validation workflow. | Run this script to regenerate the complete plant validation pipeline. It assumes the working directory is the location of this script. |
| [`master_observed_data_processing.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/master_observed_data_processing.R) | Runs the observed-validation data scripts and generates a metadata catalogue. | Run it to regenerate all plant validation data files; an individual script can be run directly. |
| [`master_predicted_outputs_processing.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/master_predicted_outputs_processing.R) | Runs the scenario output-processing scripts and generates a metadata catalogue. | Run it to regenerate standardised plant validation scenario outputs and the catalogue. It does not perform observational comparisons. |
| [`master_variable_mapping.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/master_variable_mapping.R) | Catalogues the files that link observational variables with model-predicted variables. | Run it to regenerate the consolidated variable-mapping metadata. |
| [`master_comparisons.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/master_comparisons.R) | Runs the validation comparison scripts and generates a metadata catalogue. | Run it to regenerate comparison CSV files and metadata. Diagnostic figures are suppressed when child scripts run through this master. |
| [`master_validation_tracker.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/metadata/master_validation_tracker.R) | Generates the Markdown tracking table for completed validation comparisons. | Run it to read the comparison CSV files and regenerate `docs/plant_validation_tracker.md`. |

### Observed data processing scripts

| File | What it does | How it is used |
| --- | --- | --- |
| [`carbon_balance_components_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/carbon_balance_components_maliau.R) | Processes observed carbon balance component data. | Run as part of `master_observed_data_processing.R` or directly. |
| [`tree_standing_carbon_mass_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/tree_standing_carbon_mass_maliau.R) | Processes observed standing tree carbon mass data. | Run as part of `master_observed_data_processing.R` or directly. |
| [`total_tree_standing_carbon_mass_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/total_tree_standing_carbon_mass_maliau.R) | Processes observed total tree standing carbon mass data. | Run as part of `master_observed_data_processing.R` or directly. |
| [`dbh_growth_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/dbh_growth_maliau.R) | Processes observed DBH growth data. | Run as part of `master_observed_data_processing.R` or directly. |
| [`mortality_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/mortality_maliau.R) | Processes observed tree mortality data. | Run as part of `master_observed_data_processing.R` or directly. |
| [`recruitment_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/recruitment_maliau.R) | Processes observed tree recruitment data. | Run as part of `master_observed_data_processing.R` or directly. |
| [`leaf_area_index_maliau.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/observed_data_processing/leaf_area_index_maliau.R) | Processes observed leaf area index data. | Run as part of `master_observed_data_processing.R` or directly. |

### Predicted output processing scripts

| File | What it does | How it is used |
| --- | --- | --- |
| [`gpp_and_npp_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/gpp_and_npp_maliau_2.R) | Processes predicted GPP and NPP variables. | Run by `master_predicted_outputs_processing.R`. |
| [`realised_tissue_productivity_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/realised_tissue_productivity_maliau_2.R) | Processes predicted realised tissue productivity variables. | Run by `master_predicted_outputs_processing.R`. |
| [`reproductive_turnover_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/reproductive_turnover_maliau_2.R) | Processes predicted reproductive turnover variables. | Run by `master_predicted_outputs_processing.R`. |
| [`respiration_and_turnover_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/respiration_and_turnover_maliau_2.R) | Processes predicted respiration and turnover variables. | Run by `master_predicted_outputs_processing.R`. |
| [`tree_standing_carbon_mass_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/tree_standing_carbon_mass_maliau_2.R) | Processes predicted standing carbon mass for initial cohorts. | Run by `master_predicted_outputs_processing.R`. |
| [`total_tree_standing_carbon_mass_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/total_tree_standing_carbon_mass_maliau_2.R) | Processes predicted standing carbon mass for the total tree population. | Run by `master_predicted_outputs_processing.R`. |
| [`symbiote_allocation_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/symbiote_allocation_maliau_2.R) | Processes predicted symbiote allocation variables. | Run by `master_predicted_outputs_processing.R`. |
| [`dbh_growth_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/dbh_growth_maliau_2.R) | Processes predicted DBH growth variables. | Run by `master_predicted_outputs_processing.R`. |
| [`mortality_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/mortality_maliau_2.R) | Processes predicted tree mortality variables. | Run by `master_predicted_outputs_processing.R`. |
| [`recruitment_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/recruitment_maliau_2.R) | Processes predicted tree recruitment variables. | Run by `master_predicted_outputs_processing.R`. |
| [`leaf_area_index_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/predicted_outputs_processing/leaf_area_index_maliau_2.R) | Processes predicted leaf area index variables. | Run by `master_predicted_outputs_processing.R`. |

### Variable mapping configurations

| File | What it does | How it is used |
| --- | --- | --- |
| [`gpp_and_npp_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/gpp_and_npp_mapping_maliau_2.yml) | Maps observed and predicted GPP and NPP variables. | Registered by `master_variable_mapping.R`. |
| [`realised_tissue_productivity_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/realised_tissue_productivity_mapping_maliau_2.yml) | Maps observed and predicted realised tissue productivity variables. | Registered by `master_variable_mapping.R`. |
| [`reproductive_turnover_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/reproductive_turnover_mapping_maliau_2.yml) | Maps observed and predicted reproductive turnover variables. | Registered by `master_variable_mapping.R`. |
| [`respiration_and_turnover_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/respiration_and_turnover_mapping_maliau_2.yml) | Maps observed and predicted respiration and turnover variables. | Registered by `master_variable_mapping.R`. |
| [`tree_standing_carbon_mass_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/tree_standing_carbon_mass_mapping_maliau_2.yml) | Maps observed and predicted initial-cohort standing carbon mass variables. | Registered by `master_variable_mapping.R`. |
| [`total_tree_standing_carbon_mass_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/total_tree_standing_carbon_mass_mapping_maliau_2.yml) | Maps observed and predicted total standing carbon mass variables. | Registered by `master_variable_mapping.R`. |
| [`symbiote_allocation_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/symbiote_allocation_mapping_maliau_2.yml) | Maps observed and predicted symbiote allocation variables. | Registered by `master_variable_mapping.R`. |
| [`dbh_growth_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/dbh_growth_mapping_maliau_2.yml) | Maps observed and predicted DBH growth variables. | Registered by `master_variable_mapping.R`. |
| [`mortality_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/mortality_mapping_maliau_2.yml) | Maps observed and predicted mortality variables. | Registered by `master_variable_mapping.R`. |
| [`recruitment_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/recruitment_mapping_maliau_2.yml) | Maps observed and predicted recruitment variables. | Registered by `master_variable_mapping.R`. |
| [`leaf_area_index_mapping_maliau_2.yml`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/variable_mapping/leaf_area_index_mapping_maliau_2.yml) | Maps observed and predicted leaf area index variables. | Registered by `master_variable_mapping.R`. |

### Comparison scripts

| File | What it does | How it is used |
| --- | --- | --- |
| [`gpp_and_npp_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/gpp_and_npp_comparison_maliau_2.R) | Compares observed and predicted GPP and NPP variables. | Run by `master_comparisons.R`. |
| [`realised_tissue_productivity_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/realised_tissue_productivity_comparison_maliau_2.R) | Compares observed and predicted realised tissue productivity variables. | Run by `master_comparisons.R`. |
| [`reproductive_turnover_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/reproductive_turnover_comparison_maliau_2.R) | Compares observed and predicted reproductive turnover variables. | Run by `master_comparisons.R`. |
| [`symbiote_allocation_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/symbiote_allocation_comparison_maliau_2.R) | Compares observed and predicted symbiote allocation variables. | Run by `master_comparisons.R`. |
| [`respiration_and_turnover_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/respiration_and_turnover_comparison_maliau_2.R) | Compares observed and predicted respiration and turnover variables. | Run by `master_comparisons.R`. |
| [`tree_standing_carbon_mass_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/tree_standing_carbon_mass_comparison_maliau_2.R) | Compares observed and predicted initial-cohort standing carbon mass. | Run by `master_comparisons.R`. |
| [`total_tree_standing_carbon_mass_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/total_tree_standing_carbon_mass_comparison_maliau_2.R) | Compares observed and predicted total standing carbon mass. | Run by `master_comparisons.R`. |
| [`dbh_growth_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/dbh_growth_comparison_maliau_2.R) | Compares observed and predicted DBH growth variables. | Run by `master_comparisons.R`. |
| [`mortality_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/mortality_comparison_maliau_2.R) | Compares observed and predicted mortality variables. | Run by `master_comparisons.R`. |
| [`recruitment_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/recruitment_comparison_maliau_2.R) | Compares observed and predicted recruitment variables. | Run by `master_comparisons.R`. |
| [`leaf_area_index_comparison_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/comparisons/leaf_area_index_comparison_maliau_2.R) | Compares observed and predicted leaf area index variables. | Run by `master_comparisons.R`. |

### Validation summaries

| File | What it does | How it is used |
| --- | --- | --- |
| [`observed_predicted_summary_maliau_2.R`](https://github.com/ImperialCollegeLondon/ve_data_science/tree/main/analysis/plant/output_data/validation/metadata/observed_predicted_summary/observed_predicted_summary_maliau_2.R) | Creates a raw-value observed-versus-predicted scatterplot with points coloured by variable pair. | Run separately from this script's directory after generating the comparison CSVs. Units vary between pairs, so compare positions only within a pair. |
