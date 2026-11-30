# Towards cross-module validation metrics

Lai, Hao Ran
2026-12-01

## Abstract

## Background

We need to choose a standard set of validation metrics across VE modules
to compare results. While it’s easy to select metrics for a single
variable, it’s much harder for multiple variables or multiple modules
because of their vastly different scales. This report focuses on the
latter problem.

I will refer to “validation metrics” more formally as “scores” from
hereon.

Scoring validations is the last step in the validation workflow.
Ideally, this step fulfils the following criteria: - Builds on published
packages: less bespoke, less error-prone, more established - The
packages can flexibly extend from point forecast to distributional
forecast: we are doing point forecast (scoring point predictions to
point observations), but VE is slightly stochastic, so we want the
flexibility in case we want to score sample predictions to point
observations - Scores should be **proper**, if not strictly proper

> [!NOTE]
>
> ### What is a proper score?
>
> A point forecast can represent different things: the average
> prediction (mean), the middle prediction (median), or a so-called
> $\beta$-median. The score must match what the forecast represents.
> Each score is **proper** for its matching forecast summary. This means
> that, on average, the score is lowest when forecasts report that
> summary of the predictive distribution. For example, a score designed
> for the mean rewards forecasting the mean — not the median. Otherwise,
> comparisons are misleading.
>
> Must we use a score that is proper? No, but over the past few years I
> am seeing a trend in ecology that picks up such a criterion from more
> mature fields, such as metereology and epidemiology. I think limiting
> ourselves to proper scores future-proofs our work.

These criteria led me to the R package
[`scoringutils`](https://epiforecasts.io/scoringutils/), which builds on
the trusted `scoringRules` package. This family of packages contain
scores that are based on the body of work by Tilmann Gneiting et
al. (e.g., [Gneiting and Raftery
2007](https://doi.org/10.1198/016214506000001437) and [Gneiting
2011](https://doi.org/10.1198/jasa.2011.r10138)), making them highly
defensible.

For point forecasts, the `scoringutils` package defaults to three
scores:

| Score | Formula | Appropriate point forecast | Interpretation |
| ---- | ---- | ---- | ---- |
| Absolute error (AE) | $\lvert y - \hat{y} \rvert$ | Predictive median | Error in the same units as the observation. |
| Squared error (SE) | $(y - \hat{y})^2$ | Predictive mean | Error in squared units; penalises large errors more strongly. |
| Absolute percentage error (APE) | $\lvert y - \hat{y} \rvert / \lvert y \rvert$ | Predictive $\beta$-median with $\beta = -1$ | Relative error; undefined when the observation is zero. Multiply by 100 to express as a percentage. Can become large when the observation is close to zero. |

Here, $y$ is the observation and $\hat{y}$ is the prediction. Lower
scores are better (negative orientation). The three scores complement
each other. Absolute error and squared error properly correspond to
predictive median and mean, respectively; median is robust against
skewed predictive distribution, whereas mean is analytically related to
the sum. We include absolute percentage error to the mix to account for
scale differences among variables, because this score relativises by
$y$.

> [!NOTE]
>
> ### What about other relative scores?
>
> There are several scores that are log-transformed, relativised,
> standardised (by scales), or normalised (by range). For now, I settled
> on the absolute percentage error because I haven’t been able to find
> any other that are proper. These not-sure-if-proper scores include the
> normalised RMSE, standardised RMSE (which I have personally used in
> [this study](https://doi.org/10.1111/ele.13784)), RMSE or MAE after
> log-transformation (which does not work for all VE data variables due
> to non-positive values).

## Workflow and Results

Here I focus on the soil–litter validation database before we have a
cross-module database. The database is a parquet format that you need to
get from Globus and read as follow:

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
- `var_canonical`: standardised name following VE convention
- `unit_canonical`: harmonised unit
- `value_canonical`: harmonised observed value
- `value_VE_q50`: harmonised predictive median
- `value_VE_mean`: harmonised predictive mean
- `value_VE_med_neg1`: harmonised predictive $\beta$-median
- `weight`: weightage ranging \[0, 1\] (more on this later)

### Unweighted scores

First we calculate the unweighted scores. I have also prototyped a
weightage workflow that weights each validation data points by their
similarity to the `maliau_2` scenario, but let’s leave it to the next
section. (I think we need to explore weightage ASAP because validation
benefits calibration, which also needs weightage.)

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
  # calculate each default score for point forecase and combine them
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
`ae_point` (absolute error), `se_point` (square error) and `ape`
(absolute percentage error) columns. Note that there are some NAs in the
APE column due to non-positive predictions — this is a limitation of the
relative score worth discussing.

> [!NOTE]
>
> There are 11 of 3750 rows with NA `value_VE_med_neg1`
> ($\beta$-median). All are `soil_respiration` from `riutta_2021`, and
> every `riutta_2021` soil-respiration row is affected. The cause is
> exact zeros in the VE `soil_respiration` output. I am not sure if we
> should simply remove these zero observations.

Next, we summarise scores by variable. I also summarised scores by
elements (C, N and P) to show that scores can be summarised / aggregated
at any level, including of course the module level when we eventually
have a cross-module validation database. We will take the mean per
group, so we score each group by the mean absolute error (MAE), mean
square error (MSE), and mean absolute percentage error (MAPE).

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

Quick look at the variable-level summary:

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

And quick look at the element-level summary:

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

Note how the variables vary widely in MAE and MSE due to very different
measurement scales, but much less so with the relativised MAPE. This is
more obvious with the element-level summary, where carbon (C) scores
have a much higher magnitudes than N and P, as expected from the much
higher amount of C in the soil. Note also that MAPE is prone to `Inf`
and `NA` results due to `NA` pointwise scores.

Because MAE and MSE carry each variable’s units, their raw values are
not very comparable. Instead, I rank the variables within each score (1
= best) and check how well the rankings agree. Ranking also keeps the
`Inf` MAPE values (tied as worst); the `NA` MAPE of `soil_respiration`
is dropped from MAPE comparisons. The upper panels show Spearman’s
$\rho$ (Pearson correlation of the ranks); the lower panels show the
ranks against the 1:1 line.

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
> vector of errors $e = y - \hat{y}$, two exact identities hold:
>
> - $\text{RMSE}^2 = \text{MAE}^2 + \text{SD}(\lvert e \rvert)^2$, a
>   right triangle with MAE and $\text{SD}(\lvert e \rvert)$ as the legs
>   and RMSE as the hypotenuse. The angle encodes MAE/RMSE, which
>   indicates how heavy-tailed the errors are.
> - $\text{MAPE} = \text{MAE}/H + \text{Cov}(\lvert e \rvert, 1/\lvert y \rvert)$,
>   where $H$ is the harmonic mean of $\lvert y \rvert$. After scaling by $H$,
>   all three scores are unitless and fit on one plot.
>
> However, both identities need all three scores to use the same point
> forecast. Here, each score uses its own proper forecast: the median
> for AE, the mean for SE, and the $\beta$-median for APE. A combined
> diagram would therefore be only approximate. On this database, the gap
> was under 1% for MSE for most variables, but up to 15% for MAPE. The
> harmonic mean is also undefined for zero observations. We keep proper
> scores, so I did not pursue this diagram further.

### Weighted scores

Each validation data point also carries a prototype `weight` in \[0, 1\] that
captures how similar the source dataset is to the `maliau_2` scenario. As such,
a weighted mean score approximates how the model would fair if validation data
were drawn only from
[Maliau-like conditions](https://github.com/ImperialCollegeLondon/ve_data_science/blob/main/analysis/soil/validation/notes/marginal_validation.md#define-maliau-like).

#### How the weights are built

The weights come from
`analysis/soil/validation/weigh_validation_database.R` (and a few
upstream scripts; they will be streamlined soon).

> [!WARNING]
>
> This set of scripts have been somewhat optimised for speed, but their
> spatial extractions take a few minutes to run. That said, this is an
> one-off calculation, so it’s not a big deal. For calibration, it won’t
> be a repeated computation.

Both the validation data points and the `maliau_2` grids are profiled
with four covariates: elevation, human footprint index, monthly
precipitation and topsoil organic carbon. These are candidate covariates
for demonstration, we can decide on the final set later. They are meant
to capture *orthogonal* characteristics of the scenario site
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
> main reasons. First is about double counting: with equal covariate
> weights, the similarity metrics adds up covariate differences, so two
> strongly correlated covariates would count the same environmental
> gradient twice. Second is to capture the multifaceted nature of the
> sites, for example omiting human disturbance would risk classifying a
> humid old-growth and humid old-palm plantation as similar.
>
> I checked orthogonality with a pairs plot of the environmental space.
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
> correlated. Pooled, the largest correlations are
> elevation–precipitation ($\rho = 0.49$) and human footprint–topsoil
> SOC ($\rho = -0.47$). The pooled variance inflation factors are all
> below 1.4, and the first principal component explains only 39% of the
> variance, so no covariate is redundant.
>
> The validation data points (grey) cover the `maliau_2` grid cells
> (black) in elevation, precipitation and topsoil SOC. Human footprint
> is the exception: every Maliau cell has a footprint of about 1.3–1.6,
> but 98% of the validation profiles have a footprint above 3, so most
> validation sites are more disturbed than `maliau_2`.

Next, each validation profile is then compared with every `maliau_2`
grid-cell profile using a Gower distance, with equal covariate weights.
The similarity weight is 1 minus the mean Gower distance to all Maliau
grid cells, and locations inside or on the `maliau_2` grid receive a
fixed weight of 1. This is open for discussion.

> [!NOTE]
>
> ### Why Gower distance
>
> The Euclidean or Mahalanobis distance are good candidates, but Gower
> distance handles continuous and categorical covariates in the same
> calculation, each scaled to its own range. Such a flexibility matters
> here because future covariate sets may mix continuous variables
> (e.g. elevation, precipitation) with categorical ones (e.g. soil type,
> land-use class) without needing a separate distance metric per
> variable type.
>
> # Scaling decision
>
> Gower distance normalises each covariate difference by that
> covariate’s range; here the ranges come from fixed global bounds.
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
>      1 burslem_2025      300             0      0.966         0.974      0.975
>      2 dobert_2019       594            12      0.938         0.977      1    
>      3 drewer_2019       112             0      0.960         0.967      0.976
>      4 drewer_2019_1a     94             0      0.972         0.973      0.974
>      5 drewer_2019_1b   1208             0      0.969         0.972      0.975
>      6 drewer_2019_b    1343             0      0.960         0.967      0.976
>      7 elias_2020         60             0      0.973         0.976      0.978
>      8 miyamoto_2015       3             0      0.960         0.960      0.960
>      9 nottingham_2021    14             0      0.969         0.969      0.969
>     10 riutta_2021        22             0      0.954         0.976      0.994
>
> Every dataset has weights between about 0.94 and 1, and only one
> location (12 rows of `dobert_2019`) lies inside the grid. The main
> reason for this narrow spread is the global bounds. Maliau and the
> validation sites together span only 5–22% of each global covariate
> range, so every covariate difference is divided by a range 5–20 times
> wider than the spread we actually observe. Even Maliau grid cells
> compared with each other have a mean Gower distance of only about
> 0.007. I kept global bounds because they keep weights comparable
> across validation databases, but the choice is still open
> ([\#816](https://github.com/ImperialCollegeLondon/ve_data_science/issues/816)).
>
> As a sensitivity check (not shown), I replaced the global bounds with
> the observed range of the Maliau and validation profiles. The weights
> then spread to about 0.60–0.94, but the weighted MAPE (on finite
> pointwise APE) still shifted by less than 3 percentage points for most
> variables. The exception was N<sub>2</sub>O emission, which shifted by
> about 18 percentage points against a MAPE of several hundred percent.
> So tighter bounds alone do not make the weighting matter much: all
> validation sites are environmentally similar to Maliau on these four
> covariates.

#### Weighted versus unweighted scores

We take the same pointwise scores from the previous section and compare
their unweighted mean (MAE, MSE, MAPE as before) against the weighted
mean, using `weight` as the weighting vector. `MAE_diff`, `MSE_diff` and
`MAPE_diff` are the weighted minus unweighted score; positive values
mean the model scores worse at Maliau-like sites, negative values mean
it scores better there.

``` r
scores_weighted <-
  scores |>
  left_join(
    validation_database |> select(all_of(forecast_unit), weight),
    by = forecast_unit,
    relationship = "one-to-one",
    unmatched = "error"
  )

stopifnot(!anyNA(scores_weighted$weight))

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
    ) |>
    mutate(
      MAE_diff = MAE_weighted - MAE_unweighted,
      MSE_diff = MSE_weighted - MSE_unweighted,
      MAPE_diff = MAPE_weighted - MAPE_unweighted
    )
}

weighted_summary_variables <-
  summarise_weighted_scores(scores_weighted, "var_canonical")
weighted_summary_groups <-
  summarise_weighted_scores(scores_weighted, "element")

weighted_summary_groups
```

```text
# A tibble: 3 × 10
  element MAE_unweighted MAE_weighted MSE_unweighted  MSE_weighted
  <chr>            <dbl>        <dbl>          <dbl>         <dbl>
1 C            102.         102.       388147.       389502.      
2 N              4.44         4.43        919.          920.      
3 P              0.00602      0.00604       0.000656      0.000658
# ℹ 5 more variables: MAPE_unweighted <dbl>, MAPE_weighted <dbl>,
#   MAE_diff <dbl>, MSE_diff <dbl>, MAPE_diff <dbl>
```

Quick look at the element-level summary above, and the variable-level
summary below:

``` r
weighted_summary_variables
```

```text
# A tibble: 15 × 10
   var_canonical         MAE_unweighted MAE_weighted MSE_unweighted MSE_weighted
   <chr>                          <dbl>        <dbl>          <dbl>        <dbl>
 1 dissolved_phosphorus      0.0125          1.25e-2       1.36e- 3     1.36e- 3
 2 soil_n_pool_ammonium…     0.00000851      8.50e-6       1.54e- 9     1.54e- 9
 3 soil_n_pool_inorgani…     0.000838        8.38e-4       1.15e- 6     1.15e- 6
 4 soil_n_pool_nitrate_…     0.00000254      2.54e-6       1.49e-11     1.49e-11
 5 soil_nitrous_oxide_e…     0.00000133      1.33e-6       1.35e-11     1.34e-11
 6 soil_p_pool_labile_p…     0.00000284      2.84e-6       1.54e-11     1.54e-11
 7 soil_respiration          0.00366         3.66e-3       1.35e- 5     1.35e- 5
 8 soil_respiration_CO2…     0.00314         3.14e-3       1.47e- 5     1.47e- 5
 9 soil_respiration_CO2…     0.416           4.16e-1       1.86e- 1     1.86e- 1
10 total_soil_c_per_area     4.33            4.33e+0       2.58e+ 1     2.59e+ 1
11 total_soil_c_per_mass     4.08            4.08e+0       8.94e+ 1     8.96e+ 1
12 total_soil_c_per_vol…  2058.              2.06e+3       7.85e+ 6     7.89e+ 6
13 total_soil_n_per_mass     0.211           2.11e-1       1.90e- 1     1.91e- 1
14 total_soil_n_per_vol…    25.1             2.50e+1       5.21e+ 3     5.19e+ 3
15 total_soil_p_per_mass     0.000145        1.45e-4       4.17e- 8     4.18e- 8
# ℹ 5 more variables: MAPE_unweighted <dbl>, MAPE_weighted <dbl>,
#   MAE_diff <dbl>, MSE_diff <dbl>, MAPE_diff <dbl>
```

> [!NOTE]
>
> ### NA and Inf propagate the same way as in the unweighted summary
>
> `weighted.mean()` propagates `NA` exactly like `mean()`, so the
> `soil_respiration` row stays `NA` (the same `riutta_2021`
> zero-observation issue noted earlier) and the two variables with `Inf`
> MAPE stay `Inf`. This is why the C and N element-level rows are
> `NA`/`Inf` for MAPE even though most of their constituent variables
> are finite — one affected variable is enough to contaminate the whole
> group.

Because the weights barely vary (see above), the weighted scores barely
move: `MAE_diff` and `MSE_diff` are negligible relative to the
unweighted magnitudes, and `MAPE_diff` (the scale-free score, finite for
12 of 15 variables) is below 0.2 percentage points everywhere. The plot
below ranks variables by this shift.

> [!NOTE]
>
> ### Why near-constant weights cannot move the scores
>
> For pointwise scores $x_i$ and weights $w_i$, the weighted minus
> unweighted mean is exactly
>
> $$ \frac{\sum_i w_i x_i}{\sum_i w_i} - \bar{x} = \frac{\text{Cov}(w, x)}{\bar{w}}, $$
>
> where $\text{Cov}$ is the population covariance. The difference is
> small when weights barely vary or when they are unrelated to the
> scores. Here the weights have a standard deviation of only about
> 0.005, so the covariance, and therefore every `_diff` column, is close
> to zero regardless of how large the errors are.

``` r
weighted_summary_variables |>
  filter(is.finite(MAPE_diff)) |>
  mutate(var_canonical = fct_reorder(var_canonical, MAPE_diff)) |>
  ggplot(aes(MAPE_diff, var_canonical)) +
  geom_vline(xintercept = 0, colour = "grey60") +
  geom_point(size = 2.5) +
  labs(x = "MAPE (weighted \u2212 unweighted)", y = NULL) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())
```

![](weighted-mape-diff-1.png)

None of the variables flip sign by more than a fraction of a percentage
point, so weighting does not reorder variables here. This is a property
of the current weights rather than evidence that weighting is
unimportant in general: a weighting with more contrast between datasets
(e.g. with the spatial-distance decay planned in \#853) would pull the
weighted scores further from the unweighted ones. The main value of this
section is therefore the workflow itself — joining weights onto
pointwise scores and re-aggregating with `weighted.mean()` — which we
can reuse once weightage feeds into calibration as flagged in the
previous section.

### Where do the errors come from?

The scores tell us *which* variables score badly, but not *why*. To
decide next steps, we want to know whether a bad score comes from the
data (a harmonisation or variable-mapping gap), from the model (a bias
or missing variability), or from how far ahead VE is forecasting.

I first tried a regression tree of pointwise error on continuous
covariates that can be joined back to `scores`: forecast horizon (years
from the `maliau_2` simulation start to the observation), observation
window length, environmental distance to Maliau (`mean_distance`), and
VE predictive spread. The tree explained about 80% of the variance, but
each leaf was essentially one dataset–variable pair, because these
covariates are nearly constant within a dataset. The tree therefore
relabelled datasets rather than revealing new structure, so I replaced
it with a direct diagnostic per dataset–variable pair:

- **Bias**: median of $\log_{10}(\hat{y}_{q50} / y)$. A value of $-1$
  means VE is ten times too low. APE cannot show this because it
  saturates at 1 for any under-prediction, so it cannot separate a
  2-fold from a 1000-fold miss. The absolute log error is still
  consistent for the predictive median, because the median is unchanged
  by a log transform.
- **Dispersion**: $\log_{10}$ of the observed 5–95% range across data
  points divided by the median VE 5–95% range (spread across grid cells
  and time steps in the matched window). A value above 0 means the
  observations vary more than VE does.

``` r
# start_date of data/scenarios/maliau/maliau_2/config/config.toml
simulation_start <- as.POSIXct("2010-01-01", tz = "UTC")

error_diagnosis <-
  validation_database |>
  # log ratios need positive observations; this drops N2O uptake and a few
  # zero fluxes
  filter(value_canonical > 0) |>
  summarise(
    n = n(),
    bias = median(log10(value_VE_q50 / value_canonical)),
    dispersion = log10(
      diff(quantile(value_canonical, c(0.05, 0.95))) /
        median(value_VE_q95 - value_VE_q05)
    ),
    horizon_years = median(
      time_length(
        time_start + (time_end - time_start) / 2 - simulation_start,
        "years"
      )
    ),
    .by = c(dataset, var_canonical)
  ) |>
  left_join(distinct(scores, var_canonical, element), by = "var_canonical") |>
  arrange(bias)

error_diagnosis
```

```text
# A tibble: 20 × 7
   dataset         var_canonical      n    bias dispersion horizon_years element
   <chr>           <chr>          <int>   <dbl>      <dbl>         <dbl> <chr>  
 1 nottingham_2021 soil_respirat…    14 -2.80        1.85           6.06 C      
 2 elias_2020      total_soil_n_…    20 -2.71        3.14           6.71 N      
 3 dobert_2019     dissolved_pho…   297 -2.53        3.37           3.08 P      
 4 elias_2020      total_soil_c_…    20 -2.44        3.27           6.71 C      
 5 riutta_2021     soil_respirat…    11 -2.42        1.26           5.09 C      
 6 drewer_2019_1b  soil_respirat…   298 -2.20        1.68           7.37 C      
 7 drewer_2019     total_soil_n_…    56 -1.96        2.47           6.00 N      
 8 drewer_2019_b   soil_respirat…   672 -1.81        1.50           6.00 C      
 9 drewer_2019     total_soil_c_…    56 -1.53        2.46           6.00 C      
10 drewer_2019_1b  soil_n_pool_n…   298 -0.957       2.10           7.37 N      
11 drewer_2019_1b  soil_n_pool_a…   302 -0.698       1.91           7.37 N      
12 miyamoto_2015   soil_n_pool_i…     3 -0.614       1.35           4.45 N      
13 dobert_2019     total_soil_n_…   297 -0.221       0.688          3.08 N      
14 burslem_2025    soil_p_pool_l…   300 -0.176       0.447          6.79 P      
15 drewer_2019_1a  total_soil_n_…    47 -0.0584      0.300          7.37 N      
16 riutta_2021     total_soil_c_…    11  0.232       0.236          5.09 C      
17 drewer_2019_1b  soil_nitrous_…   295  0.242       0.790          7.37 N      
18 drewer_2019_b   soil_nitrous_…   596  0.373       1.01           6.00 N      
19 drewer_2019_1a  total_soil_c_…    47  0.489       0.219          7.37 C      
20 elias_2020      total_soil_p_…    20  0.638       0.237          6.71 P      
```

``` r
error_diagnosis |>
  ggplot(aes(bias, dispersion, colour = element)) +
  annotate(
    "rect",
    xmin = -1,
    xmax = 1,
    ymin = -Inf,
    ymax = Inf,
    fill = "grey90"
  ) +
  geom_vline(xintercept = 0, colour = "grey60") +
  geom_hline(yintercept = 0, colour = "grey60") +
  geom_point(aes(size = n)) +
  geom_text_repel(
    aes(label = paste(var_canonical, dataset, sep = "\n")),
    size = 2.5,
    lineheight = 0.8,
    show.legend = FALSE
  ) +
  scale_size_area(max_size = 5) +
  labs(
    x = "Bias: median log10(VE / observed)",
    y = "Dispersion: log10(observed range / VE range)"
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())
```

![](error-diagnosis-plot-1.png)

The grey band marks bias within one order of magnitude. Points outside
it split into two kinds of gap:

- **Data gaps (harmonisation).** The same variable disagrees by more
  than an order of magnitude between datasets, even though VE predicts
  similar values for both: `total_soil_c_per_mass` and
  `total_soil_n_per_mass` (`drewer_2019_1a` vs `elias_2020`), and
  `total_soil_n_per_volume` (`dobert_2019` vs `drewer_2019`). The
  observed medians for `elias_2020` (C about 10, N about 0.66 kg
  kg<sup>-1</sup>) and for `drewer_2019` C (about 1360 kg
  m<sup>-3</sup>) are physically impossible, but they look plausible as
  percentages. I suspect `unit_original` is wrong for these datasets.
  They also sit high on the dispersion axis because a scale error
  inflates the observed range as well.
- **Model or mapping gaps.** Soil respiration is about 60–600 times too
  low in all four independent datasets, in three different source units.
  Because the datasets agree with each other, the problem is probably on
  the VE side (the respiration output or its conversion to canonical
  units). `dissolved_phosphorus` (`dobert_2019`) is about 300 times too
  low; its source variable is `soilP`, which may be extractable soil P
  rather than P in soil solution.

Inside the grey band, nearly every point has dispersion above 0.
Observed variation is up to about 100 times the VE spread for inorganic
N pools, and about 10 times for N2O. Most validation points fall outside
the `maliau_2` grid, so VE predictions pool all cells and cannot
reproduce plot-level heterogeneity. This is a model gap in variability
rather than in the mean, and it inflates every score regardless of bias.

Forecast horizon ranges from about 3 to 7.4 years, but each dataset has
a single horizon (except `drewer_2019_1b`, which spans about one year of
sampling), so horizon is confounded with dataset. I see no trend of
absolute bias with horizon, but the database cannot test it yet. The
same applies to `mean_distance`, which spans a narrow range (see the
weighted scores section).

Suggested next steps, in order:

1. Check `unit_original` for `elias_2020` and `drewer_2019` total C and
   N, then rebuild the database and rescore. This is cheap and changes
   the C and N element-level scores substantially.
2. Trace the VE soil respiration output through to `kg m-2 day-1` to
   separate a conversion bug from a genuine model bias.
3. Confirm the variable mapping of `dobert_2019` `soilP` to
   `dissolved_phosphorus`.
4. Rerun scoring after these fixes and revisit under-dispersion of N
   pools and N2O, for example by running VE on grids that cover the
   validation sites.
5. To test forecast horizon, rerun `maliau_2` with shifted start dates
   so the same observations are scored at different horizons.
