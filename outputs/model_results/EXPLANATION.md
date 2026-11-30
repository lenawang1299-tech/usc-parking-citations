# Model results: how each number is calculated

> **Bottom line.** We tried six methods on each of the 11 lots. **Lasso logit predicted Fall 2026 best on average** (highest average AUC, lowest average deviance), with plain logit a very close second. We use lasso logit for every lot. On weekdays, every lot's riskiest hour is between 9am and 4pm (up to 53% at Downey Way at noon), and the safest hour is in the evening (6pm to 8pm, mostly under 7%). Weekends are much safer everywhere.

**What a "chance" means here:** the predicted probability that **at least one ticket is written in that lot during that hour** on a normal class day. It measures whether enforcement is active, not one driver's personal odds (the data has tickets but no count of parked cars).

## Files in this folder

| File | What it is |
|---|---|
| `tables/method_comparison_by_lot.csv` | Test-set AUC and deviance for every lot × method (66 rows), with each method's rank within the lot |
| `tables/method_comparison_summary.csv` | Averages over the 11 lots, and how many lots each method won |
| `tables/method_comparison_events_kept.csv` | The same summary, with event days kept (robustness) |
| `tables/predictions_lot_hour.csv` | **Main result.** Predicted chance for every lot × weekday/weekend × hour (308 rows), with 95% bootstrap CIs |
| `tables/safest_riskiest_hour.csv` | One row per lot × weekday/weekend: safest hour, riskiest hour, safest hour between 9am and 5pm, with CIs |
| `tables/robustness_events_kept.csv` | Safest/riskiest hour and average chance, events removed vs kept |
| `figures/1_predicted_heatmap.png` | Chart: predicted chance, lot × hour, weekday and weekend panels (white = rounds to 0%) |
| `figures/2_royal_st_predicted.png`, `figures/3_downey_way_predicted.png` | Charts: one lot by hour, weekday vs weekend, with CI lines |
| `figures/4_method_comparison.png` | Chart: test AUC and deviance of the six methods |

## How to reproduce

From the repo root (R packages `data.table`, `ggplot2`, `randomForest`, `glmnet`, `rpart`):

```
Rscript R/04_compare_methods.R   # about 4 minutes: method comparison (files 'method_*', chart 4)
Rscript R/05_predictions.R       # about 4 minutes on 4 cores: predictions, CIs, robustness, charts 1-3
```

Every random step uses `set.seed(460)`, so rerunning gives byte-for-byte the same CSVs and charts (checked by running both scripts twice and comparing file checksums).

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

1. **Refit on all class days.** Once the method is chosen, each lot's lasso logit is refit on all 391 class days (train + test) with a new CV-chosen penalty, so the forecast uses every day we have.
2. **Predict every cell:** 14 hours × 7 weekdays × 2 semesters = 196 predicted chances per lot.
3. **Weekday and weekend numbers:** for each hour, the **weekday** chance is the average of the Monday to Friday predictions, and the **weekend** chance is the average of Saturday and Sunday, each averaged over fall and spring equally. That gives 28 numbers per lot (`predictions_lot_hour.csv`, column `p`).
4. **Safest / riskiest hour:** the hour with the lowest / highest predicted chance, separately for weekdays and weekends. Because evenings are almost always safest, the table also gives the **safest hour during the class day** (hours starting 9am to 4pm).

## Step 4: bootstrap confidence intervals

For each lot, 500 times: draw the lot's class days **with replacement** (a day keeps all 14 of its hours, since hours on the same day are related), refit the lasso at the same penalty as the final model, and redo step 3. The **95% CI** is the 2.5th to 97.5th percentile of the 500 predictions (`ci_low`, `ci_high`).

- `clearly_different` in `safest_riskiest_hour.csv` is TRUE when the riskiest hour's CI lies entirely above the safest hour's CI. It is TRUE for every lot, weekday and weekend.
- For Lot V, 4 resamples (out of 504) failed to converge, because a lot with few tickets can draw days where some hour-weekday cell never has one. Those resamples were skipped and redrawn (`boot_failed` column). No other lot had a failure.
- Caveat: the penalty is held fixed in the bootstrap, and CIs after a lasso are approximate (Lecture 2). They are good for asking "is noon clearly riskier than 8pm?", not for exact coverage.

## Key predictions (`safest_riskiest_hour.csv`)

**Weekdays (Mon to Fri):**

| Lot | Riskiest hour | Safest hour | Safest hour, 9am to 5pm |
|---|---|---|---|
| McCarthy Way | 1pm, 49% (43 to 55) | 6pm, 17% (12 to 21) | 11am, 37% |
| Downey Way | 12pm, 53% (48 to 58) | 8pm, 5% (3 to 7) | 3pm, 24% |
| Figueroa St. | 9am, 37% (32 to 43) | 8pm, 6% (4 to 8) | 3pm, 17% |
| Royal St. | 12pm, 45% (40 to 51) | 8pm, 5% (3 to 7) | 3pm, 27% |
| Shrine | 1pm, 30% (24 to 36) | 8pm, 3% (2 to 6) | 9am, 10% |
| Lot 2 | 4pm, 31% (26 to 36) | 8pm, 7% (5 to 9) | 3pm, 13% |
| Jefferson St. | 11am, 29% (25 to 34) | 8pm, 2% (1 to 3) | 10am, 7% |
| Flower St. | 4pm, 27% (22 to 32) | 7pm, 3% (2 to 5) | 3pm, 12% |
| Lot V | 1pm, 17% (12 to 21) | 7pm, 1% (1 to 2) | 12pm, 2% |
| 37th Place | 4pm, 16% (13 to 21) | 8pm, 2% (1 to 3) | 11am, 7% |
| Grand Ave. | 10am, 15% (11 to 19) | 7pm, 1% (1 to 1) | 9am, 2% |

Numbers in brackets are 95% bootstrap CIs. "1pm" means the hour from 1:00 to 1:59pm.

**Weekends:** every lot is much safer. The riskiest weekend hour is usually 10am or 11am (McCarthy Way 32% at 10am, Downey Way 22% at 11am, Shrine 22% at 11am, Royal St. 18% at 10am), and most lots are under 5% after 5pm.

**Royal St. worked example (chart 2):** on weekdays, noon is the riskiest hour (45%); 3pm (27%) is the safest daytime hour and its CI (22 to 33%) doesn't overlap noon's (40 to 51%), so arriving at 3pm instead of noon is clearly safer. After 6pm the chance drops to 14% or less. On weekends no hour is above 18%.

## Robustness: event days kept

Both steps were rerun on `data/processed/model_data_events_kept.csv`, which keeps the 244 class-day event lot-days.

- **Method choice is unchanged.** Lasso logit is still best on average (AUC 0.728, deviance 0.692) and wins on deviance in 8 of 11 lots (`method_comparison_events_kept.csv`). All methods score a bit lower, because event days are harder to predict from hour, weekday and semester alone.
- **Weekday predictions barely move.** The riskiest weekday hour is the same in all 11 lots, the safest is the same in 9 of 11, and the average weekday chance changes by at most 1 percentage point (`robustness_events_kept.csv`).
- **Weekends are where events matter.** With events kept, the average weekend chance rises in several lots (Figueroa St. 6% to 10%, Shrine 7% to 10%, Jefferson St. 4% to 6%, Flower St. 1% to 3%), and the riskiest weekend hour shifts in 4 lots (Figueroa St., Jefferson St., Flower St., Grand Ave.). This fits game days and shows falling mostly on weekends. Our main results describe normal days; on an event day, risk is higher.

## Caveats

- The chance is "enforcement was active in that lot and hour", not a driver's personal chance of a ticket.
- Lots are modeled separately, so compare hours **within** a lot. A bigger lot gets more tickets partly because it holds more cars.
- With 11 lots × 2 day types, a few patterns will look real by chance. Lean on the large gaps the CIs support.
- Pay rules differ by lot and time (for example, Royal St. allows hourly parking only on weekends), which may explain some hourly patterns.
