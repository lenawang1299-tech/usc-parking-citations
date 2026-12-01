# Model results: how each number is calculated

> **Bottom line.** We tried six methods on each of the 11 lots. **Lasso logit predicted Fall 2026 best on average** (highest average AUC, lowest average deviance), with plain logit a very close second. Giving recent days more weight (half-life one semester) improved all six methods a little, and lasso logit stayed best, so the final model is a **recency-weighted lasso logit** for every lot. On weekdays, every lot's riskiest hour is between 9am and 4pm (up to 54% at Downey Way at noon), and the safest hour is in the evening (6pm to 8pm, mostly under 7%). Weekends are much safer everywhere.

**What a "chance" means here:** the predicted probability that **at least one ticket is written in that lot during that hour** on a normal class day. It measures whether enforcement is active, not one driver's personal odds (the data has tickets but no count of parked cars).

## Files in this folder

| File | What it is |
|---|---|
| `tables/method_comparison_by_lot.csv` | Test-set AUC and deviance for every lot × method (66 rows), with each method's rank within the lot |
| `tables/method_comparison_summary.csv` | Averages over the 11 lots, and how many lots each method won |
| `tables/method_comparison_events_kept.csv` | The same summary, with event days kept (robustness) |
| `tables/predictions_lot_hour.csv` | **Main result.** Predicted chance for every lot × weekday/weekend × hour (308 rows), with 95% bootstrap CIs |
| `tables/predictions_lot_dow_hour.csv` | The same predictions for each day of the week separately (Mon to Sun), every lot × day × hour (1,078 rows), with 95% bootstrap CIs. Feeds the day-of-week view of the portfolio tool |
| `tables/safest_riskiest_hour.csv` | One row per lot × weekday/weekend: safest hour, riskiest hour, safest hour between 9am and 5pm, with CIs |
| `tables/robustness_events_kept.csv` | Safest/riskiest hour and average chance, events removed vs kept |
| `figures/1_predicted_heatmap.png` | Chart: predicted chance, lot × hour, weekday and weekend panels (white = rounds to 0%) |
| `figures/2_royal_st_predicted.png`, `figures/3_downey_way_predicted.png` | Charts: one lot by hour, weekday vs weekend, with CI lines |
| `figures/4_method_comparison.png` | Chart: test AUC and deviance of the six methods |
| `tables/recency_validation.csv` | Recency weights, step 1: Spring 2026 validation scores for each method × half-life |
| `tables/recency_test_by_lot.csv`, `tables/recency_test_summary.csv` | Recency weights, step 2: Fall 2026 test scores, weighted vs unweighted |
| `figures/5_recency_weights.png` | Chart: Fall 2026 test deviance, weighted vs unweighted, for each method |

## How to reproduce

From the repo root (R packages `data.table`, `ggplot2`, `randomForest`, `ranger`, `glmnet`, `rpart`):

```
Rscript R/04_compare_methods.R   # about 4 minutes: method comparison (files 'method_*', chart 4)
Rscript R/05_predictions.R       # about 4 minutes on 4 cores: predictions, CIs, robustness, charts 1-3
Rscript R/06_recency_weights.R   # about 3 minutes on 4 cores: recency-weight tuning and test (files 'recency_*', chart 5)
Rscript R/07_predictions_dow.R   # about 3 minutes on 4 cores: day-of-week predictions (predictions_lot_dow_hour.csv)
```

Every random step uses `set.seed(460)`, so rerunning gives byte-for-byte the same CSVs and charts (checked by running the scripts twice and comparing file checksums).

## Step 1: compare six methods (`R/04_compare_methods.R`)

**Data:** `data/processed/model_data.csv`, one row per lot × class day × hour (7am to 9pm), event days removed. Outcome `any_ticket` (0/1). Predictors: hour, weekday, semester. Ticket status and appeals are never used.

**For each lot separately:** fit on the training days (Fall 2024 to Spring 2026, 315 days), predict every hour of the test days (Fall 2026, 76 days), and score the predictions.

| Method | How it is fit |
|---|---|
| Logit | `glm(any_ticket ~ hour + weekday + semester, family = binomial)`, with hour as 14 dummies |
| Random forest | 500 regression trees on the 0/1 outcome (`randomForest`), so each tree's leaf is a share of hours with a ticket, i.e. a probability. Hour is numeric so trees can cut it into time windows. |
| Lasso logit | Logit with **every hour × weekday × semester interaction** (195 columns), so each weekday can have its own hourly pattern. The penalty is chosen by 10-fold cross-validation on deviance (`cv.glmnet`, `lambda.min`). Folds are whole days, so the hours of one day are never split across folds. |
| Pruned tree | One regression tree (`rpart`), grown large and then pruned back to the size with the lowest 10-fold CV error. *(A classification tree was tried first, but it never split: tickets are the minority in every group, so "no ticket" is always the best yes/no guess. A regression tree on 0/1 gives probabilities instead.)* |
| LPM | `lm(any_ticket ~ hour + weekday + semester)`. Predictions can fall below 0 or above 1. |
| Baseline | Share of training days with a ticket in that hour. Ignores weekday and semester. |

**Two scores, both on the Fall 2026 test set:**

- **AUC** = the chance that a random test hour *with* a ticket gets a higher predicted probability than a random test hour *without* one (ties count half). 0.5 is a coin flip, 1 is perfect. It asks: does the model rank risky hours above safe ones?
- **Deviance per row** = −2 × average of [y·log(p) + (1−y)·log(1−p)] over the test hours (lower is better). It asks: are the probabilities themselves accurate? Predictions are kept inside [0.001, 0.999] for every method, so one confident miss can't make it infinite (this matters for the LPM).

**Results (averages over the 11 lots, `method_comparison_summary.csv`):**

| Method | Average AUC | Average deviance | Lots where best AUC | Lots where best deviance |
|---|---|---|---|---|
| **Lasso logit** | **0.760** | **0.651** | **5** | 4 |
| Logit | 0.754 | 0.654 | 3 | **5** |
| Pruned tree | 0.740 | 0.655 | 0 | 1 |
| LPM | 0.746 | 0.665 | 1 | 1 |
| Random forest | 0.755 | 0.667 | 2 | 0 |
| Baseline | 0.689 | 0.696 | 0 | 0 |

(Deviance depends on how common tickets are in a lot, so compare methods within a lot or on the average, not lots with each other.)

## Step 2: pick the model

**We use lasso logit for all 11 lots.** Why:

1. It has the **best average on both scores** (AUC and deviance), and the most AUC wins. With event days kept it wins even more clearly (best deviance in 8 of 11 lots; see robustness below).
2. **Every method beats the baseline**, so weekday and semester add real information beyond the hour alone.
3. Plain logit is almost tied (AUC 0.754 vs 0.760). The lasso's small edge comes from letting each weekday have its own hourly pattern (for example, weekend enforcement peaks at 10am, weekday enforcement at noon), with cross-validation keeping that from overfitting.
4. **One method for every lot, not the best per lot.** The gaps between the top methods within a lot are small, and picking a different winner for each lot from 76 test days would mostly be fitting noise in the test set. One method also keeps the 11 lots' results comparable and simple to explain.

The random forest ranks hours well (AUC 0.755) but its probabilities are less accurate (deviance 0.667); the tree and LPM are a step behind.

## Step 3: predictions (`R/05_predictions.R`)

1. **Refit on all class days.** Once the method is chosen, each lot's lasso logit is refit on all 391 class days (train + test) with a new CV-chosen penalty, so the forecast uses every day we have. Each day gets a **recency weight** with a half-life of one semester, counted back from the last day in the data (Nov 10, 2026): a day 182.5 days older counts half as much (see "Recency weights" below).
2. **Predict every cell:** 14 hours × 7 weekdays × 2 semesters = 196 predicted chances per lot.
3. **Weekday and weekend numbers:** for each hour, the **weekday** chance is the average of the Monday to Friday predictions, and the **weekend** chance is the average of Saturday and Sunday, each averaged over fall and spring equally. That gives 28 numbers per lot (`predictions_lot_hour.csv`, column `p`).
4. **Safest / riskiest hour:** the hour with the lowest / highest predicted chance, separately for weekdays and weekends. Because evenings are almost always safest, the table also gives the **safest hour during the class day** (hours starting 9am to 4pm).

## Step 4: bootstrap confidence intervals

For each lot, 500 times: draw the lot's class days **with replacement** (a day keeps all 14 of its hours, since hours on the same day are related), refit the lasso at the same penalty as the final model (each resampled day keeps its recency weight), and redo step 3. The **95% CI** is the 2.5th to 97.5th percentile of the 500 predictions (`ci_low`, `ci_high`).

- `clearly_different` in `safest_riskiest_hour.csv` is TRUE when the riskiest hour's CI lies entirely above the safest hour's CI. It is TRUE for every lot, weekday and weekend.
- A few resamples fail to converge (1 in Lot V, 2 in 37th Place), because a lot with few tickets can draw days where some hour-weekday cell never has one. Those resamples were skipped and redrawn (`boot_failed` column).
- Caveat: the penalty is held fixed in the bootstrap, and CIs after a lasso are approximate (Lecture 2). They are good for asking "is noon clearly riskier than 8pm?", not for exact coverage.

## Key predictions (`safest_riskiest_hour.csv`)

These come from the final model: lasso logit **with recency weights** (half-life one semester; see "Recency weights" below).

**Weekdays (Mon to Fri):**

| Lot | Riskiest hour | Safest hour | Safest hour, 9am to 5pm |
|---|---|---|---|
| McCarthy Way | 1pm, 51% (44 to 58) | 6pm, 18% (12 to 23) | 4pm, 38% |
| Downey Way | 12pm, 54% (47 to 60) | 8pm, 5% (3 to 7) | 3pm, 25% |
| Figueroa St. | 9am, 45% (39 to 53) | 8pm, 5% (3 to 7) | 3pm, 17% |
| Royal St. | 12pm, 45% (39 to 52) | 8pm, 6% (4 to 9) | 2pm, 28% |
| Shrine | 2pm, 33% (26 to 40) | 8pm, 4% (2 to 6) | 12pm, 10% |
| Lot 2 | 4pm, 32% (27 to 38) | 8pm, 6% (4 to 8) | 10am, 11% |
| Jefferson St. | 1pm, 30% (24 to 36) | 8pm, 2% (1 to 3) | 10am, 8% |
| Flower St. | 4pm, 29% (23 to 36) | 7pm, 3% (2 to 5) | 3pm, 11% |
| Lot V | 3pm, 17% (11 to 23) | 7pm, 2% (1 to 3) | 12pm, 3% |
| 37th Place | 4pm, 18% (13 to 24) | 8pm, 2% (1 to 3) | 10am, 4% |
| Grand Ave. | 10am, 17% (12 to 23) | 7pm, 1% (1 to 1) | 9am, 3% |

Numbers in brackets are 95% bootstrap CIs. "1pm" means the hour from 1:00 to 1:59pm.

**Weekends:** every lot is much safer. The riskiest weekend hour is usually 10am or 11am (Shrine 30% at 11am, McCarthy Way 29% at 10am, Downey Way 26% at 11am, Royal St. 20% at 10am), and every lot is under 5% from 6pm on.

**Royal St. worked example (chart 2):** on weekdays, noon is the riskiest hour (45%). 2pm and 3pm (both 28%) are the safest daytime hours, and their CIs (about 22 to 35%) don't overlap noon's (39 to 52%), so arriving at 2 or 3pm instead of noon is clearly safer. From 6pm the chance drops to 13% or less. On weekends no hour is above 20%.

## Recency weights (`R/06_recency_weights.R`)

**Question:** ticket data is a time series, and enforcement can change over time (new staff, new rules). Should recent days count more than old ones when fitting?

**How the weights work.** Each training day gets weight 0.5 ^ (age / half-life), where age is the number of calendar days before the last training day. With a half-life of one semester (182.5 days, half a year), a day from the previous semester counts half as much as the latest day, and a day a year older counts a quarter. Weights are rescaled to average 1. They change how much each day counts when fitting; they never change the test scores, where every Fall 2026 hour counts equally.

**Step 1: choose the half-life without touching Fall 2026.** We tried three half-lives: none (every day counts the same), one year (365 days) and one semester (182.5 days). Each of the six methods was fit on Fall 2024 to Fall 2025 and scored on **Spring 2026** (validation), for every lot. Each method keeps the half-life with the lowest average validation deviance (`recency_validation.csv`):

| Method | Validation deviance: none | One year | One semester | Chosen |
|---|---|---|---|---|
| Logit | 0.730 | 0.727 | **0.725** | One semester |
| Random forest | 0.754 | 0.753 | **0.752** | One semester |
| Lasso logit | 0.757 | 0.753 | **0.749** | One semester |
| Pruned tree | 0.772 | 0.773 | **0.763** | One semester |
| LPM | 0.732 | **0.730** | 0.730 | One year |
| Baseline | 0.763 | 0.758 | **0.756** | One semester |

**Step 2: test on Fall 2026.** Every method was refit on the full training data (Fall 2024 to Spring 2026) twice, without weights and with its chosen weights, and both were scored on Fall 2026 (`recency_test_summary.csv`):

| Method | AUC unweighted | AUC weighted | Deviance unweighted | Deviance weighted | Lots where weighted deviance is lower |
|---|---|---|---|---|---|
| **Lasso logit** | 0.760 | 0.760 | 0.651 | **0.647** | 8 of 11 |
| Logit | 0.754 | 0.759 | 0.654 | 0.650 | 8 of 11 |
| Pruned tree | 0.740 | 0.749 | 0.655 | 0.650 | 8 of 11 |
| LPM | 0.746 | 0.749 | 0.665 | 0.662 | 9 of 11 |
| Random forest | 0.756 | **0.762** | 0.667 | 0.664 | 10 of 11 |
| Baseline | 0.689 | 0.695 | 0.696 | 0.691 | 8 of 11 |

**What we conclude:**

1. **Recency weights help, a little.** Test deviance drops for all six methods and in most lots, and AUC rises for five of six (lasso is flat). The gains are small (deviance falls by about 0.003 to 0.006), so recent semesters look somewhat more like Fall 2026 than older ones do, but enforcement patterns have not changed much.
2. **The model choice doesn't change.** The weighted lasso logit still has the lowest average deviance (0.647), which is what matters for accurate probabilities. The weighted random forest ranks hours slightly better (AUC 0.762 vs 0.760), but that gap is tiny and its probabilities are less accurate (deviance 0.664).
3. **So the final model uses the weights:** lasso logit with a one-semester half-life (`R/05_predictions.R`). Compared with the unweighted version, 60% of the predicted chances move by less than 1 percentage point and 78% by less than 2, and the largest move is about 9 points (for example, Figueroa St. weekdays at 10am rose from 34% to 43%, reflecting more enforcement there in recent semesters).

Notes: the random forest here uses the `ranger` package, because `randomForest` can't take weights (each tree's bootstrap sample draws days in proportion to their weight). Its unweighted scores match `R/04_compare_methods.R` closely (AUC 0.756 vs 0.755). The baseline becomes a weighted share of days with a ticket in each hour.

## Step 5: day-of-week predictions (`R/07_predictions_dow.R`)

`predictions_lot_dow_hour.csv` gives the chance of a ticket for **each day of the week** instead of the weekday/weekend averages, for the day-of-week view of the portfolio tool.

1. **Same model.** Each lot's final model is fit exactly as in Step 3: lasso logit on all 391 class days, recency weights with a one-semester half-life, the penalty chosen by the same 10-fold day-level CV with `set.seed(460)`.
2. **Predictions.** For each lot, day of week and hour, `p` is the average of the fall and spring predictions (fall and spring weighted equally, as in Step 3). That gives 7 days × 14 hours = 98 numbers per lot, 1,078 rows in all.
3. **CIs.** These come from the same 500 day-level bootstrap resamples as Step 4 (same seed, same draws, same skipped failures: 1 in Lot V, 2 in 37th Place). `ci_low` and `ci_high` are the 2.5th and 97.5th percentiles of each day-hour's 500 predictions.
4. **Check against `predictions_lot_hour.csv`.** The weekday number there is the average of the Monday to Friday predictions, and the weekend number is the average of Saturday and Sunday, so averaging the new rows should give the old ones back. The script checks this and stops if it fails.
   - The mean of the unrounded Mon to Fri (or Sat and Sun) predictions differs from the published `p` by at most 0.00005, which is just the rounding of the published file to 4 decimals.
   - If you average the rounded values in the CSV instead, the largest difference is 0.00008.
   - From the same fits and bootstrap draws, the script also rebuilds every column of `predictions_lot_hour.csv` (`p`, both CI ends and `boot_failed`), and the result is identical. This shows it is the same model.
   - The weekday/weekend CIs are **not** averages of the day CIs, because a CI for an average is narrower than the average of the CIs. That is why the day-level CIs are wider.
5. **Repeated values.** Several hours or days in a lot can share exactly the same `p` (for example, McCarthy Way on Monday at 7am, 9am and 11am is 38.2% each time). The lasso set the terms that would separate those cells to zero, meaning the data didn't show a reliable difference between them.

Reading it: day-level estimates rest on about one fifth of the weekday data each, so their CIs are wide. For example, Royal St. at noon is 64% on Wednesdays (CI 50% to 79%) but 38% on Mondays (CI 28% to 48%). Compare days within a lot only where the CIs clearly separate.

## Robustness: event days kept

Both steps were rerun on `data/processed/model_data_events_kept.csv`, which keeps the 244 class-day event lot-days.

- **Method choice is unchanged.** Lasso logit is still best on average (AUC 0.728, deviance 0.692) and wins on deviance in 8 of 11 lots (`method_comparison_events_kept.csv`). All methods score a bit lower, because event days are harder to predict from hour, weekday and semester alone.
- **Weekday predictions barely move.** The riskiest weekday hour is the same in 10 of 11 lots (Shrine moves from 2pm to 1pm), the safest is the same in 9 of 11, and the average weekday chance changes by at most 1 percentage point (`robustness_events_kept.csv`).
- **Weekends are where events matter.** With events kept, the average weekend chance rises in several lots (Figueroa St. 6% to 10%, Shrine 7% to 10%, Jefferson St. 4% to 7%, McCarthy Way 12% to 15%), and the riskiest weekend hour shifts in 3 lots (Figueroa St., Jefferson St., Grand Ave.). This fits game days and shows falling mostly on weekends. Our main results describe normal days; on an event day, risk is higher.

## Caveats

- The chance is "enforcement was active in that lot and hour", not a driver's personal chance of a ticket.
- Lots are modeled separately, so compare hours **within** a lot. A bigger lot gets more tickets partly because it holds more cars.
- With 11 lots × 2 day types, a few patterns will look real by chance. Lean on the large gaps the CIs support.
- Recency weights assume the most recent semesters are the best guide to the next one. If USC changes enforcement sharply, any model trained on the past will lag.
- Pay rules differ by lot and time (for example, Royal St. allows hourly parking only on weekends), which may explain some hourly patterns.
