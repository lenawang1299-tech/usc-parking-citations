# =============================================================================
# 01_build_panel.R
# Build the lot x day x hour panel for the "safest hour to park" project.
#
# Input : data/raw/usc_parking_tickets_20261113.csv  (raw tickets, contains personal
#         data: Plate and Account ID are NEVER written to any output)
# Output: data/interim/panel_main.csv        main panel (class days only, event lot-days removed)
#         data/interim/panel_events_kept.csv   robustness panel (events kept + flag)
#         data/interim/panel_build_summary.csv ticket counts at each cleaning step
#
# Run from the repo root:  Rscript R/01_build_panel.R
# Needs: data.table
# See docs/PROJECT_PLAN.md for the design and DECISION_LOG.md for decisions.
# =============================================================================

suppressPackageStartupMessages(library(data.table))

# ---- Settings ---------------------------------------------------------------
raw_file   <- "data/raw/usc_parking_tickets_20261113.csv"
out_dir    <- "data/interim"
first_day  <- as.Date("2024-11-11")   # first day in the data
last_day   <- as.Date("2026-11-11")   # last day in the data
hours_kept <- 7:20                    # hour slots 7:00-7:59 ... 20:59 = 7am to 9pm
test_term  <- "Fall 2026"            # test set; earlier terms are training

# The 11 main-campus (UPC) lots with >= 900 tickets (DECISION_LOG #26, #28).
# Names in the raw file -> short labels used in tables and charts.
lots <- c(
  "McCarthy Way Structure"  = "McCarthy Way",
  "Downey Way Structure"    = "Downey Way",
  "Figueroa St. Structure"  = "Figueroa St.",
  "Royal St. Structure"     = "Royal St.",
  "Shrine Structure"        = "Shrine",
  "Lot 2"                   = "Lot 2",
  "Jefferson St. Structure" = "Jefferson St.",
  "Flower St. Structure"    = "Flower St.",
  "Lot V"                   = "Lot V",
  "37th Place"              = "37th Place",
  "Grand Ave. Structure"    = "Grand Ave."
)

# School-term calendar (DECISION_LOG #36). Only regular class days are kept:
# from the first to the last day of classes in each fall/spring semester,
# minus recesses and university holidays. Weekends inside a term are kept.
# Dropped: summer, winter break, study days and final exams, spring recess,
# fall recess, Thanksgiving, and holidays with no classes.
# Sources: usc.edu/academic-calendar and arr.usc.edu (Fall 2026); USC Marshall
# 2024-25 fact sheet (Fall 2024, Spring 2025); USC Dworak-Peck campus calendars
# (Fall 2025, Spring 2026). Pre-2026 dates come from unit calendars, so they
# could differ by a day from the official session 001 calendar.
terms <- data.table(
  term     = c("Fall 2024", "Spring 2025", "Fall 2025", "Spring 2026", "Fall 2026"),
  semester = c("fall", "spring", "fall", "spring", "fall"),
  start    = as.Date(c("2024-08-26", "2025-01-13", "2025-08-25", "2026-01-12", "2026-08-24")),
  end      = as.Date(c("2024-12-06", "2025-05-02", "2025-12-05", "2026-05-01", "2026-12-04"))
)
no_class <- rbind(  # recesses and holidays inside the terms
  data.table(start = "2024-09-02", end = "2024-09-02", why = "Labor Day"),
  data.table(start = "2024-10-10", end = "2024-10-11", why = "Fall recess"),
  data.table(start = "2024-11-27", end = "2024-12-01", why = "Thanksgiving"),
  data.table(start = "2025-01-20", end = "2025-01-20", why = "MLK Day"),
  data.table(start = "2025-02-17", end = "2025-02-17", why = "Presidents' Day"),
  data.table(start = "2025-03-16", end = "2025-03-23", why = "Spring recess"),
  data.table(start = "2025-09-01", end = "2025-09-01", why = "Labor Day"),
  data.table(start = "2025-10-09", end = "2025-10-10", why = "Fall recess"),
  data.table(start = "2025-11-11", end = "2025-11-11", why = "Veterans Day"),
  data.table(start = "2025-11-26", end = "2025-11-30", why = "Thanksgiving"),
  data.table(start = "2026-01-19", end = "2026-01-19", why = "MLK Day"),
  data.table(start = "2026-02-16", end = "2026-02-16", why = "Presidents' Day"),
  data.table(start = "2026-03-15", end = "2026-03-22", why = "Spring recess"),
  data.table(start = "2026-09-07", end = "2026-09-07", why = "Labor Day"),
  data.table(start = "2026-10-08", end = "2026-10-09", why = "Fall recess"),
  data.table(start = "2026-11-11", end = "2026-11-11", why = "Veterans Day")
)
no_class_days <- do.call(c, Map(function(a, b) seq(as.Date(a), as.Date(b), by = "day"),
                                no_class$start, no_class$end))

# One row per class day, with its term and semester.
class_days <- terms[, .(date = seq(start, end, by = "day")), by = .(term, semester)]
class_days <- class_days[date >= first_day & date <= last_day & !(date %in% no_class_days)]
class_days[, term := factor(term, levels = terms$term)]
class_days[, semester := factor(semester, levels = c("fall", "spring"))]

# ---- 1. Read raw tickets, keep only the columns we are allowed to use --------
raw <- fread(raw_file, encoding = "UTF-8",
             select = c("Location", "Comment", "Issue Date and Time"))
setnames(raw, c("location", "comment", "issued"))
n_raw <- nrow(raw)

# Parse time as text-based clock time (UTC tz avoids DST gaps; values are PT).
ts <- as.POSIXct(raw$issued, format = "%m/%d/%Y %I:%M %p", tz = "UTC")
stopifnot(!anyNA(ts))
raw[, date := as.Date(ts)]
raw[, hour := as.integer(format(ts, "%H"))]

# ---- 2. Main-campus sample --------------------------------------------------
tk <- raw[location %in% names(lots)]
tk[, lot := factor(lots[location], levels = unname(lots))]
n_lots <- nrow(tk)

# ---- 3. Events: tickets whose Comment mentions "event" (any case) -----------
tk[, event_ticket := grepl("event", comment, ignore.case = TRUE)]
event_lotdays <- unique(tk[event_ticket == TRUE, .(lot, date)])
event_lotdays[, event_lotday := 1L]
tk <- merge(tk, event_lotdays, by = c("lot", "date"), all.x = TRUE)
tk[is.na(event_lotday), event_lotday := 0L]

n_event_tix      <- tk[event_ticket == TRUE, .N]
n_on_event_days  <- tk[event_lotday == 1L, .N]
n_normal         <- tk[event_lotday == 0L, .N]
n_normal_window  <- tk[event_lotday == 0L & hour %in% hours_kept, .N]

# ---- 4. Full grid: every lot x calendar day x hour, zeros filled ------------
grid <- CJ(lot  = factor(unname(lots), levels = unname(lots)),
           date = seq(first_day, last_day, by = "day"),
           hour = hours_kept)

count_tickets <- function(d) d[hour %in% hours_kept, .(n_tickets = .N), by = .(lot, date, hour)]

add_vars <- function(p) {
  p[is.na(n_tickets), n_tickets := 0L]
  p[, any_ticket := as.integer(n_tickets > 0)]
  # wday(): 1 = Sunday ... 7 = Saturday (locale independent)
  p[, weekday := factor(c("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")[wday(date)],
                        levels = c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"))]
  p <- merge(p, class_days, by = "date")     # keeps class days only, adds term + semester
  p[, split := factor(ifelse(term == test_term, "test", "train"),
                      levels = c("train", "test"))]
  setorder(p, lot, date, hour)
  p
}

# Main panel: drop event tickets AND every lot-day that had one.
main <- merge(grid, count_tickets(tk[event_lotday == 0L]),
              by = c("lot", "date", "hour"), all.x = TRUE)
main <- merge(main, event_lotdays, by = c("lot", "date"), all.x = TRUE)
main <- main[is.na(event_lotday)][, event_lotday := NULL]
main <- add_vars(main)
setcolorder(main, c("lot", "date", "hour", "weekday", "term", "semester", "split",
                    "any_ticket", "n_tickets"))

# Robustness panel: all lot-days, event tickets kept, flag for event lot-days.
rob <- merge(grid, count_tickets(tk), by = c("lot", "date", "hour"), all.x = TRUE)
rob <- merge(rob, event_lotdays, by = c("lot", "date"), all.x = TRUE)
rob[is.na(event_lotday), event_lotday := 0L]
rob <- add_vars(rob)
setcolorder(rob, c("lot", "date", "hour", "weekday", "term", "semester", "split",
                   "event_lotday", "any_ticket", "n_tickets"))

# ---- 5. Checks ----------------------------------------------------------------
n_class_window <- tk[event_lotday == 0L & hour %in% hours_kept & date %in% class_days$date, .N]
stopifnot(sum(main$n_tickets) == n_class_window)
stopifnot(!anyDuplicated(main[, .(lot, date, hour)]))
stopifnot(nrow(rob) == length(lots) * nrow(class_days) * length(hours_kept))

summary_tab <- data.table(
  step = c("All tickets in raw file",
           "Tickets in the 11 main-campus lots",
           "  of which event tickets (Comment mentions 'Event')",
           "  of which on event lot-days (dropped)",
           "Tickets on normal lot-days, all dates and hours",
           "Tickets on normal lot-days, 7am-9pm",
           "Tickets on normal lot-days, 7am-9pm, class days only (in main panel)",
           "Event lot-days dropped (all dates)",
           "Class days in the data (Nov 11 2024 - Nov 11 2026)",
           "Main panel rows (lot x class day x hour)",
           "Main panel rows, train (Fall 2024 - Spring 2026)",
           "Main panel rows, test (Fall 2026)",
           "Share of main-panel rows with any ticket"),
  value = c(n_raw, n_lots, n_event_tix, n_on_event_days, n_normal, n_normal_window,
            n_class_window, nrow(event_lotdays), nrow(class_days), nrow(main),
            main[split == "train", .N], main[split == "test", .N],
            round(mean(main$any_ticket), 4))
)
print(class_days[, .(class_days = .N, first = min(date), last = max(date)), by = term])
summary_tab[, value := sapply(value, format, big.mark = ",", scientific = FALSE)]
print(summary_tab)

# ---- 6. Save (no plates, account IDs, vehicles or colors) -------------------
dir.create(out_dir, showWarnings = FALSE)
fwrite(main,        file.path(out_dir, "panel_main.csv"))
fwrite(rob,         file.path(out_dir, "panel_events_kept.csv"))
fwrite(summary_tab, file.path(out_dir, "panel_build_summary.csv"))
cat("Saved panels to", out_dir, "\n")
