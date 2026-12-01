# Clean modeling data: data dictionary

The files in `data/processed/` are the **input for the modeling step** (logit, random forest, lasso logit, pruned tree, LPM and the hourly-share baseline). They are made by code, so never edit them by hand.

```
Rscript R/01_build_panel.R       # data/raw/ tickets -> data/interim/panel_*.csv
Rscript R/02_make_model_data.R   # panel -> data/processed/model_data*.csv
```

The preliminary-results charts don't use these files. They read `data/interim/panel_main.csv` (see `outputs/preliminary/`).

## Files

| File | Rows | Use |
|---|---|---|
| `data/processed/model_data.csv` | 56,798 | **Main modeling data.** Event lot-days removed. |
| `data/processed/model_data_events_kept.csv` | 60,214 | Robustness check only: the same class days with the 244 event lot-days kept, flagged by `event_lotday`. |

## Unit of observation

One row = **one lot × one class day × one hour** (7am to 9pm, so 14 hours per day).

- **Lots (11):** McCarthy Way, Downey Way, Figueroa St., Royal St., Shrine, Lot 2, Jefferson St., Flower St., Lot V, 37th Place, Grand Ave.
- **Days:** 391 fall and spring class days, weekends included. Summer, finals, breaks, recesses and holidays are excluded (see `outputs/preliminary/EXPLANATION.md` for what was excluded and why).
- **Hours with no ticket are included as 0.** That's what lets us model the chance of a ticket.

## Columns

| Column | Type | Values | Role |
|---|---|---|---|
| `lot` | text | the 11 lot names above | Group: **fit one model per lot** |
| `date` | date | 2024-11-11 to 2026-11-10 | Identifier, and for bootstrapping by day |
| `term` | text | Fall 2024, Spring 2025, Fall 2025, Spring 2026, Fall 2026 | Identifier |
| `split` | text | `train` (Fall 2024 to Spring 2026, 315 days, 46,116 rows) / `test` (Fall 2026, 76 days, 10,682 rows) | Fit on train, compare methods on test |
| `any_ticket` | 0/1 | 1 if at least one ticket was written in that lot in that hour | **Outcome (Y)** |
| `n_tickets` | integer | 0 to 27 | Outcome for robustness (count) |
| `hour` | integer | 7 to 20 (7 = 7:00 to 7:59am, 20 = 8:00 to 8:59pm) | **Predictor.** Use as a factor (one dummy per hour) |
| `weekday` | text | Mon, Tue, Wed, Thu, Fri, Sat, Sun | **Predictor.** Use as a factor |
| `weekend` | 0/1 | 1 for Sat and Sun | Predictor (a simpler version of `weekday`; don't use both in one logit) |
| `semester` | text | fall, spring | **Predictor** |
| `event_lotday` | 0/1 | 1 if the lot had an event ticket that day | Robustness file only |

About 14% of rows have `any_ticket = 1` (train 14.3%, test 13.7%).

**Never in these files:** plate, account ID, vehicle, color, ticket status or appeal result.

## Output table for the portfolio tool: `predictions_lot_dow_hour.csv`

`outputs/model_results/tables/predictions_lot_dow_hour.csv` is made by `R/07_predictions_dow.R` from `model_data.csv`. It holds predictions only (no tickets, plates or IDs). There is one row per **lot × day of week × hour**, so 11 × 7 × 14 = 1,078 rows. How it is calculated: `outputs/model_results/EXPLANATION.md`, Step 5.

| Column | Type | Values | Meaning |
|---|---|---|---|
| `lot` | text | the 11 lots above | Parking lot |
| `dow` | text | Mon, Tue, Wed, Thu, Fri, Sat, Sun | Day of the week |
| `hour` | integer | 7 to 20 | Hour starting (7 = 7:00 to 7:59am, 20 = 8:00 to 8:59pm) |
| `p` | number 0 to 1 | | Predicted chance of at least one ticket in that lot and hour on a normal class day (recency-weighted lasso logit, fall and spring averaged), rounded to 4 decimals |
| `ci_low`, `ci_high` | number 0 to 1 | | 95% bootstrap confidence interval (500 day-level resamples) |
| `boot_failed` | integer | 0, 1, 2 | Bootstrap resamples for that lot that failed to converge and were redrawn (the same for all of a lot's rows) |

The average of a lot's Mon to Fri `p` at an hour equals the Weekday `p` in `predictions_lot_hour.csv`, and the average of Sat and Sun equals the Weekend `p`, up to rounding.

## Loading in R

```r
library(data.table)
d <- fread("data/processed/model_data.csv")
d[, `:=`(hour     = factor(hour),
         weekday  = factor(weekday, levels = c("Mon","Tue","Wed","Thu","Fri","Sat","Sun")),
         semester = factor(semester, levels = c("fall","spring")))]

royal <- d[lot == "Royal St."]
train <- royal[split == "train"]
test  <- royal[split == "test"]
fit   <- glm(any_ticket ~ hour + weekday + semester, data = train, family = binomial)
```
