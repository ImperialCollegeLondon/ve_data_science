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
compare results. It is easy to select metrics for a variable, but much harder
when for multiple variables or multiple modules because of vastly different
scales. I focus on the latter problem here.

I will refer to "validation metrics" more formally as "scores" from hereon.

Scoring validations is the last step in the validation workflow. Ideally, this
step fulfils these criteria:

- Built on published packages: less bespoke, less error-prone, more established
- The package can flexibly extend from point forecast to distributional
  forecast: we are doing point forecast (scoring point predictions to point
  observations), but VE is slightly stochastic, so we want the flexibility in
  case we want to score sample predictions to point observations
- Scores should be **proper**, if not strictly proper (more on this later)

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

Here, $y$ is the observation and $\hat{y}$ is the point forecast. Lower scores
are better (negative orientation).

A point forecast can represent different things: the average prediction (mean),
the middle prediction (median), or a so-called $\beta$-median. The score must
match what the forecast represents. Each score is **proper** for its matching
forecast summary. This means that, on average, the score is lowest when
forecasts report that summary of the predictive distribution. For example, a
score designed for the mean rewards forecasting the mean --- not the median.
Otherwise, comparisons are misleading.

## Results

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
```

### Unweighted scores

`ID` is unique only within each dataset; `var_canonical` identifies targets. The
predictions used are the median for AE (Gneiting 2011), the mean for SE
(Gneiting 2011), and the $\beta$-median with $\beta = -1$ for APE (Gneiting
2011, Table 1).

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

Summarised `se_point` is MSE. RMSE is monotone in MSE, so it preserves ranks,
but MSE is kept because it averages per-observation scores.

```text {r}
#| label: summarise-scores

scores_summary_variables <- summarise_scores(scores, by = "var_canonical")
scores_summary_groups <- summarise_scores(scores, by = "element")

scores_summary_groups
```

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

```text {r}
#| label: weighted-summary-variables

weighted_summary_variables
```

### Regression tree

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
