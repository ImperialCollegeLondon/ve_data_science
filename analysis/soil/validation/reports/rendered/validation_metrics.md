# Towards cross-module (weighted) validation metrics

Lai, Hao Ran
2026-12-11

## Abstract

1. **Start with absolute error, squared error, and absolute percentage
   error** as complementary **proper** scores.
2. Absolute percentage error is proper and can compare across modules
   or variables, but it requires positive-support data. Other
   relativised scores suffer from the same issue or may not be proper.
3. The weighted-score pipeline is in place. Gower similarity now uses a
   regional (northern Borneo) normalisation range instead of a global
   one, which widens the weight spread; we still need to agree on the
   final range.
4. Decisions needed:
    - [ ] Zero and negative VE data variables
    - [ ] Aggregation level of scores: per variable, module, or others
    - [ ] Select weighting covariates
    - [ ] Gower scaling range
    - [ ] Spatial distance in weighting

## Background

We need to choose a standard set of validation metrics across VE modules
to compare results. While it’s easy to select metrics for a single
variable, it’s much harder for multiple variables or multiple modules
because of their vastly different scales. This report focuses on the
latter problem.

> [!NOTE]
>
> For broader validation goals — including alternative models, gold-standard
> data, and qualitative multi-variable assessment — see opnions on
> [What an ideal VE validation looks like](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/notes/ideal_validation.md).

I will refer to “validation metrics” more formally as “scores” from here
on.

Scoring validation results is the last step in the validation workflow.
Ideally, this step fulfils the following criteria:

- Builds on published packages: less bespoke, less error-prone, more
  established
- The packages can flexibly extend from point forecasts to
  distributional forecasts: we currently score point predictions against
  point observations, but VE is somewhat stochastic, so we want the
  option to score predictive samples against point observations
- Scores should be **proper**, if not strictly proper

> [!NOTE]
>
> ### What is a proper score?
>
> A point forecast can represent different things: the average
> prediction (mean), the middle prediction (median), or a so-called
> $`\beta`$-median. The score must match what the forecast represents.
> Each score is **proper** for its matching forecast summary. This means
> that, on average, the score is lowest when forecasts report that
> summary of the predictive distribution. For example, a score designed
> for the mean rewards forecasting the mean — not the median. Otherwise,
> comparisons are misleading.
>
> Must we use a proper score? No, but over the past few years, I have
> seen a trend in ecology towards adopting this criterion from more
> mature fields, such as meteorology and epidemiology. I think limiting
> ourselves to proper scores future-proofs our work.

These criteria led me to the R package
[`scoringutils`](https://epiforecasts.io/scoringutils/), which builds on
the trusted `scoringRules` package. This family of packages contains
scores based on the body of work by Tilmann Gneiting et al. (e.g.,
[Gneiting and Raftery 2007](https://doi.org/10.1198/016214506000001437)
and [Gneiting 2011](https://doi.org/10.1198/jasa.2011.r10138)), making
them highly defensible.

Before defining the scores, it helps to distinguish source records from
values that are paired for scoring. Let $`y_i^{\mathrm{obs}}`$ denote
the raw observation in a dataset’s source row $`i`$
($`i = 1, \ldots, n_{\mathrm{obs}}`$), and let
$`\hat{y}_j^{\mathrm{VE}}`$ denote the raw VE output in model-output row
$`j`$ ($`j = 1, \ldots, n_{\mathrm{pred}}`$). Here, *raw* means the
value supplied to the validation pipeline; it does not necessarily mean
an individual replicate. A source row may already contain an empirical
mean or median, or a model summary reported in a publication. A raw VE
output row can be a single grid cell and timestep.

Before we match observations to predictions, we may need to aggregate
each of them to match $`y_i^{\mathrm{obs}}`$ and
$`\hat{y}_j^{\mathrm{VE}}`$ by time and/or space. After any required
aggregation and matching, we have $`n_{\mathrm{matched}}`$ matched
validation records $`k = 1, \ldots, n_{\mathrm{matched}}`$. For each
matched validation record $`k`$ in the validation database, denote
$`y_k`$ for the observation and $`\hat{y}_k`$ for the prediction used in
scoring. In general, $`y_k`$ comes from one or more observed source rows
$`y_i^{\mathrm{obs}}`$, and $`\hat{y}_k`$ comes from one or more VE
output rows $`\hat{y}_j^{\mathrm{VE}}`$. Either may instead be a single
raw value if no aggregation was necessary (e.g., we got a raw
observation that corresponds to a single VE grid and timestep).

![Multiple observation rows and VE output rows are each summarized when
needed, matched, scored pointwise, and then averaged within groups. Row
counts are illustrative.](../validation_metrics_rows.svg)

For point forecasts, the `scoringutils` package uses three default
scores:

| Score | Formula | Appropriate point forecast | Interpretation |
| ---- | ---- | ---- | ---- |
| Absolute error (AE) | $`\lvert y_k - \hat{y}_k^{(\mathrm{median})} \rvert`$ | Predictive median | Error in the same units as the observation. |
| Squared error (SE) | $`(y_k - \hat{y}_k^{(\mathrm{mean})})^2`$ | Predictive mean | Error in squared units; penalises large errors more strongly. |
| Absolute percentage error (APE) | $`\lvert y_k - \hat{y}_k^{(\beta=-1)} \rvert / \lvert y_k \rvert`$ | Predictive $`\beta`$-median with $`\beta = -1`$ | Relative error; undefined when the observation is zero. Multiply by 100 to express as a percentage. Can become large when the observation is close to zero. |

Each score equation above gives a *pointwise* score for one matched
validation record $`k`$. Lower scores are better (negative orientation).
The three scores complement each other. Absolute error and squared error
properly correspond to the predictive median and mean, respectively; the
median is robust against a skewed predictive distribution, whereas the
mean is analytically related to the sum. We include absolute percentage
error to account for scale differences among variables because this
score relativises by the observation.

> [!NOTE]
>
> ### What about other relative scores?
>
> There are several scores that are log-transformed, relativised,
> standardised (by scales), or normalised (by range). For now, I have
> settled on the absolute percentage error because I haven’t been able
> to find another proper score in these categories. Scores whose
> propriety is unclear include the normalised RMSE, standardised RMSE
> (which I have personally used in [this
> study](https://doi.org/10.1111/ele.13784)), and RMSE or MAE after
> log-transformation (which does not work for all VE data variables
> because of non-positive values).

## Workflow and Results

Here I focus on the soil–litter validation database before we have a
cross-module database. The database is in Parquet format; you can get it
from Globus and read it as follows:

``` r
library(arrow)
library(tidyverse)
library(scoringutils)
library(GGally)
library(ggrepel)

validation_database <-
  open_dataset(
    here::here("data/derived/soil/validation/database_combined_weighted")
  ) |>
  collect()

validation_database |>
  select(
    dataset,
    ID,
    var_canonical,
    unit_canonical,
    value_canonical,
    value_VE_q50,
    value_VE_mean,
    value_VE_med_neg1,
    weight
  )
```

```text
# A tibble: 3,750 × 9
   dataset      ID    var_canonical  unit_canonical value_canonical value_VE_q50
   <chr>        <chr> <chr>          <chr>                    <dbl>        <dbl>
 1 burslem_2025 DV001 soil_p_pool_l… kg kg^-1             0.0000017   0.00000410
 2 burslem_2025 DV002 soil_p_pool_l… kg kg^-1             0.0000072   0.00000410
 3 burslem_2025 DV003 soil_p_pool_l… kg kg^-1             0.000003    0.00000410
 4 burslem_2025 DV004 soil_p_pool_l… kg kg^-1             0.0000069   0.00000410
 5 burslem_2025 DV005 soil_p_pool_l… kg kg^-1             0.0000077   0.00000410
 6 burslem_2025 DV006 soil_p_pool_l… kg kg^-1             0.0000033   0.00000410
 7 burslem_2025 DV007 soil_p_pool_l… kg kg^-1             0.0000025   0.00000410
 8 burslem_2025 DV008 soil_p_pool_l… kg kg^-1             0.0000091   0.00000410
 9 burslem_2025 DV009 soil_p_pool_l… kg kg^-1             0.0000048   0.00000410
10 burslem_2025 DV010 soil_p_pool_l… kg kg^-1             0.0000151   0.00000410
# ℹ 3,740 more rows
# ℹ 3 more variables: value_VE_mean <dbl>, value_VE_med_neg1 <dbl>,
#   weight <dbl>
```

Examining the first few rows of `validation_database`, the key columns
are:

- `dataset`: dataset ID
- `ID`: unique ID per data point
- `var_canonical`: standardised name following the VE convention
- `unit_canonical`: harmonised unit
- `value_canonical`: harmonised observed value
- `value_VE_q50`: harmonised predictive median
- `value_VE_mean`: harmonised predictive mean
- `value_VE_med_neg1`: harmonised predictive $`\beta`$-median
- `weight`: weight ranging from 0 to 1 (more on this later)

### Unweighted scores

First, we calculate the unweighted scores. I have also prototyped a
weighting workflow that weights each validation data point by its
similarity to the `maliau_2` scenario, but let’s leave that for the next
section. (I think we need to explore weighting ASAP because validation
benefits calibration, which also needs weights.)

``` r
forecast_unit <- c("dataset", "ID", "var_canonical")

score_point <- function(predicted, score_name) {
  as_forecast_point(
    validation_database,
    forecast_unit = forecast_unit,
    observed = "value_canonical",
    predicted = predicted
  ) |>
    score() |>
    select(all_of(forecast_unit), all_of(score_name))
}

scores <-
  # calculate each default score for point forecasts and combine them
  score_point("value_VE_q50", "ae_point") |>
  left_join(score_point("value_VE_mean", "se_point"), by = forecast_unit) |>
  left_join(score_point("value_VE_med_neg1", "ape"), by = forecast_unit) |>
  # assign soil variables by element to summarise scores at a higher level
  mutate(
    element = case_when(
      str_detect(var_canonical, "(_c_|respiration)") ~ "C",
      str_detect(var_canonical, "(_n_|nitrous_oxide)") ~ "N",
      str_detect(var_canonical, "(_p_|phosphorus)") ~ "P"
    )
  )
```

Quick look at the pointwise scores:

``` r
scores
```

```text
           dataset      ID               var_canonical     ae_point
            <char>  <char>                      <char>        <num>
   1: burslem_2025   DV001 soil_p_pool_labile_per_mass 2.398563e-06
   2: burslem_2025   DV002 soil_p_pool_labile_per_mass 3.101437e-06
   3: burslem_2025   DV003 soil_p_pool_labile_per_mass 1.098563e-06
   4: burslem_2025   DV004 soil_p_pool_labile_per_mass 2.801437e-06
   5: burslem_2025   DV005 soil_p_pool_labile_per_mass 3.601437e-06
  ---                                                              
3746:  riutta_2021 Car_Ser            soil_respiration 3.755829e-03
3747:  riutta_2021  Car_LC       total_soil_c_per_area 1.392228e+00
3748:  riutta_2021  Car_LC            soil_respiration 2.813988e-03
3749:  riutta_2021  Car_LS       total_soil_c_per_area 4.612228e+00
3750:  riutta_2021  Car_LS            soil_respiration 3.807849e-03
          se_point        ape element
             <num>      <num>  <char>
   1: 6.550966e-12 1.25908802       P
   2: 8.646626e-12 0.46660422       P
   3: 1.586304e-12 0.28014988       P
   4: 6.972317e-12 0.44341310       P
   5: 1.183714e-11 0.50124031       P
  ---                                
3746: 1.405444e-05         NA       C
3747: 1.920516e+00 0.07122399       C
3748: 7.879723e-06         NA       C
3749: 2.121364e+01 0.83519769       C
3750: 1.444719e-05         NA       C
```

The `scoringutils` package returns a `datatable` object, which shows the
first and last five rows by default. Our three validation scores are the
`ae_point` (absolute error), `se_point` (squared error), and `ape`
(absolute percentage error) columns. Note that there are some NAs in the
APE column due to non-positive predictions — this is a limitation of the
relative score worth discussing.

> [!NOTE]
>
> There are 11 of the 3,750 rows with an NA in `value_VE_med_neg1`
> ($`\beta`$-median). All are `soil_respiration` rows from
> `riutta_2021`, and every soil-respiration row from `riutta_2021` is
> affected. The cause is exact zeros in the VE `soil_respiration`
> output. I am not sure whether we should simply remove these zero
> observations.

Next, we summarise pointwise scores by variable and by element (C, N,
and P). Scores can be summarised at any level, including the module
level once we have a cross-module validation database. For a group $`g`$
with $`n_g`$ matched records, we calculate each metric as the mean of
its pointwise scores:

``` math
\mathrm{MAE}_g = \frac{1}{n_g} \sum_{k \in g} \mathrm{AE}_k,\qquad
\mathrm{MSE}_g = \frac{1}{n_g} \sum_{k \in g} \mathrm{SE}_k,\qquad
\mathrm{MAPE}_g = \frac{1}{n_g} \sum_{k \in g} \mathrm{APE}_k.
```

Thus, AE, SE, and APE are calculated for each record first; MAE, MSE,
and MAPE are the corresponding within-group means.

> [!NOTE]
>
> ### Why not RMSE?
>
> RMSE is monotonic to MSE, so both preserve the same ranks, but MSE is
> kept because it averages per-observation scores so we have a
> consistent aggregation operation across MAE, MSE and MAPE.

``` r
scores_summary_variables <-
  summarise_scores(scores, by = "var_canonical") |>
  rename(MAE = ae_point, MSE = se_point, MAPE = ape)
scores_summary_groups <-
  summarise_scores(scores, by = "element") |>
  rename(MAE = ae_point, MSE = se_point, MAPE = ape)
```

A quick look at the variable-level summary:

``` r
scores_summary_variables
```

```text
                           var_canonical          MAE          MSE      MAPE
                                  <char>        <num>        <num>     <num>
 1:          soil_p_pool_labile_per_mass 2.844776e-06 1.543636e-11 0.4087311
 2:              total_soil_n_per_volume 2.509078e+01 5.208596e+03 0.5185530
 3:                 dissolved_phosphorus 1.249706e-02 1.363112e-03 0.9966951
 4:              total_soil_c_per_volume 2.058173e+03 7.852938e+06 0.9694810
 5:                total_soil_n_per_mass 2.106664e-01 1.902352e-01 0.8523630
 6:                total_soil_c_per_mass 4.075613e+00 8.938847e+01 2.3218073
 7:        soil_n_pool_ammonium_per_mass 8.505259e-06 1.543470e-09 1.3826897
 8:         soil_n_pool_nitrate_per_mass 2.537763e-06 1.488708e-11       Inf
 9:            soil_respiration_CO2_mass 3.139106e-03 1.469329e-05 0.9893468
10: soil_nitrous_oxide_emission_N2O_mass 1.334053e-06 1.351569e-11       Inf
11:                total_soil_p_per_mass 1.447482e-04 4.172990e-08 5.7668078
12:       soil_n_pool_inorganic_per_area 8.382816e-04 1.146941e-06 0.6515890
13:           soil_respiration_CO2_molar 4.160758e-01 1.862137e-01 0.9988999
14:                total_soil_c_per_area 4.327649e+00 2.584787e+01 0.6639589
15:                     soil_respiration 3.662989e-03 1.350018e-05        NA
```

And a quick look at the element-level summary:

``` r
scores_summary_groups
```

```text
   element          MAE          MSE      MAPE
    <char>        <num>        <num>     <num>
1:       P 6.021679e-03 6.561508e-04 0.8654358
2:       N 4.435583e+00 9.193235e+02       Inf
3:       C 1.020188e+02 3.881472e+05        NA
```

Note how the variables vary widely in MAE and MSE because of their very
different measurement scales, but much less so with the relativised
MAPE. This is more obvious in the element-level summary, where carbon
(C) scores have much higher magnitudes than N and P, as expected from
the much higher amount of C in the soil. Note also that MAPE is prone to
`Inf` and `NA` results because of `NA` pointwise scores.

Because MAE and MSE carry each variable’s units, their raw values are
not very comparable. Instead, I rank the variables for each score (1 =
best) and check how well the rankings agree. Ranking also keeps the
`Inf` MAPE values (tied as worst); the `NA` MAPE value for
`soil_respiration` is dropped from MAPE comparisons. The upper panels
show Spearman’s $`\rho`$ (the Pearson correlation of the ranks); the
lower panels show the ranks against the 1:1 line.

``` r
score_ranks <-
  scores_summary_variables |>
  as_tibble() |>
  mutate(across(c(MAE, MSE, MAPE), \(x) rank(x, na.last = "keep")))

n_variables <- nrow(score_ranks)

rank_scatter <- function(data, mapping, ...) {
  ggplot(data, mapping) +
    geom_abline(linetype = "dashed", colour = "grey60") +
    geom_point(size = 2) +
    scale_x_continuous(breaks = c(1, 5, 10, 15), limits = c(1, n_variables)) +
    scale_y_continuous(breaks = c(1, 5, 10, 15), limits = c(1, n_variables))
}

ggpairs(
  score_ranks,
  columns = c("MAE", "MSE", "MAPE"),
  lower = list(continuous = rank_scatter),
  upper = list(
    continuous = wrap(
      "cor",
      method = "spearman",
      title = "Spearman ρ",
      stars = FALSE,
      size = 5,
      colour = "black"
    )
  ),
  diag = list(continuous = "blankDiag"),
  xlab = "Rank (1 = best)",
  ylab = "Rank (1 = best)"
) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())
```

![](score-rank-pairs-1.png)

MAE and MSE rank the variables almost identically, but both disagree
with MAPE. The bump chart below shows which variables change rank
between scores.

``` r
score_ranks_long <-
  score_ranks |>
  pivot_longer(c(MAE, MSE, MAPE), names_to = "score", values_to = "rank") |>
  mutate(score = factor(score, levels = c("MAE", "MSE", "MAPE")))

label_layer <- function(score_value, hjust, nudge_x) {
  geom_text_repel(
    data = filter(score_ranks_long, score == score_value),
    aes(label = var_canonical),
    direction = "y",
    hjust = hjust,
    nudge_x = nudge_x,
    size = 3,
    segment.colour = NA
  )
}

ggplot(score_ranks_long, aes(score, rank, group = var_canonical)) +
  geom_line(linewidth = 0.8, alpha = 0.5) +
  geom_point(size = 2.5) +
  label_layer("MAE", hjust = 1, nudge_x = -0.1) +
  label_layer("MAPE", hjust = 0, nudge_x = 0.1) +
  scale_y_reverse(breaks = c(1, 5, 10, 15)) +
  scale_x_discrete(expand = expansion(add = c(1.5, 1.5))) +
  labs(x = NULL, y = "Rank (1 = best)") +
  theme_minimal() +
  theme(panel.grid.minor = element_blank())
```

![](score-rank-bump-1.png)

Small-magnitude variables (e.g. inorganic N pools, N<sub>2</sub>O
emission) rank best under MAE and MSE simply because their units are
small. Under MAPE, most of them drop, and some large-magnitude variables
(e.g. `total_soil_c_per_volume`) rise.

> [!NOTE]
>
> ### Can MAE, MSE and MAPE share one Taylor-like diagram?
>
> Out of curiosity, I checked whether the three scores could replace the
> pair plot with a single diagram, similar to a Taylor diagram. For one
> vector of errors $`e = y - \hat{y}`$, two exact identities hold:
>
> - $`\text{RMSE}^2 = \text{MAE}^2 + \text{SD}(\lvert e \rvert)^2`$, a
>   right triangle with MAE and $`\text{SD}(\lvert e \rvert)`$ as the
>   legs and RMSE as the hypotenuse. The angle encodes MAE/RMSE, which
>   indicates how heavy-tailed the errors are.
> - $`\text{MAPE} = \text{MAE}/H + \text{Cov}(\lvert e \rvert, 1/\lvert y \rvert)`$,
>   where $`H`$ is the harmonic mean of $`\lvert y \rvert`$. After scaling by
>   $`H`$, all three scores are unitless and fit on one plot.
>
> However, both identities need all three scores to use the same point
> forecast. Here, each score uses its own proper forecast: the median
> for AE, the mean for SE, and the $`\beta`$-median for APE. A combined
> diagram would therefore be only approximate. On this database, the gap
> was under 1% for MSE for most variables, but up to 15% for MAPE. The
> harmonic mean is also undefined for zero observations. We keep proper
> scores, so I did not pursue this diagram further.

### Weighted scores

Each validation data point also carries a prototype `weight` between 0 and 1
that captures how similar the source dataset is to the `maliau_2` scenario. As
such, a weighted mean score approximates how the model would fare if validation
data were drawn only from
[Maliau-like conditions](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/notes/marginal_validation.md#define-maliau-like).

#### How the weights are built

The weights come from
`analysis/soil/validation/weigh_validation_database.R` (and a few
upstream scripts; they will be streamlined soon).

> [!WARNING]
>
> These scripts have been somewhat optimised for speed, but their
> spatial extractions take a few minutes to run. That said, this is a
> one-off calculation, so it’s not a big deal. For calibration, it won’t
> be a repeated computation.

Both the validation data points and the `maliau_2` grids are profiled
with four covariates: elevation, human footprint index, monthly
precipitation, and topsoil organic carbon. These are candidate
covariates for demonstration; we can decide on the final set later. They
are meant to capture *orthogonal* characteristics of the scenario site
(`maliau_2`). The general idea is to represent `maliau_2` as a
multivariate cloud of environmental and land-use indicators, do the same
for each validation data point, and then compare them by calculating a
similarity index (higher similarity = greater weight).

I deferred spatial coordinates (longitude and latitude) for [reasons
here](https://github.com/ImperialCollegeLondon/ve_data_science/issues/853).
I also deferred temporal distance because we decided to only validate
data points that fall within the scenario simulation period for now.

> [!NOTE]
>
> ### Are the candidate covariates orthogonal?
>
> The covariates used to profile a site should be orthogonal for two
> main reasons. The first is to avoid double counting: with equal
> covariate weights, the similarity metric adds up covariate
> differences, so two strongly correlated covariates would count the
> same environmental gradient twice. The second is to capture the
> multifaceted nature of sites. For example, omitting human disturbance
> would risk classifying a humid old-growth forest and a humid old-palm
> plantation as similar.
>
> I checked orthogonality using a pairs plot of the environmental space.
> The lower panels show the validation data points (grey) and the
> `maliau_2` grid cells (black). The upper panels show pooled pairwise
> Spearman correlations.
>
> ``` r
> # Same averaging as weigh_validation_database.R: one profile per Maliau grid
> # cell and per validation location-date window
> summarise_profiles <- function(profiles, ...) {
>   profiles |>
>     group_by(assetid, ..., variable) |>
>     summarise(value = mean(value, na.rm = TRUE), .groups = "drop") |>
>     pivot_wider(names_from = variable, values_from = value)
> }
>
> source_colours <- c(validation = "grey60", maliau_2 = "black")
>
> covariate_labels <- c(
>   elevation_mean = "Elevation\n(m)",
>   humanfootprint_mean = "Human footprint\n(index)",
>   worldclim_prec_mean = "Precipitation\n(mm month-1)",
>   soc_0_5cm_mean_mean = "Topsoil SOC\n(g kg-1)"
> )
>
> environment_profiles <-
>   bind_rows(
>     validation = here::here(
>       "data/derived/soil/validation/soil_validation_portfolio.csv"
>     ) |>
>       read_csv(show_col_types = FALSE) |>
>       summarise_profiles(longitude, latitude, time_start, time_end),
>     maliau_2 = here::here("data/derived/validation/maliau_portfolio.csv") |>
>       read_csv(show_col_types = FALSE) |>
>       summarise_profiles(),
>     .id = "source"
>   ) |>
>   mutate(source = factor(source, levels = names(source_colours))) |>
>   # draw Maliau on top of the validation points
>   arrange(source)
> ```
>
> ``` r
> environment_points <- function(data, mapping, ...) {
>   ggplot(data, mapping) +
>     geom_point(aes(colour = source), alpha = 0.5, size = 1) +
>     scale_colour_manual(values = source_colours)
> }
>
> # Histograms instead of densities: constant Maliau precipitation due to
> # WorldClim grid resolution would otherwise produce a misleadingly
> # wide kernel density
> environment_histogram <- function(data, mapping, ...) {
>   ggplot(data, mapping) +
>     geom_histogram(
>       aes(y = after_stat(density), fill = source),
>       bins = 30,
>       position = "identity",
>       alpha = 0.6
>     ) +
>     scale_fill_manual(values = source_colours)
> }
>
> ggpairs(
>   environment_profiles,
>   columns = names(covariate_labels),
>   columnLabels = covariate_labels,
>   lower = list(continuous = environment_points),
>   diag = list(continuous = environment_histogram),
>   upper = list(
>     continuous = wrap(
>       "cor",
>       method = "spearman",
>       title = "Spearman ρ",
>       stars = FALSE,
>       size = 4,
>       colour = "black"
>     )
>   ),
>   legend = c(2, 1)
> ) +
>   labs(colour = NULL) +
>   theme_bw() +
>   theme(panel.grid.minor = element_blank(), legend.position = "bottom")
> ```
>
> ![](environment-space-1.png)
>
> The covariates are not strictly orthogonal, but they are only somewhat
> correlated. In the pooled data, the largest correlations are
> elevation–precipitation ($`\rho = 0.49`$) and human footprint–topsoil
> SOC ($`\rho = -0.47`$). The pooled variance inflation factors are all
> below 1.4, and the first principal component explains only 39% of the
> variance, so no covariate is redundant.
>
> The validation data points (grey) cover the `maliau_2` grid cells
> (black) in elevation, precipitation, and topsoil SOC. Human footprint
> is the exception: every Maliau cell has a footprint of about 1.3–1.6,
> but 98% of the validation profiles have a footprint above 3, so most
> validation sites are more disturbed than `maliau_2`.

Next, each validation profile is compared with every `maliau_2`
grid-cell profile using Gower distance, with equal covariate weights.
For a validation record $`k`$, the similarity weight is one minus its
mean Gower distance to the Maliau grid cells. Records inside or on the
`maliau_2` grid receive a fixed weight of 1. This is open for
discussion.

> [!NOTE]
>
> ### Why Gower distance
>
> Euclidean and Mahalanobis distances are also good candidates, but
> Gower distance handles continuous and categorical covariates in the
> same calculation, with each scaled to its own range. This flexibility
> matters here because future covariate sets may mix continuous
> variables (e.g. elevation, precipitation) with categorical ones
> (e.g. soil type, land-use class) without needing a separate distance
> metric for each variable type.
>
> ### Scaling decision
>
> Gower distance $`d_{km}`$ normalises the difference in each covariate
> $`\ell`$ between validation profile $`k`$ and Maliau grid cell $`m`$
> by that covariate’s range $`R_\ell`$:
>
> ``` math
> d_{km} = \frac{1}{p} \sum_{\ell=1}^{p}
> \frac{|x_{k\ell} - x_{m\ell}|}{R_\ell}
> ```
>
> Here, $`p`$ is the number of covariates, $`x_{k\ell}`$ is covariate
> $`\ell`$ for validation profile $`k`$, and $`x_{m\ell}`$ is the same
> covariate for Maliau cell $`m`$. If there are $`M`$ Maliau grid cells,
> the weight is
>
> ``` math
> w_k =
> \begin{cases}
> 1, & \text{if profile } k \text{ is inside or on the Maliau grid},\\
> 1 - \bar{d}_k =
> 1 - \frac{1}{M} \sum_{m=1}^{M} d_{km}, & \text{otherwise}.
> \end{cases}
> ```
>
> We have two choices for the normalisation range $`R_\ell`$, and the
> choice matters, as explained below. First, we could define $`R_\ell`$
> as the empirical range within the validation database. For example, if
> monthly rainfall observations in the validation database range from
> 100 to 300 mm, then $`R_\ell`$ for rainfall is 200 mm. However, we
> would need to update this normalisation range as soon as we add a new
> validation data point *outside* this range; this approach is therefore
> not stable. A second alternative is to use a global range, e.g., the
> rainfall range across all terrestrial grid cells. This range will
> accommodate any validation data point that we may add in the future.
> However, a major downside of using the global range is that it shrinks
> every site’s Gower distance to very small values (close to zero),
> because the global range $`R_\ell`$ tends to be large. A large
> denominator shrinks the values. This means that Gower *similarity*
> tends to be very large (close to 1). A third option sits between the
> two: a fixed *regional* range. It is wider than the Maliau range, so
> it covers regional rather than site-level variation, but much narrower
> than the global range. Because it is fixed rather than derived from
> the validation database, adding validation data does not change
> existing weights.
>
> I now use regional bounds for northern Borneo (114.0–117.8° E,
> 4.18–4.96° N, which contains `maliau_2` and all current validation
> sites). Each bound is the central 95% (2.5th–97.5th percentile) of the
> source raster over that extent, rounded outwards:
>
> | Covariate | Regional bounds | Raster 2.5–97.5% | `maliau_2` range |
> | ---- | ---- | ---- | ---- |
> | Elevation (m) | 0–1500 | 6–1484 | 251–536 |
> | Human footprint (index) | 0–30 | 0.4–27 | 1.3–1.6 |
> | Precipitation (mm month<sup>-1</sup>) | 50–550 | 70–551 | 219 |
> | Topsoil SOC (g kg<sup>-1</sup>) | 50–200 | 57–178 | 73–105 |
>
> Precipitation bounds use monthly 2010–2020 layers rather than the
> long-term mean, because each validation profile averages precipitation
> over a short observation window. Values outside the bounds are
> clamped, so a data point beyond the region counts as maximally
> dissimilar on that covariate.
>
> ``` r
> validation_database |>
>   group_by(dataset) |>
>   summarise(
>     n = n(),
>     n_inside_grid = sum(inside_grid),
>     weight_min = min(weight),
>     weight_median = median(weight),
>     weight_max = max(weight)
>   )
> ```
>
>     # A tibble: 10 × 6
>        dataset             n n_inside_grid weight_min weight_median weight_max
>        <chr>           <int>         <int>      <dbl>         <dbl>      <dbl>
>      1 burslem_2025      300             0      0.907         0.926      0.931
>      2 dobert_2019       594            12      0.873         0.938      1    
>      3 drewer_2019       112             0      0.878         0.898      0.924
>      4 drewer_2019_1a     94             0      0.926         0.933      0.937
>      5 drewer_2019_1b   1208             0      0.903         0.926      0.942
>      6 drewer_2019_b    1343             0      0.878         0.898      0.924
>      7 elias_2020         60             0      0.923         0.932      0.940
>      8 miyamoto_2015       3             0      0.810         0.810      0.810
>      9 nottingham_2021    14             0      0.884         0.884      0.884
>     10 riutta_2021        22             0      0.861         0.930      0.975
>
> An earlier prototype used global bounds. Maliau and the validation
> sites together span only 5–22% of each global covariate range, so
> every weight fell between about 0.94 and 1. With regional bounds, they
> span 37–59% of each range, and weights now range from about 0.81
> (`miyamoto_2015`) to 1. Only one location (12 rows of `dobert_2019`)
> lies inside the grid and receives a fixed weight of 1. Weights are
> still concentrated (interquartile range 0.92–0.93), because human
> footprint and precipitation differences remain small relative to their
> regional ranges. The exact regional extent and quantiles are still
> open for discussion
> ([\#816](https://github.com/ImperialCollegeLondon/ve_data_science/issues/816)).
>
> A potential sensitivity analysis is to increase the covariate weight
> assigned to human footprint if we want to exaggerate dissimilarity.
> This would make Maliau more dissimilar from disturbed habitats,
> including logged forests.
>
> I don’t think changing to another (dis)similarity index can circumvent
> this decision point. Euclidean and Mahalanobis distances, for example,
> also require some scaling to place all covariates in the same
> multivariate space.

#### Weighted versus unweighted scores

We take the same pointwise scores from the previous section and compare
their unweighted means with weighted means. For group $`g`$, the
weighted metrics are

``` math
\mathrm{MAE}_{g,w} =
\frac{\sum_{k \in g} w_k \mathrm{AE}_k}{\sum_{k \in g} w_k},\qquad
\mathrm{MSE}_{g,w} =
\frac{\sum_{k \in g} w_k \mathrm{SE}_k}{\sum_{k \in g} w_k},\qquad
\mathrm{MAPE}_{g,w} =
\frac{\sum_{k \in g} w_k \mathrm{APE}_k}{\sum_{k \in g} w_k}.
```

Thus, the Gower-based similarity weight affects each pointwise score’s
contribution to its group’s mean; it does not replace the pointwise
score. We can repeat this step if we change the normalisation range of
Gower.

``` r
scores_weighted <-
  scores |>
  left_join(
    validation_database |> select(all_of(forecast_unit), weight),
    by = forecast_unit,
    relationship = "one-to-one",
    unmatched = "error"
  )

summarise_weighted_scores <- function(scores, by) {
  scores |>
    group_by(across(all_of(by))) |>
    summarise(
      across(
        c(MAE = ae_point, MSE = se_point, MAPE = ape),
        list(
          unweighted = mean,
          weighted = \(x) weighted.mean(x, weight)
        )
      ),
      .groups = "drop"
    )
}

weighted_summary_variables <-
  summarise_weighted_scores(scores_weighted, "var_canonical")
weighted_summary_groups <-
  summarise_weighted_scores(scores_weighted, "element")

score_order <- c("MAE", "MSE", "MAPE")

weighted_summary_variables_long <-
  weighted_summary_variables |>
  left_join(
    distinct(scores, var_canonical, element),
    by = "var_canonical",
    relationship = "one-to-one"
  ) |>
  pivot_longer(
    -c(var_canonical, element),
    names_to = c("score", "weighting"),
    names_sep = "_"
  ) |>
  pivot_wider(names_from = weighting) |>
  mutate(score = factor(score, levels = score_order))

weighted_summary_groups_long <-
  weighted_summary_groups |>
  pivot_longer(
    -element,
    names_to = c("score", "weighting"),
    names_sep = "_"
  ) |>
  pivot_wider(names_from = weighting) |>
  mutate(score = factor(score, levels = score_order))

ggplot(
  weighted_summary_variables_long,
  aes(unweighted, weighted, colour = element)
) +
  geom_abline(linetype = "dashed", colour = "grey60") +
  geom_point(alpha = 0.7, size = 2.5) +
  geom_text_repel(
    aes(label = var_canonical),
    size = 2.5,
    colour = "grey30",
    segment.colour = "grey70",
    show.legend = FALSE
  ) +
  geom_point(
    data = weighted_summary_groups_long,
    aes(fill = element),
    shape = 21,
    size = 5,
    colour = "black",
    stroke = 1
  ) +
  geom_text_repel(
    data = weighted_summary_groups_long,
    aes(label = element),
    colour = "black",
    show.legend = FALSE
  ) +
  scale_x_log10() +
  scale_y_log10() +
  facet_wrap(vars(score), scales = "free") +
  labs(x = "Unweighted score", y = "Weighted score", colour = "Element") +
  guides(fill = "none") +
  theme_bw() +
  theme(panel.grid.minor = element_blank(), legend.position = "bottom")
```

![](weighted-scores-1.png)

Even with regional bounds, the weights vary only modestly, so the
weighted scores remain within about 2.5% of the unweighted scores and
weighting does not reorder the variables. This is a property of the
current weights rather than evidence that weighting is unimportant in
general. The main value of this section is therefore the workflow itself
— joining weights onto pointwise scores and re-aggregating with
`weighted.mean()` — which we can reuse once weights feed into
calibration. It also reveals that the weight normalisation range
requires a group discussion.
