# Methods comparison

> Working draft. The plan is still evolving and more pieces will be added later.

Planning notes for the Econ460 final project: **for each USC parking lot, which hours of the day have the lowest chance of a citation?**

This is a prediction question, not a causal one (Lectures 1 and 6). So we choose methods by how well they predict on data they have not seen.

## Common setup (same for every method)

- **Unit:** one lot × day × hour, from 7am to 9pm. Hours with no ticket count as 0.
- **Outcome:** 1 if at least one ticket was written in that lot-hour, otherwise 0.
- **Explanatory variables:** hour, day of week, semester period (fall, spring, summer or break).
- **Events (decided):** the goal is to predict normal days, so the main model removes events. We drop every ticket whose Comment mentions "Event" (about 6,200 tickets), plus every lot-day that had an event ticket. Robustness check: refit with events kept and an event-day flag, and report how much events raise ticket risk. We don't use that flag in the main model, because it is built from the tickets themselves, which would make the model circular.
- **Ticket status (decided):** appeal results and other status fields are never used as predictors. Every ticket counts as a sign that enforcement was present, whatever happened to it afterwards.
- **Lot capacity (decided: not used):** each model compares hours within one lot, where capacity is constant, so capacity drops out. USC also doesn't publish space counts for most structures. Only the Shrine Structure's figure, about 1,300 spaces, is public.
- **Sample:** main (University Park) campus only. One separate model for each of the 11 main-campus lots with at least 900 tickets: McCarthy Way, Downey Way, Figueroa St., Royal St., Shrine, Lot 2, Jefferson St., Flower St., Lot V, 37th Place and Grand Ave. Together they hold about 72% of all tickets. This matches the 11 UPC locations on USC Transportation's rates sheet. Health Sciences Campus lots (P1, P8, P10, P12, P14, Valley Lot) are excluded. SSRI Lot is not on the rates sheet for either campus and is excluded.
- **Train / test:** train on Nov 2024 to Jun 2026, test on Fall 2026.
- **How we pick the winner:** out-of-sample deviance and ROC/AUC on the Fall 2026 test set (Lectures 4 and 5), plus K-fold CV inside the training data where a method needs tuning.
- **Recency weights (added Nov 30):** because the data is a time series, every method was also fit with weights that halve for every half-life a day lies in the past (half-lives tried: none, one year, one semester; chosen on Spring 2026 validation, before touching Fall 2026). The weights improved all six methods slightly on Fall 2026, and lasso logit stayed best, so the final model is a recency-weighted lasso logit with a one-semester half-life. Details: `outputs/model_results/EXPLANATION.md`, script `R/06_recency_weights.R`.

## Methods we can use, ranked from most to least likely to win

The ranking is our guess before seeing results. We fit all six on each lot and let the test set decide.

| # | Method (lecture) | Why it fits | Main drawback |
|---|---|---|---|
| 1 | **Logit** with hour, weekday, semester (L3) | Built for 0/1 outcomes. Gives a clear probability for each hour and supports bootstrap CIs. Easy with `glm(..., family = binomial)`. | We have to add interactions (for example hour × weekday) ourselves. |
| 2 | **Random forest** (L7) | Finds interactions automatically. Often the most accurate, and needs little tuning. | Black box: no coefficients and no simple CI per hour. Use variable importance instead. |
| 3 | **Lasso logit** with all hour × weekday × semester interactions (L4) | Lets each weekday have its own hourly pattern, with CV keeping it from overfitting. | With only a few variables, the gain over plain logit may be small. The usual CIs don't hold after lasso (L2). |
| 4 | **Classification tree**, pruned with CV (L7) | Gives readable "safe" and "risky" time windows. Good for slides. | Unstable and usually less accurate than a forest. |
| 5 | **Linear probability model** (OLS on the 0/1 outcome) (L3) | The simplest regression. Coefficients read directly as percentage points. | Can predict below 0% or above 100%, which the slides warn about. |
| 6 | **Baseline:** share of past days with a ticket in each hour (binned sample mean, L4) | Fully transparent. Every other model has to beat it. | Ignores weekday and semester. |

### Tools we use but don't rank

| Tool (lecture) | Role |
|---|---|
| Bootstrap (L2) | Confidence intervals for each hour's predicted chance of a ticket, for example to check whether 4pm is really safer than noon. |
| K-fold cross-validation (L4) | Tunes the lasso penalty and the tree size. |
| Deviance, ROC / AUC, sensitivity and specificity (L3 to L5) | Compare all methods on the Fall 2026 test set. |

## Methods we are not using, and why

| Method (lecture) | Why not |
|---|---|
| Randomized experiments, regression discontinuity, difference-in-differences, instrumental variables (L6) | These are causal designs that need a treatment or a policy change. Our question is prediction. |
| Causal trees and propensity-score methods (L7) | These predict treatment effects, and there is no treatment here. |
| Multinomial logit (L5) | It would predict *which hour* a ticket falls in. That is the share of tickets across hours, not the risk in each hour, and it can't account for hours with no tickets. |
| K-means clustering, PCA (L8) | Unsupervised, with no outcome to predict. At most one exploratory slide grouping lots by their hourly ticket pattern. |

## Known caveats

- The data has tickets only, with no count of cars that parked without one, so the outcome means "enforcement was active," not a personal chance of a ticket.
- With 11 separate lot models, a few "safe hours" will look real by chance. Focus on large gaps backed by the bootstrap CIs.
- Results compare hours within a lot, not lots against each other, because lot size differs.
- Lots with fewer than 1,000 tickets are left out because they have too little data.
