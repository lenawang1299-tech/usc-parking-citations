# =============================================================================
# 02_make_model_data.R
# Clean, model-ready data for the modeling step (logit, random forest, lasso,
# pruned tree, LPM, baseline). Not used by the preliminary-results charts.
#
# Input : data/interim/panel_main.csv, data/interim/panel_events_kept.csv
#         (built by R/01_build_panel.R; run that first)
# Output: data/processed/model_data.csv              main modeling data
#         data/processed/model_data_events_kept.csv  robustness check (events kept)
# Columns are described in docs/DATA_DICTIONARY.md.
#
# Run from the repo root:  Rscript R/02_make_model_data.R
# Needs: data.table
# =============================================================================

library(data.table)

lot_order <- c("McCarthy Way", "Downey Way", "Figueroa St.", "Royal St.", "Shrine",
               "Lot 2", "Jefferson St.", "Flower St.", "Lot V", "37th Place", "Grand Ave.")

make_model_data <- function(panel) {
  d <- copy(panel)
  d[, weekend := as.integer(weekday %in% c("Sat", "Sun"))]
  d[, lot := factor(lot, levels = lot_order)]
  cols <- c("lot", "date", "term", "split",            # identifiers and split
            "any_ticket", "n_tickets",                  # outcomes
            "hour", "weekday", "weekend", "semester",   # predictors
            intersect("event_lotday", names(d)))        # robustness file only
  d <- d[, ..cols]
  setorder(d, lot, date, hour)
  d
}

main <- make_model_data(fread("data/interim/panel_main.csv"))
rob  <- make_model_data(fread("data/interim/panel_events_kept.csv"))

# Checks: one row per lot x date x hour, binary outcome, no missing values.
stopifnot(!anyDuplicated(main[, .(lot, date, hour)]),
          all(main$any_ticket %in% 0:1),
          !anyNA(main), !anyNA(rob),
          all(main$any_ticket == as.integer(main$n_tickets > 0)))

dir.create("data/processed", showWarnings = FALSE, recursive = TRUE)
fwrite(main, "data/processed/model_data.csv")
fwrite(rob,  "data/processed/model_data_events_kept.csv")

print(main[, .(rows = .N, days = uniqueN(date), share_any_ticket = round(mean(any_ticket), 3)),
           by = split])
