# Animal-model validation plan

This is a draft plan for validating the animal model outputs in the VE project
with the help of Copilot. It is intended to be a living document that will be
updated as the model and its outputs evolve, as well as new validation datasets
are identified. Currently, the document is written for Maliau and SAFE scenarios.

## 1. Scope and rules

1. Animal-model validation only, including cross-module outputs when they
  directly support animal interpretation.
2. Validation metrics are computed from exported outputs and post-processing
   only.
3. Targets are organised into
  a) site-specific emergent or derived targets and
  b) global emergent pattern checks (Madingley based).

> **Current focus:** Validate densities in section 2.1 where we have
> concrete empirical data first.

## 2. Secondary validation targets (emergent or derived from outputs)

Targets in this section are site-specific.

### 2.1 Population and biomass density structure by functional group

*Derivation:* Derive post-model population density and biomass density from
functional group abundance, occupancy, territory, and elemental mass.

*Inputs:* individuals, functional_group, occupancy_proportion, territory_size,
mass_carbon, mass_nitrogen, mass_phosphorus, is_mature.

*Validation approach:* Compare equilibrium density ranges and biomass density
against published empirical datasets in Maliau or SAFE. Stratify by body-mass
class and diet class where available.

TODO: Align with Arne how we approach verifying against spatially variable density.

*Datasets needed:* Site-level abundance or density datasets, biomass density
datasets. These include:

1) Live-mammal trapping data from Chapman et al. (2018)

2) Camera-trap data 2011-13 density estimate from Wearn et al. (2022)
very possibly an aggregate of the density data from Malhi et al. (2022)
  which has posterior density estimates from 7 years

3) Termite density data from Sarah Luke <https://zenodo.org/records/1198833>

4) Earthworm density data from Sri Rao's thesis (PDF) <https://zenodo.org/records/3857210>,

5) Maliau Quantitative Inventory <https://zenodo.org/records/5562260> for Coleoptera
density.

Recently screened datasets:

1) Earthworm abundance and biomass from Rao (2020) (doi:10.5281/zenodo.1198564)

2) Soil-living ant abundance from Bishop and Ewers (2018) (doi:10.5281/zenodo.1198838)

3) Leaf-litter invertebrate density from Ashton et al. (2019) (doi:10.5281/zenodo.3265745)

4) Control-quadrat invertebrate density from Ewers and Gray (2020) (doi:10.5281/zenodo.3975972)

### 2.2 Nutrient-return flux contributions from animals

*Derivation:* Excrement and carcass proxies from consumed stoichiometry,
assimilation efficiency assumptions, and mortality estimates.

*Inputs:* decomposed_excrement_cnp, decomposed_carcasses_cnp,
herbivory_waste_leaf_cnp, C, N, P, cohort_id, time_index, is_alive, individuals.

*Validation approach:* Compare decomposed excrement, carcass loss, and herbivory
waste fluxes against empirical nutrient-return studies and litterfall or
carcass-decomposition datasets.

*Datasets needed:* Excretion datasets, carcass decomposition studies,
nutrient-return studies, and herbivory waste measurements. Sui has carcass
decomposition data from Danum and oil palm plantations and can be used only if
appropriate and if we find a solution for the spatial mismatch.

Deferred SCREEN candidates for section 2.2 are the dung-removal datasets from
Slade et al. 2011 (doi:10.5281/zenodo.3247492) and Slade et al. 2015
(doi:10.5281/zenodo.3906117); both remain pending decision on how to compare
observed removal against model scavenging outputs.

### 2.3 Aggregated consumption partitions

*Derivation:* Aggregate trophic interaction records and consumption partitions to
habitat-, guild-, or functional-group-level rates and proportions, then compare
those derived quantities with observed energetic sums and assimilation.

*Inputs:* resource_kind, C, N, P from animal_trophic_interactions.csv;
animal_pom_consumption_cnp, animal_bacteria_consumption,
animal_saprotrophic_fungi_consumption, animal_ectomycorrhiza_consumption,
animal_arbuscular_mycorrhiza_consumption, litter_consumed_above_metabolic_cnp,
litter_consumed_above_structural_cnp, litter_consumed_woody_cnp,
litter_consumed_below_metabolic_cnp, litter_consumed_below_structural_cnp,
total_animal_respiration, decomposed_excrement_cnp, decomposed_carcasses_cnp,
mass_carbon, mass_nitrogen, and mass_phosphorus.

*Validation approach:* Compare derived functional-group-level consumption
sums and assimilation energetics against published datasets. For the Malhi
supplementary tables, use AnimalGroup_Habitat as the habitat key when matching
food-group energetics, because the ForestType labels in
MOESM7_ESM__Energetics_byFoodGroup.csv are internally inconsistent for logged
versus old-growth forest rows.

*Datasets needed:* Resource-specific intake studies, assimilation efficiency
datasets, animal energy-budget studies, stoichiometric balance datasets. For example,
Josh Twinning thesis on energy flows in beetles. Email for raw data.

For SCREEN datasets currently included on this branch, use the termite feeding
activity component from Ashton et al. (2019)
(doi:10.5281/zenodo.3265745) as a relative validation proxy for wood-resource
consumption patterns.This is lower on priority but can be interesting.

### 2.4 Coupled plant-animal productivity linkage

*Derivation:* Animal intake and biomass response versus plant productivity,
plant allocation, and plant-supported intake ratios.

*Inputs:* canopy_foliage_cnp, subcanopy_vegetation_biomass,
plant_ammonium_uptake, plant_nitrate_uptake, plant_phosphorus_uptake,
canopy_foliage_cnp_consumed, canopy_seed_cnp_consumed,
canopy_fruit_cnp_consumed, subcanopy_vegetation_cnp_consumed,
subcanopy_seedbank_cnp_consumed, mass_carbon, individuals, functional_group,
occupancy_proportion, territory_size.

*Validation approach:* Compare modelled site animal intake from section 2.3 as a
fraction of plant productivity (NPP) against observed energetic intake as %NPP from
the Malhi NPP by plot tables. Plant ammonium, nitrate, and phosphorus uptake are
already exported as areal daily uptake rates, so no rooting-depth conversion is
required.

*Datasets needed:* Plant productivity datasets, herbivory impact datasets,
coupled plant-animal interaction studies. Malhi supplementary NPPs are estimates
calculated from density so it will be redundant to use if the density data is
already used to validate section 2.1.

### 2.5 Space-use and territory-use realism

*Derivation:* Build occupancy-weighted territory and location-use summaries by
cohort and functional group through time.

*Inputs:* occupancy_proportion, territory_size, centroid_key, territory,
location_status, individuals, functional_group, time_index.

*Validation approach:* Compare occupancy and territory-use distributions,
persistence, and movement signatures against telemetry, home-range, and
territory-use datasets for comparable taxa and body-size classes.

*Datasets needed:* Home-range studies, telemetry datasets, territory-size
summaries, and movement ecology datasets. Wearn et al. (2022) estimated home
ranges from camera-trap data, and the Brasington (2019) thesis estimated
small-mammal home ranges from live-mammal trapping. Estimates from both sources
are at species and site level.

## 3. Global validation relationships (Madingley emergent pattern checks)

These are all much lower priority than site-specific validation. Targets in this
section are global and not specific to any site. Bracketed numbers in this section
refer to the numbered source references used by Harfoot et al. (2014) to support
each comparison dataset.

### 3.1 Body mass versus growth rate

*Relationship type:* Individual-level allometric scaling.

*Inputs:* cohort_id, time_index, age, mass_carbon, mass_nitrogen,
mass_phosphorus, largest_mass_achieved.

*Reference anchor:* Harfoot et al. (2014), Figure 3A.

*Validation approach:* Compare emergent growth-rate scaling against observed
growth data for terrestrial vertebrates and invertebrates.

*Datasets needed:* Growth datasets for reptiles, mammals, birds, and terrestrial
invertebrates from Case (1978), Ricklefs (1968, 1973), and related compiled
sources [46–48]. Where growth rates were derived from body length, use the
length-mass conversions cited by Harfoot et al. [58–61].

### 3.2 Body mass versus time to maturity

*Relationship type:* Individual-level allometric scaling.

*Inputs:* time_to_maturity, largest_mass_achieved, is_mature.

*Reference anchor:* Harfoot et al. (2014), Figure 3B.

*Validation approach:* Compare modelled age at maturity against published
maturation datasets and check that larger-bodied cohorts mature later.

*Datasets needed:* Maturation and life-history datasets for invertebrates,
reptiles, mammals, and birds [49–53,57], with length-mass conversions where
necessary [58–60].

### 3.3 Body mass versus mortality rate

*Relationship type:* Individual-level allometric scaling.

*Inputs:* cohort_id, time_index, is_alive, individuals.

*Reference anchor:* Harfoot et al. (2014), Figure 3C.

*Validation approach:* Compare estimated mortality scaling against published
natural mortality datasets and inspect whether the model reproduces the observed
decline in mortality with increasing body mass.

*Datasets needed:* Natural mortality datasets for invertebrates, mammals, and
birds from terrestrial mortality compilations and trait syntheses.

### 3.4 Body mass versus lifetime reproductive success

*Relationship type:* Individual-level allometric scaling.

*Inputs:* cohort_id, time_index, is_mature, reproductive_mass_carbon,
reproductive_mass_nitrogen, reproductive_mass_phosphorus.

*Reference anchor:* Harfoot et al. (2014), Figure 3D.

*Validation approach:* Compare predicted lifetime reproductive success against
trait and demographic datasets, checking for the broad body-mass scaling seen in
the paper.

*Datasets needed:* Mammal, bird, and insect reproductive success datasets
compiled from PanTHERIA, bird reproductive studies, and insect life-history
studies [63–71].

### 3.5 Biomass density and abundance-density scaling

*Relationship type:* Community-level allometric scaling.

*Inputs:* mass_carbon, individuals, functional_group, occupancy_proportion,
territory_size.

*Reference anchor:* Harfoot et al. (2014), Figures 4B, 4D, and S5.

*Validation approach:* Compare density-body-mass slopes and biomass density of
the whole community (instead of only large herbivores) against observed
community assemblages.

*Datasets needed:* Biomass and abundance estimates, and terrestrial assemblage
abundance-density datasets. Malhi et al. (2022) provides biomass for plants and
vertebrate animals for reconstruction; additionally, we add invertebrate biomass
data from section 2.1.

### 3.6 Biomass pyramids and herbivore:producer ratios

*Relationship type:* Community-level trophic structure.

*Inputs:* mass_carbon, mass_nitrogen, mass_phosphorus, individuals,
functional_group, canopy_foliage_cnp, subcanopy_vegetation_biomass.

*Reference anchor:* Harfoot et al. (2014), Figure 4A and 4C, Tables S3 and S5.

*Validation approach:* Compare terrestrial biomass pyramids and
herbivore-to-producer biomass ratios against geographically located terrestrial
ecosystem summaries.

*Datasets needed:* Aggregated animal biomass data from section 3.5
and plant biomass from Malhi et al. (2022).

## 4. Target summary table

<!-- markdownlint-disable MD013 -->

| Target ID | Scope | Target | Category | Variables used | Output source | Validation approach | Datasets needed | Reference |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2.1 | Site-specific | Population and biomass density structure by functional group | Emergent | individuals, functional_group, occupancy_proportion, territory_size, mass_carbon, mass_nitrogen, mass_phosphorus, is_mature | animal_cohort_data.csv | Derive post-spin-up density and biomass density by functional group and compare against empirical density ranges, stratified by body-mass and diet class where available | Site-level abundance or density datasets, biomass density datasets, mammal-trap and camera-trap studies | Chapman et al. (2018), Wearn et al. (2016), Wearn et al. (2017), Wearn et al. (2022), Maliau Quantitative Inventory, Sri Rao and Sarah Luke |
| 2.2 | Site-specific | Nutrient-return flux contributions from animals | Emergent | decomposed_excrement_cnp, decomposed_carcasses_cnp, herbivory_waste_leaf_cnp, C, N, P, cohort_id, time_index, is_alive, individuals | output.zarr, animal_trophic_interactions.csv, animal_cohort_data.csv | Compare decomposed excrement, carcass loss, and herbivory waste fluxes against empirical nutrient-return studies and litterfall or carcass-decomposition datasets | Excretion datasets, carcass decomposition studies, nutrient-return studies, herbivory waste measurements | Sui dataset of carcass decomposition |
| 2.3 | Site-specific | Aggregated consumption partitions | Emergent | resource_kind, C, N, P, animal_pom_consumption_cnp, animal_bacteria_consumption, animal_saprotrophic_fungi_consumption, animal_ectomycorrhiza_consumption, animal_arbuscular_mycorrhiza_consumption, litter_consumed_above_metabolic_cnp, litter_consumed_above_structural_cnp, litter_consumed_woody_cnp, litter_consumed_below_metabolic_cnp, litter_consumed_below_structural_cnp, total_animal_respiration, decomposed_excrement_cnp, decomposed_carcasses_cnp, mass_carbon, mass_nitrogen, mass_phosphorus | animal_trophic_interactions.csv, output.zarr | Compare derived functional-group-level consumption sums and assimilation energetics against published intake-partitioning and energy-budget studies; use AnimalGroup_Habitat when matching Malhi food-group tables | Intake partitioning studies, assimilation efficiency datasets, animal energy-budget studies, Malhi habitat-, guild-, and food-group energetics tables | Malhi et al. (2022) and Josh Twinning's thesis |
| 2.4 | Site-specific | Coupled plant-animal productivity linkage | Emergent | canopy_foliage_cnp, subcanopy_vegetation_biomass, plant_ammonium_uptake, plant_nitrate_uptake, plant_phosphorus_uptake, canopy_foliage_cnp_consumed, canopy_seed_cnp_consumed, canopy_fruit_cnp_consumed, subcanopy_vegetation_cnp_consumed, subcanopy_seedbank_cnp_consumed, mass_carbon, individuals, functional_group, occupancy_proportion, territory_size | output.zarr, animal_cohort_data.csv | Compare plot-level animal intake as a fraction of plant productivity and plant allocation against coupled herbivory-productivity datasets; use plant uptake directly as areal daily rates | Plant productivity datasets, herbivory impact datasets, coupled interaction studies, Malhi NPP and habitat energetics tables | Malhi et al. (2022) |
| 2.5 | Site-specific | Space-use and territory-use realism | Emergent | occupancy_proportion, territory_size, centroid_key, territory, location_status, individuals, functional_group, time_index | animal_cohort_data.csv | Compare occupancy and territory-use distributions, persistence, and movement signatures against home-range and telemetry evidence | Home-range studies, telemetry datasets, territory-use summaries, movement ecology datasets, species- and site-level estimates from camera traps and live trapping | Wearn et al. (2013), Wearn et al. (2022), Brasington (2019) |
| 3.1 | Global | Body mass versus growth rate | Emergent | cohort_id, time_index, age, mass_carbon, mass_nitrogen, mass_phosphorus, largest_mass_achieved | animal_cohort_data.csv | Compare emergent growth-rate scaling with terrestrial vertebrate and invertebrate growth datasets | Growth datasets for reptiles, mammals, birds, and terrestrial invertebrates; length-mass conversions where needed | Case (1978), Ricklefs (1968, 1973), Harfoot et al. (2014) |
| 3.2 | Global | Body mass versus time to maturity | Emergent | time_to_maturity, largest_mass_achieved, is_mature | animal_cohort_data.csv | Compare modelled age at maturity against compiled maturation datasets | Maturation and life-history datasets for invertebrates, reptiles, mammals, and birds; length-mass conversions where needed | Millar and Zammuto (1983), Sæther (1987), Shine and Iverson (1995), Shine and Charnov (1992), Blakley and Goodner (1978), Harfoot et al. (2014) |
| 3.3 | Global | Body mass versus mortality rate | Emergent | cohort_id, time_index, is_alive, individuals | animal_cohort_data.csv | Compare mortality scaling with natural mortality datasets | Natural mortality datasets for invertebrates, mammals, and birds | Harfoot et al. (2014) |
| 3.4 | Global | Body mass versus lifetime reproductive success | Emergent | cohort_id, time_index, is_mature, reproductive_mass_carbon, reproductive_mass_nitrogen, reproductive_mass_phosphorus | animal_cohort_data.csv | Compare reproductive success scaling with mammal, bird, and insect datasets | Mammal, bird, and insect reproductive success datasets | Jones et al. (2009), Clutton-Brock (1988), Fedigan et al. (1986), Holland and Yalden (1994), Krüger and Lindström (2001), Merila and Sheldon (2000), Newton (1989), Oring et al. (1991), Schubert et al. (2007), Harfoot et al. (2014) |
| 3.5 | Global | Biomass density and abundance-density scaling | Emergent | mass_carbon, individuals, functional_group, occupancy_proportion, territory_size | animal_cohort_data.csv | Compare density-body-mass slopes and biomass density of whole community (instead of large herbivore) against observed community assemblages | Biomass and abundance estimates and terrestrial assemblage abundance-density datasets; Malhi et al. (2022) biomass of plants and vertebrate animals, plus invertebrate biomass from section 2.1 | Malhi et al. (2022), Harfoot et al. (2014) |
| 3.6 | Global | Biomass pyramids and herbivore:producer ratios | Emergent | mass_carbon, mass_nitrogen, mass_phosphorus, individuals, functional_group, canopy_foliage_cnp, subcanopy_vegetation_biomass | output.zarr, animal_cohort_data.csv | Compare terrestrial biomass pyramids and herbivore-to-producer biomass ratios against geographically located terrestrial ecosystem summaries | Aggregated animal biomass data from section 3.5 and plant biomass from Malhi et al. (2022) | Malhi et al. (2022), Harfoot et al. (2014) |

<!-- markdownlint-disable MD013 -->

## 5. Data-source mapping deliverable

### 5.1 Target registry fields

Build a target registry with one row per target including:

- target_id
- definition
- category (direct or emergent)
- variables_used
- source_file_names
- derivation_method (none for direct)
- external_reference
- notes_on_assumptions

### 5.2 Expected source files to map

- animal_cohort_data.csv.
- animal_trophic_interactions.csv.
- resource_pool_data.csv.
- output.zarr data variables for cross-module flux coupling.
- Functional-group definition table used for the run (includes metabolic_type,
  t_opt, t_max_crit, t_min_crit).
  - Animal model constants and run configuration metadata (for example tau_f and
    timestep duration).

### 5.3 Units and transformation rules

Units below are taken from model metadata in data_variables.toml and the
cohort/trophic exporter schema. Where run-level Zarr attrs differ from the registry
unit, treat the run-level attrs as the value used in analysis and record the override
in the target registry notes.

<!-- markdownlint-disable MD013 -->

| Variable(s) | Source | Unit in exported data | Transformation used for validation |
| --- | --- | --- | --- |
| cohort_id, consumer_cohort_id, resource_id | animal_cohort_data.csv, animal_trophic_interactions.csv | identifier (UUID or string id) | Use as join keys only; no arithmetic operations |
| resource_cell_id, centroid_key, territory, x, y | animal_trophic_interactions.csv, animal_cohort_data.csv, output.zarr | integer grid index or list of grid indices | Map to grid metadata before spatial summaries; do not treat as continuous physical units |
| functional_group, resource_kind, location_status | animal_cohort_data.csv, animal_trophic_interactions.csv | categorical | Encode as categories for grouping, faceting, and mixed-effects terms |
| is_alive, is_mature | animal_cohort_data.csv | boolean | Cast to 0/1 for survival, maturity, and transition-rate calculations |
| time, time_index | animal_cohort_data.csv, animal_trophic_interactions.csv | datetime stamp; integer timestep index | Use time_index for differencing and window summaries; use time for calendar grouping |
| age, time_to_maturity, time_since_maturity | animal_cohort_data.csv | days | Convert to years when comparison datasets are annual or life-stage based: years = days / 365.25 |
| individuals | animal_cohort_data.csv | count of individuals | Use as abundance weight in all cohort-to-community aggregations |
| occupancy_proportion | animal_cohort_data.csv | unitless proportion [0,1] | Use as within-cell weighting factor for effective abundance |
| territory_size | animal_cohort_data.csv | m^2 | Use for area-normalised density calculations and occupancy checks |
| largest_mass_achieved | animal_cohort_data.csv | kg (body mass per individual) | Convert to log10 mass for allometric regressions |
| mass_carbon, mass_nitrogen, mass_phosphorus | animal_cohort_data.csv | kg element per individual | Convert to cohort-level elemental mass by multiplying by individuals |
| reproductive_mass_carbon, reproductive_mass_nitrogen, reproductive_mass_phosphorus | animal_cohort_data.csv | kg element per individual | Difference over timesteps for reproductive allocation rates; multiply by individuals for cohort totals |
| C, N, P | animal_trophic_interactions.csv | kg element per interaction record (per update step) | Aggregate by cell/time/consumer group; divide by timestep duration for daily rates where needed |
| decomposed_excrement_cnp, decomposed_carcasses_cnp | output.zarr | kg m^-2 day^-1 | Integrate over timestep window: mass = flux x days |
| herbivory_waste_leaf_cnp | output.zarr | kg | Divide by grid-cell area for areal comparisons when needed |
| litter_consumed_above_metabolic_cnp, litter_consumed_above_structural_cnp, litter_consumed_woody_cnp, litter_consumed_below_metabolic_cnp, litter_consumed_below_structural_cnp | output.zarr | registry: kg (some runs may expose kg m^-2 attrs) | If unit is kg, divide by area for areal comparisons; if unit is kg m^-2, integrate directly over area/time as needed |
| animal_pom_consumption_cnp | output.zarr | kg m^-3 day^-1 | Convert to areal flux using active soil depth: kg m^-2 day^-1 = kg m^-3 day^-1 x depth_m |
| animal_bacteria_consumption, animal_saprotrophic_fungi_consumption, animal_ectomycorrhiza_consumption, animal_arbuscular_mycorrhiza_consumption | output.zarr | kg C m^-3 day^-1 | Convert to areal carbon flux using active soil depth, then aggregate by cell/time |
| canopy_foliage_cnp, canopy_foliage_cnp_consumed, canopy_seed_cnp_consumed, canopy_fruit_cnp_consumed | output.zarr | kg | Use element-specific slices where required (for example carbon-only summaries) |
| subcanopy_vegetation_biomass | output.zarr | kg C m^-2 | Use directly for areal producer-carbon metrics |
| subcanopy_vegetation_cnp_consumed, subcanopy_seedbank_cnp_consumed | output.zarr | kg C m^-2 | Aggregate by cell and timestep; convert to period totals via integration over time |
| plant_ammonium_uptake, plant_nitrate_uptake | output.zarr | kg N m^-2 day^-1 | Already an areal daily uptake rate; aggregate directly by cell and timestep for productivity-gradient comparisons |
| plant_phosphorus_uptake | output.zarr | kg P m^-2 day^-1 | Already an areal daily uptake rate; aggregate directly by cell and timestep for productivity-gradient comparisons |
| timestep duration | Run configuration metadata | days | Use as \(\Delta t\) in all rate-to-total and differencing calculations |

<!-- markdownlint-disable MD013 -->

### 5.4 Derivation formulas for emergent targets

The derivation formulas below were generated by Copilot and should be reviewed.

Notation:

- $i$: cohort index
- $g$: functional group index
- $c$: grid-cell index
- $t$: timestep index
- $\Delta t$: timestep duration in days
- $A_c$: area of grid cell $c$ in m$^2$
- $N_{i,t}$: individuals for cohort $i$ at time $t$
- $w_{i,t}$: occupancy_proportion for cohort $i$ at time $t$
- $m^e_{i,t}$: per-individual cohort mass of element $e \in \{C,N,P\}$

Effective abundance in a cell:

$$
N^{eff}_{i,t} = N_{i,t} \cdot w_{i,t}
$$

Functional-group density (for 2.1, 3.5):

$$
D_{g,c,t} = \frac{\sum_{i \in (g,c)} N^{eff}_{i,t}}{A_c}
$$

Element-specific cohort biomass and functional-group biomass density
(for 2.1, 3.5, 3.6):

$$
B^e_{i,c,t} = N^{eff}_{i,t} \cdot m^e_{i,t}
$$

$$
\rho^e_{g,c,t} = \frac{\sum_{i \in (g,c)} B^e_{i,c,t}}{A_c}
$$

Cohort growth rate (for 3.1):

$$
G^e_{i,t} = \frac{m^e_{i,t+1} - m^e_{i,t}}{\Delta t}
$$

and relative growth rate:

$$
g^e_{i,t} = \frac{m^e_{i,t+1} - m^e_{i,t}}{m^e_{i,t} \cdot \Delta t}
$$

Trophic intake aggregation from interaction records (for 2.3 and 2.4):

$$
I^e_{c,t} = \sum_{k \in (c,t)} e_k
$$

Per-day intake rate:

$$
\dot{I}^e_{c,t} = \frac{I^e_{c,t}}{\Delta t}
$$

Soil consumption volumetric-to-areal conversion (for 2.2, 2.3):

$$
F^{e,areal}_{c,t} = F^{e,vol}_{c,t} \cdot z_{soil}
$$

with $z_{soil}$ as the active soil depth in metres.

Plant-supported intake ratio for plant-animal productivity linkage (for 2.4):

$$
Q_p = \frac{I^{plant}_p}{NPP_p}
$$

where $I^{plant}_p$ is plot-level intake from plant-derived resources and $NPP_p$
is plot-level net primary productivity, matching the spatial resolution of the
Malhi plot-level NPP data. Plant ammonium, nitrate, and phosphorus uptake are
already exported as areal daily rates, so no rooting-depth conversion is required
for this comparison.

Occupancy-weighted territory size and resident persistence (for 2.5):

$$
\bar{T}_{g,c,t} = \frac{\sum_{i \in (g,c)}
\left(w_{i,t}\cdot territory\_size_{i,t}\right)}
{\sum_{i \in (g,c)} w_{i,t}}
$$

$$
P^{res}_{g,c,t} = \frac{\sum_{i \in (g,c)}
\mathbf{1}(location\_status_{i,t}=\mathrm{resident})}{n_{g,c,t}}
$$

Nutrient return flux to soil (for 2.2):

$$
NR^e_{c,t} = decomposed\_excrement\_cnp^e_{c,t}
+ decomposed\_carcasses\_cnp^e_{c,t}
+ \frac{herbivory\_waste\_leaf\_cnp^e_{c,t}}{A_c}
$$

Biomass pyramid and herbivore:producer ratio (for 3.6):

$$
B^{C}_{H,c,t} = \sum_{i \in H} N^{eff}_{i,t} \cdot m^C_{i,t}
$$

$$
B^{C}_{P,c,t} = canopy\_foliage\_cnp^{C}_{c,t} + subcanopy\_vegetation\_biomass_{c,t}
$$

$$
R_{H:P,c,t} = \frac{B^{C}_{H,c,t}}{B^{C}_{P,c,t}}
$$

For 3.6, use animal biomass aggregates derived in 3.5 and pair them with plant
biomass aligned to Malhi et al. (2022).

Allometric density scaling regression (for 3.5):

$$
\log D_{g,c,t} = \alpha + \beta \log \bar{M}_{g,c,t} + \varepsilon
$$

For 3.5, apply this scaling to whole-community cohorts across functional
groups, not a large-herbivore-only subset.

where $\bar{M}_{g,c,t}$ can be represented by mean largest_mass_achieved or mean
carbon mass per individual in group $g$.

## 6. Notes on references and implementation boundaries

1. Non-Madingley targets should prioritise SAFE-linked empirical references during
  implementation, with target-specific citations added as the validation database
  is populated.
2. Madingley-style emergent checks should use Harfoot et al. (2014) as the core
  pattern-validation anchor.
3. All calculations in this plan are post-processing targets and should be
  implemented without changing ecological process code unless a required output is
  unavailable.
4. Defer validation of reproduction, survival and mortality rates as we do not
have detailed demographic models at the moment. This may be possible with
advanced statistical models such as the Cormack-Jolly-Seber (CJS) model.
5. Defer validation of activity-window and respiration as there are no data and
these checks can be circular.
TODO: confirm whether camera-trap data should be used for diel activity
estimates in functional-group parameters.
6. Defer this global relationship check: there is no significant productivity
gradient between SAFE and Maliau. If we include Silwood, we can consider
reopening it.
7. Reject global biomass-pattern checks because they can be easily overwritten
by local dynamics.

### 6.1 Temporary SCREEN dataset decision summary

This temporary subsection summarises SCREEN records on this branch for review.
Here, Included corresponds to a screening decision of proceed,
and Defer corresponds to a screening decision of defer.

Included datasets:

<!-- markdownlint-disable MD013 -->

| Record / DOI | Decision | Proposed target section(s) | Integration note |
| --- | --- | --- | --- |
| doi-10-5281-zenodo-1198564 | Included | 2.1 | Earthworm abundance and biomass density from topsoil and litter. |
| doi-10-5281-zenodo-1198838 | Included | 2.1 | Soil-living ant abundance for invertebrate density benchmarking. |
| doi-10-5281-zenodo-3265745 | Included | 2.1, 2.3 | Leaf-litter invertebrate density and termite feeding activity proxy for consumption partitions. The latter requires assumption that 0-5 scoring of termite attack as a valid proxy of wood consumption. |
| doi-10-5281-zenodo-3975972 | Included | 2.1 | Control-quadrat invertebrate density from exclusion experiment. What does "visual survey" defined as? is it counting what is inside the cage? Low priorirty as we have similar dataset. |

Deferred datasets:

| Record / DOI | Decision | Proposed target section(s) | blocker note |
| --- | --- | --- | --- |
| doi-10-5281-zenodo-1198471 | Defer | 2.1 | Twig-nesting ant colonies require assumptions to convert colony counts to ant abundance. |
| doi-10-5281-zenodo-1303009 | Defer | 2.1 | Leaf-litter amphibian dataset lacks clear quadrat metadata for robust density estimates. |
| doi-10-5281-zenodo-3247484 | Defer | 2.3 | Ant attendance and bait-removal interpretation requires clearer mapping to model resource pools. |
| doi-10-5281-zenodo-3247492 | Defer | 2.2 | Unclear whether to compare dung removal with constants or derived scavenging rates. |
| doi-10-5281-zenodo-3265747 | Defer | 2.3 | Bait types and exclusion treatments need clearer model-pool alignment and priority setting. How do bait type, especially biscuit map to model resource pool? |
| doi-10-5281-zenodo-3906117 | Defer | 2.2 | Same dung-removal comparability question same as 2011 data set. |
| doi-10-5281-zenodo-3908117 | Defer | 2.3 | Seed and mealworm metrics require assumptions and include seed pools not yet explicit in model outputs. Is the 3 point resolution of mealworm eaten enough? |

<!-- markdownlint-enable MD013 -->
