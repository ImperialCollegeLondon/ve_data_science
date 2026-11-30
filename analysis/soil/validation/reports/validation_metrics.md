---
jupyter:
  jupytext:
    cell_metadata_filter: all,-trusted
    notebook_metadata_filter: settings,mystnb,language_info,ve_data_science,-jupytext.text_representation.jupytext_version
    text_representation:
      extension: .md
      format_name: markdown
      format_version: '1.3'
  kernelspec:
    display_name: Python 3 (ipykernel)
    language: python
    name: python3
    path: C:\Users\User\AppData\Local\Python\pythoncore-3.14-64\share\jupyter\kernels\python3
title: "Cross-module validation metrics"
author: Lai, Hao Ran
date: last-modified
format: gfm
execute:
  warning: false
  message: false
---

## Background

We need to choose a standard set of validation metrics across VE modules to
compare results. While it's easy to select metrics for a single variable, it's
much harder for multiple variables or multiple modules because of their vastly
different scales. This report focuses on the latter problem.

I will refer to "validation metrics" more formally as "scores" from hereon.

Scoring validations is the last step in the validation workflow. Ideally, this
step fulfils the following criteria:

- Builds on published packages: less bespoke, less error-prone, more established
- The packages can flexibly extend from point forecast to distributional
  forecast: we are doing point forecast (scoring point predictions to point
  observations), but VE is slightly stochastic, so we want the flexibility in
  case we want to score sample predictions to point observations
- Scores should be **proper**, if not strictly proper

::: {.callout-note}

## What is a proper score?

A point forecast can represent different things: the average prediction (mean),
the middle prediction (median), or a so-called $\beta$-median. The score must
match what the forecast represents. Each score is **proper** for its matching
forecast summary. This means that, on average, the score is lowest when
forecasts report that summary of the predictive distribution. For example, a
score designed for the mean rewards forecasting the mean --- not the median.
Otherwise, comparisons are misleading.

Must we use a score that is proper? No, but over the past few years I am seeing
a trend in ecology that picks up such a criterion from more mature fields, such
as metereology and epidemiology. I think limiting ourselves to proper scores
future-proofs our work.
:::

These criteria led me to the R package
[`scoringutils`](https://epiforecasts.io/scoringutils/), which builds on the
trusted `scoringRules` package. This family of packages contain scores that are
based on the body of work by Tilmann Gneiting et al. (e.g.,
[Gneiting and Raftery 2007](https://doi.org/10.1198/016214506000001437) and
[Gneiting 2011](https://doi.org/10.1198/jasa.2011.r10138)), making them highly
defensible.

For point forecasts, the `scoringutils` package defaults to three scores:

| Score | Formula | Appropriate point forecast | Interpretation |
| --- | --- | --- | --- |
| Absolute error (AE) | $\lvert y - \hat{y} \rvert$ | Predictive median | Error in the same units as the observation. |
| Squared error (SE) | $(y - \hat{y})^2$ | Predictive mean | Error in squared units; penalises large errors more strongly. |
| Absolute percentage error (APE) | $\lvert y - \hat{y} \rvert / \lvert y \rvert$ | Predictive $\beta$-median with $\beta = -1$ | Relative error; undefined when the observation is zero. Multiply by 100 to express as a percentage. Can become large when the observation is close to zero. |

Here, $y$ is the observation and $\hat{y}$ is the prediction. Lower scores are
better (negative orientation). The three scores complement each other. Absolute
error and squared error properly correspond to predictive median and mean,
respectively; median is robust against skewed predictive distribution, whereas
mean is analytically related to the sum. We include absolute percentage error to
the mix to account for scale differences among variables, because this score
relativises by $y$.

::: {.callout-note}

## What about other relative scores?

There are several scores that are log-transformed, relativised, standardised (by
scales), or normalised (by range). For now, I settled on the absolute percentage
error because I haven't been able to find any other that are proper. These
not-sure-if-proper scores include the normalised RMSE, standardised RMSE (which
I have personally used in [this study](https://doi.org/10.1111/ele.13784)), RMSE
or MAE after log-transformation (which does not work for all VE data variables
due to non-positive values).
:::

### Workflow and Results

Here I focus on the soil--litter validation database before we have a
cross-module database. The database is a parquet format that you need to get
from Globus and read as follow:

```text {r}
#| label: setup

library(arrow)
library(tidyverse)
library(scoringutils)
library(rpart)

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

Examining the first few rows of `validation_database`, the key columns are:

- `dataset`: dataset ID
- `ID`: unique ID per data point
- `var_canonical`: standardised name following VE convention
- `unit_canonical`: harmonised unit
- `value_canonical`: harmonised observed value
- `value_VE_q50`: harmonised predictive median
- `value_VE_mean`: harmonised predictive mean
- `value_VE_med_neg1`: harmonised predictive $\beta$-median
- `weight`: weightage ranging [0, 1] (more on this later)

#### Unweighted scores

First we calculate the unweighted scores. I have also prototyped a weightage
workflow that weights each validation data points by their similarity to the
`maliau_2` scenario, but let's leave it to the next section. (I think we need to
explore weightage ASAP because validation benefits calibration, which also needs
weightage.)

```text {r}
#| label: score-point-forecasts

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

```text {r}
#| label: pointwise-scores
scores
```

The `scoringutils` package returns a `datatable` object, which shows the first
and last five rows by default. Our three validation scores are the `ae_point`
(absolute error), `se_point` (square error) and `ape` (absolute percentage
error) columns. Note that there are some NAs in the APE column due to
non-positive predictions --- this is a limitation of the relative score worth
discussing.

::: {.callout-note}
There are 11 of 3750 rows with NA `value_VE_med_neg1` ($\beta$-median). All are
`soil_respiration` from `riutta_2021`, and every `riutta_2021` soil-respiration
row is affected. The cause is exact zeros in the VE `soil_respiration` output.
:::

Next, we summarise scores by variable. I also summarised scores by elements (C,
N and P) to show that scores can be summarised / aggregated at any level,
including of course the module level when we eventually have a cross-module
validation database. We will take the mean per group, so we score each group by
the mean absolute error (MAE), mean square error (MSE), and mean absolute
percentage error (MAPE).

::: {.callout-note}

## Why not RMSE?

RMSE is monotonic to MSE, so both preserve the same ranks, but MSE is kept
because it averages per-observation scores so we have a consistent aggregation
operation across MAE, MSE and MAPE.
:::

```text {r}
#| label: summarise-scores

scores_summary_variables <-
  summarise_scores(scores, by = "var_canonical") |>
  rename(MAE = ae_point, MSE = se_point, MAPE = ape)
scores_summary_groups <-
  summarise_scores(scores, by = "element") |>
  rename(MAE = ae_point, MSE = se_point, MAPE = ape)
```

Quick look at the variable-level summary:

```text {r}
scores_summary_variables
```

And quick look at the element-level summary:

```text {r}
scores_summary_groups
```

Note how the variables vary widely in MAE and MSE due to very different
measurement scales, but much less so with the relativised MAPE. This is more
obvious with the element-level summary, where carbon (C) scores have a much
higher magnitudes than N and P, as expected from the much higher amount of C in
the soil. Note also that MAPE is prone to `Inf` and `NA` results due to `NA`
pointwise scores.

```text {r}
#| label: score-pairs

pairs(scores_summary_variables[, -1], log = "xy")
```

### Weighted scores

Weights give scores based on closeness to Maliau. Positive differences mean the
model scores worse at Maliau-like sites.

```text {r}
#| label: weighted-scores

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

```text {r}
#| label: weighted-summary-variables

weighted_summary_variables
```

#### Regression tree

Identify high-error variable combinations. Use raw scores.

```text {r}
#| label: regression-tree

tree <- rpart(
  ape ~ var_canonical,
  data = scores |> filter(is.finite(ape)),
  method = "anova",
  control = rpart.control(cp = 0.0001)
)

plot(tree, uniform = TRUE, margin = 0.1)
text(tree, use.n = TRUE, cex = 0.8)
```
