# Project Plan: When Is It Safest to Park at USC?

> **Working draft (last updated Nov 29, 2026).** The plan may still change. Every decision and change is logged in [`DECISION_LOG.md`](../DECISION_LOG.md).

---

## 🎯 Research question

> ### For each main-campus USC parking lot, which hours of a normal day have the lowest chance of getting a parking citation?

**Example:** a student who wants to study at Leavey Library and park at Royal St. Structure can see whether arriving at 4pm is safer than arriving at noon.

**Type of question:** this is **prediction, not causal inference** (Lectures 1 and 6). We aren't asking what *causes* tickets. We are predicting when tickets are likely, so models are judged by how well they predict data they haven't seen.

---

## 1. Data

- **Source:** `data/raw/usc_parking_tickets_20261113.csv`. It holds 81,693 USC parking citations issued Nov 11, 2024 to Nov 11, 2026, across 125 locations.
- **Columns we use:** `Location`, `Issue Date and Time`, `Comment` (only to find event tickets).
- **Columns we never use:** `Plate`, `Account ID`, `Vehicle`, `Color`, `Current Status`.
  - Plate and account ID are personal data. **Never print them in any output.**
  - Ticket status, including appeal outcomes, is not a predictor. Every ticket counts as evidence that enforcement was present.
- **Key limitation:** the data contains only tickets, with no record of cars that parked without getting one. So we **cannot** estimate "my personal chance of a ticket." We estimate **whether enforcement was active** in a lot during a given hour.

## 2. Sample

- **Main campus (UPC) only.** We use 11 lots with at least 900 tickets, covering about 72% of all tickets. They match the UPC list on USC Transportation's rates sheet:
  McCarthy Way, Downey Way, Figueroa St., Royal St., Shrine, Lot 2, Jefferson St., Flower St., Lot V, 37th Place, Grand Ave.
- **Excluded:**
  - Health Sciences Campus lots (P1, P8, P10, P12, P14, Valley Lot).
  - SSRI Lot, which isn't on the rates sheet.
  - Red zones, loading docks, and small lots that don't have enough data.
- **Events removed:** the goal is to predict *normal* days. We drop every ticket whose Comment mentions "Event" (about 6,200 tickets, mostly football and shows) **and** every lot-day that had an event ticket.
- **Hours:** 7am to 9pm, which covers about 98% of tickets.
- **School days only:** we keep only regular class days in the fall and spring semesters, from the first to the last day of classes, weekends included. Summer, winter break, study days and finals, recesses and university holidays are dropped (dates from USC's academic calendars; see `R/01_build_panel.R`). That leaves 391 class days.
- **Train / test split:** train on Fall 2024 (from Nov 11), Spring 2025, Fall 2025 and Spring 2026; test on Fall 2026 (Aug 24 to Nov 10, 2026).

## 3. Unit of observation, outcome, explanatory variables

| | |
|---|---|
| **Unit** | One row per **lot × day × hour**. Hours with no ticket are filled in as zero. |
| **Outcome (Y)** | **1 if at least one ticket was written in that lot during that hour, otherwise 0.** This reads as "enforcement was active." The ticket count is a robustness check. |
| **Explanatory variables (X)** | Hour of day, day of week, semester (fall or spring). |

**Why there's a separate model for each lot:** lots differ in size, and bigger lots get more tickets simply because they hold more cars. Within one lot the size never changes, so comparing hours inside a lot is fair. Because of this choice, **we compare hours within a lot, not lots against each other.** We don't need lot capacities.

## 4. Methods

We fit the **same six methods on each lot** and pick the winner using the Fall 2026 test set (out-of-sample deviance and ROC/AUC).

| Rank (expected) | Method | Lecture |
|---|---|---|
| 1 | Logistic regression | 3 |
| 2 | Random forest | 7 |
| 3 | Lasso logit with hour × weekday × semester interactions | 4 |
| 4 | Classification tree, pruned with CV | 7 |
| 5 | Linear probability model (OLS) | 3 |
| 6 | Baseline: share of past days with a ticket in each hour | 4 |

- **Bootstrap confidence intervals** (Lecture 2) on each hour's predicted chance, to check whether one hour is really safer than another.
- The full pros and cons for each method, and the reasons we **don't** use other course methods, are in [`docs/methods_comparison.md`](methods_comparison.md).

## 5. Planned outputs

1. A table with one row per lot showing the **safest and riskiest hour**, the predicted chance of a ticket at each, and the CIs.
2. A **lot × hour heatmap** of predicted ticket chance.
3. **Royal St. Structure** as the worked example on the slides.
4. A method comparison table (test-set AUC and deviance for each method).
5. A robustness check with events kept, showing how much events raise ticket risk.

## 6. Caveats to discuss

- "Ticket chance" measures enforcement activity, not one driver's personal risk.
- With 11 separate lot models, some "safe hours" will look real by chance. Focus on large gaps that the bootstrap CIs support.
- Results compare hours within a lot, not lots with each other.
- Some lots have time-based pay rules (for example, Royal allows hourly parking only on weekends, and Jefferson only after 12pm). These rules may explain some hourly patterns.
- If students change their habits based on our results, enforcement could shift too (the Lucas critique, Lecture 1).

## 7. Timeline

| Date | Milestone |
|---|---|
| Mon Nov 30 / Wed Dec 2 | In-class presentation (~10 min). Preliminary results are fine. |
| Mon Dec 14 | Final report (~7 pages) plus code. |

## 8. Repo layout

| Path | What it holds |
|---|---|
| `data/raw/` | Raw ticket CSV (private; contains plates and account IDs, never shown in outputs) |
| `data/interim/` | Lot × day × hour panels built from the raw data |
| `data/processed/` | Clean modeling data (see `docs/DATA_DICTIONARY.md`) |
| `R/` | Analysis scripts, numbered in run order (01 to 05); `run_all.R` runs them all |
| `outputs/preliminary/` | Raw-share charts and table, with `EXPLANATION.md` |
| `outputs/model_results/` | Method comparison, predictions and charts, with `EXPLANATION.md` |
| `reports/presentation/` | Class presentation deck and its build script |
| `reports/final_report/` | Final report (due Dec 14) |
| `docs/PROJECT_PLAN.md` | This plan |
| `docs/methods_comparison.md` | Method ranking, pros and cons, and methods we're not using |
| `docs/DATA_DICTIONARY.md` | Columns of the modeling data |
| `DECISION_LOG.md` | Every decision and change, oldest first |
