# usc-citation

Econ460 (Fall 2026) final project on USC parking citations.

**Research question:** for each main-campus USC parking lot, which hours of a normal day have the lowest chance of getting a parking citation?

Start here: [`docs/PROJECT_PLAN.md`](docs/PROJECT_PLAN.md). See also [`docs/methods_comparison.md`](docs/methods_comparison.md) and [`DECISION_LOG.md`](DECISION_LOG.md).

## How to run

From the repo root, in R (needs `data.table` and `ggplot2`):

```r
source("R/01_build_panel.R")        # builds the panels in output/
source("preliminary_results/make_charts.R") # makes the preliminary-results charts
```

## Files

| File | What it is |
|---|---|
| `data/usc_parking_tickets_20261113.csv` | Raw tickets. Contains plates and account IDs: never print them. |
| `output/panel_main.csv` | Main panel: one row per lot × class day × hour (7am to 9pm), event lot-days removed. Class days only (fall and spring semesters, no breaks, holidays or finals). |
| `output/panel_events_kept.csv` | Same, with event lot-days kept and flagged (`event_lotday`), for the robustness check. |
| `output/panel_build_summary.csv` | Ticket and row counts at each cleaning step. |
| `preliminary_results/` | The three preliminary-results charts, their numbers, the R code, and [`EXPLANATION.md`](preliminary_results/EXPLANATION.md) on how each number is calculated. |

Panel columns: `lot`, `date`, `hour` (7 = 7:00 to 7:59), `weekday`, `term` (Fall 2024 ... Fall 2026), `semester` (fall / spring), `split` (train = Fall 2024 to Spring 2026, test = Fall 2026), `any_ticket` (0/1 outcome), `n_tickets` (count, for robustness).
