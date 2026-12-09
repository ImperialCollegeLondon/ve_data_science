# What an ideal VE validation looks like: soil--litter perspectives

Hao Ran Lai, Jacob Cook

7 December 2026

> [!NOTE]
> The data team discussed to each write what an idea validation workflow looks
> like, to communicate goals and rule out unfeasible parts.

Two ideal aspects of validation that we probably won't have, but are good to
think about:

1. **Alternative models** to compare against VE
2. A **"gold standard" validation dataset** with known initial values and
   repeated temporal observations

## Alternative models

Validation requires validation scores ("metrics" in our terms). But when you
obtain a score of 0.1, what does it mean? Is 0.1 high or low? This is a
long-standing problem in ecology: we lack a null model (e.g., is an $R^2$ of 0.2
high or low?) More specifically to VE, we lack a baseline model to compare VE's
scores.

Ideally, we compare VE to the same outputs from alternative or predecessor
model, such as the Millenial, Madingley, T and P models. For example, if soil
carbon accuracy of VE is 0.1 compared to Millenial with an accuracy of 0.05,
then we could conclude that VE is more accurate than the Millenial. However, we
immediately face some challenges because these models:

- do not use the same input data
- do not share the same spatiotemporal properties
- use different definitions of state variables, pools, constants etc.
- do not exist in a form where you can just run them

Other more naive alternatives exist, such as a random drift model. Comparing VE
against a random noise model (e.g., initialise with the same input data and
constants, but let all processes drift randomly) can tell use whether VE
predictions are more or less accurate than random, but setting up a random drift
model still does not feel trivial as it sounds.

Or, we could compare to static-mode models, but VE's static mode is not 100%
biologically meaningful. There are ways to make static mode more meaningful
(basically track down good time-varying estimates for all the exchanges with
other modules), but that would be a huge data gathering task, and we strongly
suspect that a lot of the exchange variables (e.g. animal consumption of soil)
will have big data gaps.

When we have a neutral-model extension later, we could compare non-neutral to
neutral, but the neutral extension is still a VE model, so this is still not an
independent comparison.

> [!WARNING]
> Even if we are able to compare VE to other mechanistic models, we should be
> careful when comparing their prediction accuracies. If VE gets a lower
> prediction accuracy than another mechanistic model, it does not necessarily
> mean that VE is performing worse. Those mechanistic models aims to predict a
> narrower scope, whereas VE aims to be more holistic. A mechanistic model that
> is fine-tuned to a smaller set of variables is expected to predict these
> variables better than a broad-scope model like VE. My gut feeling is that
> there is an inherent tradeoff between predicting few things extremely well vs.
> predicting many things acceptably well. I haven't checked this intuition
> against the literature, but the gut feeling comes from the **overfitting**
> concept in statistics.

## Gold standard

> Can we identify a gold standard for test data? That is, can we develop a
> library of datasets that will be used only to assess which models are best, a
> library of datasets that will be used as our yardstick for measuring what we
> understand about the natural world?

Since Houlahan et al. (2017) posed the question above, we still do not have a
gold standard test data for ecology at the time of writing. A gold standard test
data for us may look like this:

- Has spatial replication in grids
- Has repeated measurement over time from initial time $t_0$ to final time
  $t_k$.
- Measures all ecosystem variables (the set can, and should be, greater than
  VE's set)
- Has low measurement error
  ([one could dream](https://www.youtube.com/watch?v=dik_wnOE4dk))

This gold standard does not exist, of course, but if it does it allows us to
initialise VE for every grids with the overlapping subset of variables at $t_0$,
and then validate at any subsequent time steps, up until $t_k$.

IMHO the gold standard do *not* need to be from Maliau, nor does it need to a
tropical forest. It could be a dataset from any ecosystem, because VE can
initialise and be parameterised and then validated as long as this dataset
contains every required input, constant and output data
([one could really dream](https://www.youtube.com/watch?v=dik_wnOE4dk)).

## What can we do without these ideals?

> When you obtain a validation score of 0.1 for a variable, what does it mean?
> Is 0.1 high or low?

Back to this question. If we cannot answer this with multi-model comparison or a
gold-standard validation dataset, then perhaps we should move beyond
single-variable validation to multiple-variable validation. "Multiple variables"
doesn't mean simply looking at the validation scores of many variables or simply
aggregating them (e.g., into a comparable mean relative score). We ponder an
even higher level, or **qualitative**, assessment of model performance.

Falster et al. (2017) *PNAS* varied disturbance and productivity regimes and
showed that a plant height-structured metacommunity model can reproduce the
physiognomical "look" of a variety of ecosystems, from riparian to shrubland to
humid tropical forest (see their
[Fig. 5](https://www.pnas.org/doi/10.1073/pnas.1610206114#fig05)). Their plant
ecophysiological submodel was very detailed, yet they did not aim to predict or
validate any particular fine-scale plant processes. It was the high-level
outputs (habitat physiognomy) that made their study impactful. The qualitative
assessment is what made their complex set of results digestible and, quite
importantly, transferable.

This is related to the overfitting notion mentioned earlier. Perhaps we have
trapped ourselves into overfitting by limiting validation to only `maliau_2`.
Perhaps the point of VE is not to be able to represent `maliau_2` or any
particular mature tropical forest well. Perhaps the strength of VE lies in being
able to explain why and how does an undisturbed forest *differ* from a disturbed
forest, or oil palm plantation, or a waterlogged peat swamp. If you think so,
then validating only `maliau_2` has always been a misdirection. We should be
validating the *difference* between the land-use types of SAFE instead, i.e.,
run three sets of input data (and perhaps site-specific constants) and see if VE
produces three *qualitatively* different outcome habitats.

All this is of course not meant to overturn our efforts to date. This report is
meant for ideals after all.

## References

Falster, D. S., Brännström, Å., Westoby, M., & Dieckmann, U. (2017). Multitrait
successional forest dynamics enable diverse competitive coexistence.
*Proceedings of the National Academy of Sciences*, 114(13), E2719–E2728.
<https://doi.org/10.1073/pnas.1610206114>

Houlahan, J. E., McKinney, S. T., Anderson, T. M., & McGill, B. J. (2017). The
priority of prediction in ecological understanding. *Oikos*, 126(1), 1--7.
<https://doi.org/10.1111/oik.03726>
