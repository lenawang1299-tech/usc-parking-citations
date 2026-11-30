# When should I park so I don't get a ticket?

Econ460 final project (Fall 2026) on USC parking tickets. Here's what we've done so far.

## Research question

**Plain version:** When should I park so I don't get a ticket?

**Formal version:** For each main-campus USC parking lot, which hours of a normal school day have the lowest chance of a citation?

## What we did

- Took 2 years of USC parking tickets (Nov 2024 to Nov 2026).
- Kept the 11 busiest main-campus lots, class days only (no breaks, finals or event days), 7am to 9pm.
- For every lot, day and hour we ask one yes/no question: **was there at least one ticket?**

## We test each lot on its own

We fit a **separate model for each of the 11 lots**. Why: big lots get more tickets just because they hold more cars. Inside one lot the size never changes, so comparing its hours is fair. So we compare **hours within a lot**, not lots against each other.

## Methods we'll try

We run all six on every lot. We train on Fall 2024 to Spring 2026 and test on Fall 2026. Whichever predicts Fall 2026 best wins.

1. Logit (logistic regression)
2. Random forest
3. Lasso logit
4. Pruned classification tree
5. Linear probability model
6. Baseline: the share of past days with a ticket in each hour

**Result:** lasso logit predicted Fall 2026 best on average (AUC 0.76), with plain logit a close second, so we use it for every lot. On weekdays each lot's riskiest hour falls between 9am and 4pm (Downey Way noon 53%, Royal St. noon 45%) and the evening is safest; weekends are much safer. Full results, predictions with confidence intervals, and how each number is calculated: [results/](results/) ([EXPLANATION.md](results/EXPLANATION.md)).

## Methods we ruled out

- **RD, DiD, IV, experiments (RCT):** these measure cause and effect after a policy change. We're predicting, and there's no policy change.
- **Multinomial logit:** it predicts *which hour* a ticket falls in, not the chance of a ticket in each hour. Wrong question.
- **K-means, PCA:** they group data but don't predict anything.

## More detail

- Full plan: [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md)
- Methods, pros and cons: [docs/methods_comparison.md](docs/methods_comparison.md)
- Clean data for modeling: [data/clean/](data/clean/) (see its [data dictionary](data/clean/DATA_DICTIONARY.md))
- Early charts: [preliminary_results/](preliminary_results/)
- Model results and predictions: [results/](results/)
- Every decision we made: [DECISION_LOG.md](DECISION_LOG.md)

To rebuild everything in R, run `R/01_build_panel.R`, then `R/02_make_model_data.R`, then `preliminary_results/make_charts.R`, then `R/03_compare_methods.R` and `R/04_predictions.R`.

The raw data in `data/` has plates and account IDs. Never show them in results.
