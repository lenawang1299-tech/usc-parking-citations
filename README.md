# When should I park so I don't get a ticket?

**Predicting the safest hour to park at USC's main-campus lots from two years of parking citations.**
Econ460 final project (Causal Inference and Machine Learning, Fall 2026), built in R.

![Predicted chance of a ticket by lot and hour](outputs/model_results/figures/1_predicted_heatmap.png)

## Key findings

- **Lasso logit predicts best.** Out of six methods tested on a held-out semester (Fall 2026), lasso logit had the highest average AUC (0.760) and lowest deviance (0.651), with plain logit a close second.
- **Midday is riskiest.** On weekdays every lot's riskiest hour falls between 9am and 4pm: Downey Way at noon (54%), McCarthy Way at 1pm (51%), Royal St. at noon (45%).
- **Evenings and weekends are safest.** By 8pm ten of the eleven lots are at 6% or lower, and weekends are much safer everywhere.
- **Robust to event days.** Keeping event days in the data leaves the method ranking and every lot's riskiest weekday hour unchanged.

A "chance" here is the predicted probability that at least one ticket is written in that lot during that hour on a normal class day.

---

## The one-minute version

### Research question

**Plain version:** When should I park so I don't get a ticket?

**Formal version:** For each main-campus USC parking lot, which hours of a normal school day have the lowest chance of a citation?

### What we did

- Took 2 years of USC parking tickets (Nov 2024 to Nov 2026).
- Kept the 11 busiest main-campus lots, class days only (no breaks, finals or event days), 7am to 9pm.
- For every lot, day and hour we ask one yes/no question: **was there at least one ticket?**

### We test each lot on its own

We fit a **separate model for each of the 11 lots**. Why: big lots get more tickets just because they hold more cars. Inside one lot the size never changes, so comparing its hours is fair. So we compare **hours within a lot**, not lots against each other.

### Methods we tried

We ran all six on every lot. We trained on Fall 2024 to Spring 2026 and tested on Fall 2026. Whichever predicted Fall 2026 best won.

1. Logit (logistic regression)
2. Random forest
3. Lasso logit
4. Pruned tree
5. Linear probability model
6. Baseline: the share of past days with a ticket in each hour

**Result:** lasso logit predicted Fall 2026 best on average (AUC 0.76), with plain logit a close second, so we use it for every lot. Recent days count more than old ones (weights halve every semester back), which improved every method slightly on Fall 2026. Full results, predictions with confidence intervals, and how each number is calculated are in [outputs/model_results/](outputs/model_results/) ([EXPLANATION.md](outputs/model_results/EXPLANATION.md)).

### Methods we ruled out

- **RD, DiD, IV, experiments (RCT):** these measure cause and effect after a policy change. We're predicting, and there's no policy change.
- **Multinomial logit:** it predicts *which hour* a ticket falls in, not the chance of a ticket in each hour. Wrong question.
- **K-means, PCA:** they group data but don't predict anything.

---

## Repository structure

```
usc-parking-citations/
├── README.md
├── DECISION_LOG.md          every decision and change, oldest first
├── run_all.R                rebuilds every output in order
├── data/
│   ├── raw/                 raw ticket CSV goes here (not distributed, see Data and privacy)
│   ├── interim/             lot x day x hour panels
│   └── processed/           clean modeling data
├── R/
│   ├── 01_build_panel.R         raw tickets -> data/interim/
│   ├── 02_make_model_data.R     panel -> data/processed/
│   ├── 03_preliminary_charts.R  raw shares -> outputs/preliminary/
│   ├── 04_compare_methods.R     six methods per lot -> outputs/model_results/
│   ├── 05_predictions.R         lasso predictions with bootstrap CIs -> outputs/model_results/
│   ├── 06_recency_weights.R     recency-weight test and validation -> outputs/model_results/
│   └── 07_predictions_dow.R     lasso predictions by day of week -> outputs/model_results/
├── outputs/
│   ├── preliminary/         figures/, tables/, EXPLANATION.md
│   └── model_results/       figures/, tables/, EXPLANATION.md
├── reports/
│   ├── presentation/        class slides and their build script (old deck in archive/)
│   └── final_report/        final report, due Dec 14
└── docs/
    ├── PROJECT_PLAN.md
    ├── methods_comparison.md
    ├── DATA_DICTIONARY.md
    └── FUTURE_PLAN.md       daily forecast and student app (future, not built)
```

## How to reproduce

From the repo root, with R and the packages `data.table`, `ggplot2`, `glmnet`, `randomForest` and `rpart`:

```
Rscript run_all.R
```

This runs the six scripts in `R/` in order (about 10 minutes). Every random step uses `set.seed(460)`, so the rebuilt CSVs and charts match the committed ones byte for byte. Each output folder's `EXPLANATION.md` says how every number is calculated.

## Data and privacy

The raw citation records include license plates and account IDs, so **the raw file is not distributed in this repository**. Everything published here is aggregated to lot, day and hour: the scripts read only the lot, comment and time columns, and no plate or ID appears in any data file or output.

To rerun the full pipeline from scratch, place the raw ticket CSV at `data/raw/usc_parking_tickets_20261113.csv`. Without it, `R/02_make_model_data.R` onward still run from the committed panel in `data/interim/`.

## Credits

- **Data collection:** Fangyu Liu (web scraping of the citation records).
- **Data pipeline, modeling, analysis and documentation in this repository:** Lena Wang.

## More detail

- Full plan: [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md)
- Methods, pros and cons: [docs/methods_comparison.md](docs/methods_comparison.md)
- Modeling data columns: [docs/DATA_DICTIONARY.md](docs/DATA_DICTIONARY.md)
- Early charts (raw shares, no model): [outputs/preliminary/](outputs/preliminary/)
- Model results and predictions: [outputs/model_results/](outputs/model_results/)
- Every decision we made: [DECISION_LOG.md](DECISION_LOG.md)
- After the class: a daily forecast and a web app for USC students (plan only, not built): [docs/FUTURE_PLAN.md](docs/FUTURE_PLAN.md)
