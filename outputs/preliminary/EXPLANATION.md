# Preliminary results: how the charts and numbers are made

> **Preliminary.** These are raw shares taken straight from the data. No model has been fitted yet and there are no confidence intervals. The models (logit, random forest, lasso, pruned tree, LPM) come next; see [`docs/PROJECT_PLAN.md`](../../docs/PROJECT_PLAN.md).

## ⚠️ What we excluded, and why

Starting point: **81,693 tickets** (Nov 11 2024 to Nov 11 2026). The charts use **34,676**. The counts add up: 81,693 − 22,939 − 8,146 − 110 − 15,822 = 34,676.

| # | Excluded | How much | Why |
|---|---|---|---|
| 1 | **Lots outside the 11 main-campus lots**: Health Sciences Campus lots (P1, P8, P10, P12, P14, Valley Lot), SSRI Lot, red zones, loading docks and small lots | 22,939 tickets | The question is about main campus (University Park). Small lots have too few tickets to estimate an hourly pattern. The 11 lots kept are exactly the UPC lots on USC's parking rates sheet with at least 900 tickets. |
| 2 | **Event lot-days**: every lot-day with a ticket whose Comment mentions "event" (e.g. "No Event payment detected"), including that day's non-event tickets | 366 lot-days, 8,146 tickets | Game days, concerts and shows have special event parking and much heavier enforcement. We want to predict **normal** days. Removing the whole lot-day, not just the event tickets, keeps event-day enforcement out of the normal-day pattern. |
| 3 | **Non-school days**: summer and spring finals (228 days), fall finals and winter break (74 days), recesses and holidays: fall recess, Thanksgiving, spring recess, Labor Day, MLK Day, Presidents' Day, Veterans Day (38 days) | 340 of 731 days; 15,822 tickets (12,657 + 1,935 + 1,230) | The question is about the **normal schooling period**. Parking demand and enforcement differ when classes aren't running, and including those days would mix in a different pattern. 391 class days are kept. |
| 4 | **Hours before 7am and from 9pm on** | 110 tickets (on kept lot-days) | Few tickets fall in these hours (about 2% overall), too few to estimate. |
| 5 | **Columns never used**: Plate, Account ID, Vehicle, Color, Current Status (including appeals) | — | Plates and account IDs are personal data and never appear in any output. Ticket status and appeal results are not predictors: a ticket shows enforcement was present even if it was later overturned, so every ticket is counted. |

These exclusions, and the reasons for them, are also recorded in [`DECISION_LOG.md`](../../DECISION_LOG.md) (rows 20, 23, 24, 26, 28, 30 and 36).

## Files in this folder

| File | What it is |
|---|---|
| `figures/1_heatmap_lot_hour_weekday_weekend.png` | Chart 1: lot × hour heatmap, with weekday and weekend panels |
| `figures/2_royal_st_hourly_weekday_weekend.png` | Chart 2: Royal St. Structure by hour, weekday vs weekend bars |
| `figures/3_downey_way_hourly_weekday_weekend.png` | Chart 3: Downey Way Structure by hour, weekday vs weekend bars |
| `tables/share_lot_hour_daytype.csv` | Every number shown in the three charts |
| [`R/03_preliminary_charts.R`](../../R/03_preliminary_charts.R) | The R code that makes the CSV and the three charts |

## How to reproduce

From the repo root, in R (packages `data.table`, `ggplot2`, `scales`):

```r
source("R/01_build_panel.R")         # step 1: build the panel (data/interim/panel_main.csv)
source("R/03_preliminary_charts.R")  # step 2: shares and charts (this folder)
```

## Step 1: from tickets to a panel (`R/01_build_panel.R`)

1. **Read only three columns** from `data/raw/usc_parking_tickets_20261113.csv`: Location, Comment and Issue Date and Time. Plates, account IDs, vehicle, color and ticket status are never read, so they can't appear in any result.
2. **Keep the 11 main-campus lots:** McCarthy Way, Downey Way, Figueroa St., Royal St., Shrine, Lot 2, Jefferson St., Flower St., Lot V, 37th Place and Grand Ave. That's 58,754 tickets.
3. **Remove events.** A ticket is an event ticket if its Comment contains "event" (any capitalization), for example "No Event payment detected". There are 6,153 of them. Any **lot-day** with an event ticket is removed entirely: 366 lot-days, 8,146 tickets. That leaves 50,608 tickets on normal days.
4. **Keep only normal school days.** Using USC's academic calendars, keep only regular class days in the fall and spring semesters, from the first to the last day of classes, weekends included. Summer, winter break, study days and finals, fall and spring recess, Thanksgiving and university holidays (Labor Day, MLK Day, Presidents' Day, Veterans Day) are dropped. That leaves **391 class days**:

   | Term | Class period used | Class days |
   |---|---|---|
   | Fall 2024 | Nov 11 (data starts) to Dec 6, 2024 | 21 |
   | Spring 2025 | Jan 13 to May 2, 2025 | 100 |
   | Fall 2025 | Aug 25 to Dec 5, 2025 | 94 |
   | Spring 2026 | Jan 12 to May 1, 2026 | 100 |
   | Fall 2026 (test set) | Aug 24 to Nov 10, 2026 (data ends Nov 11, Veterans Day) | 76 |

   Sources: [usc.edu/academic-calendar](https://usc.edu/academic-calendar/) and [arr.usc.edu](https://arr.usc.edu/registration-calendar/) for Fall 2026. USC no longer posts older calendars, so the earlier terms come from USC unit calendars ([Marshall 2024-25](https://students.marshall.usc.edu/sites/default/files/2024-07/Marshall%20Fact%20Sheet%202024-2025.pdf), [Dworak-Peck](https://dworakpeck.usc.edu/student-life/enrollment-services/calendar)). These could be off by a day from the official undergraduate calendar. The exact dates are listed in `R/01_build_panel.R` and are easy to edit.
5. **Build the grid.** Make one row for every lot × class day × hour from 7am to 8pm, where hour 12 means 12:00 to 12:59. Count the tickets in each row; a row with no ticket gets 0. Lot-days with an event are left out. That gives 56,798 rows, holding 34,676 tickets.
6. **Outcome:** `any_ticket` = 1 if the row has at least one ticket, otherwise 0.

## Step 2: the share in each chart (`R/03_preliminary_charts.R`)

Each day is labeled **Weekday** (Mon to Fri) or **Weekend** (Sat, Sun). For each lot, day type and hour:

```
share = (number of normal class days with at least one ticket in that hour)
        ÷ (number of normal class days of that type)
```

In R this is `mean(any_ticket)` grouped by lot, day type and hour.

**Worked example: Royal St., weekday, 12pm.** Royal St. has 283 normal class weekdays. On 132 of them, at least one ticket was written between 12:00 and 12:59. 132 ÷ 283 = **47%**. On class weekends it's 7 of 105 days = **7%**.

**Another example: Downey Way, weekday, 8am.** 149 of 280 normal class weekdays = **53%**.

The number of days differs a little by lot (for example 283 weekdays for Royal St. and 280 for Downey Way) because each lot loses only its own event days.

### Things to know when reading the numbers

- **It counts days, not tickets.** A day with ten tickets at noon counts the same as a day with one.
- **It measures enforcement, not personal risk.** 47% means that on almost half of normal class weekdays an officer wrote at least one ticket at Royal St. in the noon hour. It does **not** mean a driver has a 47% chance of a ticket. We only see tickets, not every car that parked.
- **Compare hours within a lot, not lots with each other.** Bigger lots get more tickets simply because they hold more cars.
- **All five terms are used** (train and test together), because this is description, not a model test.

## How each chart is drawn

**Chart 1, heatmap.** Rows are lots, columns are hours. The top panel shows weekdays and the bottom panel weekends. Each cell shows the share as a whole percent and is coloured on one blue scale, from light (low) to dark (high). Both panels use the **same scale**, so their colours can be compared.
- **White cell = exactly 0%**: no ticket in that hour on any normal day of that type.
- **"<1"** means above 0% but below 0.5%, so it still gets a light blue colour, which makes it different from a true zero.

**Charts 2 and 3, bar charts.** For one lot, each hour has two bars: blue for weekdays and orange for weekends. The label above each bar is the share as a whole percent. The subtitle gives the number of class days behind each colour.

## Main takeaways (preliminary)

- **Weekdays are much riskier than weekends.** Across all lots and hours, 18% of weekday lot-hours have a ticket, compared with 4% on weekends.
- **Royal St.:** on weekdays, tickets are likely from 8am to 4pm (29% to 47%), peaking at noon (47%). Risk falls from 5pm (23%) to 8pm (4%). On weekends it's 11% or less in every hour except 10am (21%), and 0% from 5pm on.
- **Downey Way:** on weekdays, tickets peak at 8am (53%) and noon (55%), and fall to 4% by 8pm. On weekends, tickets cluster from 10am to 11am (22% to 25%).
- **Evening is the safest time** at almost every lot. On weekends, almost no lot gets tickets after 5pm.
