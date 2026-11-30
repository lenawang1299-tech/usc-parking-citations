# Future plan: a daily parking-risk forecast for USC students

**Status: plan only.** This is not part of the Econ460 class project and nothing here is built yet. The class project (presentation and the Dec 14 report) keeps the current model described in the [README](../README.md). This file records the idea so it can be picked up after the semester.

## The idea

USC parking citations are posted publicly, so new tickets could be collected at the end of every day. Each morning we would add yesterday's tickets to the data and predict **today's** chance of a ticket in each lot and hour.

Recent days should matter most. Yesterday (say Nov 29) tells us more about today than Nov 29 of last year, because enforcement changes: officers change routes, crackdown weeks come and go, and lot rules get updated.

The end goal is a **web app or tool USC students can actually use**: pick a lot, see today's risk by hour, and choose the safest time to park.

## How it differs from the current model

| | Current model (class project) | Daily version (future) |
|---|---|---|
| When it's trained | Once, on Fall 2024 to Spring 2026 | Every morning, with yesterday's tickets added |
| What it predicts | A whole semester ahead ("which hour is usually safest") | Just today ("how risky is today") |
| Recency weights | Half-life of one semester, counted back from the last training day | Counted back from yesterday; half-life likely much shorter |
| Predictors | Hour, weekday, weekend, semester | Same, plus recent-ticket (lag) features |
| How it's tested | One held-out semester (Fall 2026) | Walk-forward, one day ahead, over Fall 2026 |

The recency weights work the same way in both: a day's weight halves every half-life back in time, so yesterday always counts more than last year.

## Model design

1. **Retrain every morning.** Fit on every class day up to yesterday, then predict today. One model per lot, as now. Start with the current winner, lasso logit, and keep the other methods as challengers.
2. **Recency weights counted back from yesterday.** Weight of a day = 0.5 ^ (age in days / half-life). Try half-lives of **1 week, 2 weeks, 1 month and 1 semester**. The current one-semester half-life was chosen for a semester-ahead forecast; for next-day forecasts a shorter one may win.
3. **Lag features (yesterday as a predictor, not just a weight).**
   - Was there a ticket in this lot at this hour on the previous class day?
   - Number of tickets in this lot over the last 7 days (and possibly at this hour over the last 7 days).
   - Was there a ticket in this lot at this hour on the same weekday last week? (Monday's "yesterday" is a Sunday, which behaves very differently, so the same-weekday lag may matter more.)

   Lag features often help more than weighting alone, because they pick up short streaks such as a new officer on a route or a crackdown week.

## How to test it honestly

A **walk-forward backtest** that copies the daily routine:

1. For each Fall 2026 class day, train only on the days before it (with the weights and lag features as of that morning).
2. Predict that day for every lot and hour.
3. Score all those one-day-ahead predictions with AUC and deviance, the same scores used in the class project.

Compare, on the same days:

- the current model (one fit, semester-ahead),
- daily retraining with each half-life (1 week, 2 weeks, 1 month, 1 semester),
- daily retraining plus lag features.

Choose the half-life and feature set on an earlier semester (for example Spring 2026), then report Fall 2026, so the final test stays untouched. Keep the daily version only if it beats the current model out of sample.

## Building the tool

1. **Daily data pipeline.** A scheduled job collects yesterday's citations once a day, keeps only lot, time and comment, drops plates, account IDs and all other personal fields at the moment of collection, and appends the result to the lot × day × hour panel. It also flags non-class days (breaks, finals, holidays) and event days, as the class project does.
2. **Model refresh.** Each morning, refit the per-lot models on the updated panel and write a small table: lot, hour, today's predicted chance, and a confidence interval. If the scrape fails or is late, fall back to the last good model and say so in the app.
3. **Simple app.** A web page where a student picks a lot (or sees all 11) and gets today's risk by hour, with the safest and riskiest hours highlighted, plus a "usual pattern" view from the current model. The class project's `outputs/model_results/tables/predictions_lot_hour.csv` can serve as the first version of that usual-pattern view.
4. **Monitoring.** Track each day's predictions against what actually happened, and re-run the backtest every few weeks to check the half-life and features still win.

## Caveats

- **Scraping terms of use.** Check USC's website terms and robots rules before collecting anything automatically, and ask USC Transportation whether there is an official data feed or whether they'd allow it. Collect slowly (once a day) and stop if asked.
- **Privacy.** The raw citations include license plates and account IDs. The pipeline should never store them, and the app must never show them or allow looking up a specific car.
- **It measures enforcement, not personal odds.** The data lists tickets written, not cars parked, so the forecast is the chance that **enforcement is active** in a lot during an hour. It is not one driver's chance of being cited, and a parked car that follows the rules shouldn't get a ticket at any hour. The app should say this plainly.
- **Not a way to dodge rules.** Present it as a planning tool ("when is the lot busiest with enforcement"), not advice on when it's safe to park illegally.
- **Posting delays.** Some tickets may appear online a day or more late, which would make "yesterday" look quieter than it was. Measure the delay before relying on yesterday's data.
- **Feedback effects.** If many students use the tool, parking and enforcement patterns could shift, so the model has to keep learning from new data.
