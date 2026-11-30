# Cross-module validation metrics

Lai, Hao Ran
2026-11-30

## Background

We need to choose a standard set of validation metrics across VE modules
to compare results. It is easy to select metrics for a variable, but
much harder when for multiple variables or multiple modules because of
vastly different scales. I focus on the latter problem here.

I will refer to “validation metrics” more formally as “scores” from
hereon.

Scoring validations is the last step in the validation workflow.
Ideally, this step fulfils these criteria: - Built on published
packages: less bespoke, less error-prone, more established - The package
can flexibly extend from point forecast to distributional forecast: we
are doing point forecast (scoring point predictions to point
observations), but VE is slightly stochastic, so we want the flexibility
in case we want to score sample predictions to point observations -
Scores should be **proper**, if not strictly proper (more on this later)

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

Here, $y$ is the observation and $\hat{y}$ is the point forecast. Lower
scores are better (negative orientation).

A point forecast can represent different things: the average prediction
(mean), the middle prediction (median), or a so-called $\beta$-median.
The score must match what the forecast represents. Each score is
**proper** for its matching forecast summary. This means that, on
average, the score is lowest when forecasts report that summary of the
predictive distribution. For example, a score designed for the mean
rewards forecasting the mean — not the median. Otherwise, comparisons
are misleading.

## Results

``` r
library(arrow)
library(tidyverse)
library(scoringutils)
library(rpart)

validation_database <-
  open_dataset(
    here::here("data/derived/soil/validation/database_combined_weighted")
  ) |>
  collect()
```

### Unweighted scores

`ID` is unique only within each dataset; `var_canonical` identifies
targets. The predictions used are the median for AE (Gneiting 2011), the
mean for SE (Gneiting 2011), and the $\beta$-median with $\beta = -1$
for APE (Gneiting 2011, Table 1).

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
  score_point("value_VE_q50", "ae_point") |>
  left_join(score_point("value_VE_mean", "se_point"), by = forecast_unit) |>
  left_join(score_point("value_VE_med_neg1", "ape"), by = forecast_unit) |>
  mutate(
    element = case_when(
      str_detect(var_canonical, "(_c_|respiration)") ~ "C",
      str_detect(var_canonical, "(_n_|nitrous_oxide)") ~ "N",
      str_detect(var_canonical, "(_p_|phosphorus)") ~ "P"
    )
  )

stopifnot(!anyNA(scores$element))
```

Summarised `se_point` is MSE. RMSE is monotone in MSE, so it preserves
ranks, but MSE is kept because it averages per-observation scores.

``` r
scores_summary_variables <- summarise_scores(scores, by = "var_canonical")
scores_summary_groups <- summarise_scores(scores, by = "element")

scores_summary_groups
```

```text
   element     ae_point     se_point       ape
    <char>        <num>        <num>     <num>
1:       P 6.021679e-03 6.561508e-04 0.8654358
2:       N 4.435583e+00 9.193235e+02       Inf
3:       C 1.020188e+02 3.881472e+05        NA
```

``` r
pairs(scores_summary_variables[, -1], log = "xy")
```

![](score-pairs-1.png)

### Weighted scores

Weights give scores based on closeness to Maliau. Positive differences
mean the model scores worse at Maliau-like sites.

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
        c(ae_point, se_point, ape),
        list(
          unweighted = mean,
          weighted = \(x) weighted.mean(x, weight)
        )
      ),
      .groups = "drop"
    ) |>
    mutate(
      ae_diff = ae_point_weighted - ae_point_unweighted,
      se_diff = se_point_weighted - se_point_unweighted,
      ape_diff = ape_weighted - ape_unweighted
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
  element ae_point_unweighted ae_point_weighted se_point_unweighted
  <chr>                 <dbl>             <dbl>               <dbl>
1 C                 102.              102.            388147.      
2 N                   4.44              4.43             919.      
3 P                   0.00602           0.00604            0.000656
# ℹ 6 more variables: se_point_weighted <dbl>, ape_unweighted <dbl>,
#   ape_weighted <dbl>, ae_diff <dbl>, se_diff <dbl>, ape_diff <dbl>
```

``` r
weighted_summary_variables
```

```text
# A tibble: 15 × 10
   var_canonical       ae_point_unweighted ae_point_weighted se_point_unweighted
   <chr>                             <dbl>             <dbl>               <dbl>
 1 dissolved_phosphor…          0.0125            0.0125                1.36e- 3
 2 soil_n_pool_ammoni…          0.00000851        0.00000850            1.54e- 9
 3 soil_n_pool_inorga…          0.000838          0.000838              1.15e- 6
 4 soil_n_pool_nitrat…          0.00000254        0.00000254            1.49e-11
 5 soil_nitrous_oxide…          0.00000133        0.00000133            1.35e-11
 6 soil_p_pool_labile…          0.00000284        0.00000284            1.54e-11
 7 soil_respiration             0.00366           0.00366               1.35e- 5
 8 soil_respiration_C…          0.00314           0.00314               1.47e- 5
 9 soil_respiration_C…          0.416             0.416                 1.86e- 1
10 total_soil_c_per_a…          4.33              4.33                  2.58e+ 1
11 total_soil_c_per_m…          4.08              4.08                  8.94e+ 1
12 total_soil_c_per_v…       2058.             2064.                    7.85e+ 6
13 total_soil_n_per_m…          0.211             0.211                 1.90e- 1
14 total_soil_n_per_v…         25.1              25.0                   5.21e+ 3
15 total_soil_p_per_m…          0.000145          0.000145              4.17e- 8
# ℹ 6 more variables: se_point_weighted <dbl>, ape_unweighted <dbl>,
#   ape_weighted <dbl>, ae_diff <dbl>, se_diff <dbl>, ape_diff <dbl>
```

### Regression tree

Identify high-error variable combinations. Use raw scores.

``` r
tree <- rpart(
  ape ~ var_canonical,
  data = scores |> filter(is.finite(ape)),
  method = "anova",
  control = rpart.control(cp = 0.0001)
)

plot(tree, uniform = TRUE, margin = 0.1)
text(tree, use.n = TRUE, cex = 0.8)
```

![](regression-tree-1.png)
