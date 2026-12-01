# =============================================================================
# R/07_predictions_dow.R
# Same final model as R/05_predictions.R (lasso logit per lot, recency weights
# with a one-semester half-life, CV penalty, 500 day-level bootstrap resamples,
# set.seed(460)), but reports each day of the week separately instead of the
# weekday / weekend averages. Feeds the day-of-week view of the portfolio tool.
# How every number is calculated: outputs/model_results/EXPLANATION.md
#
# Input : data/processed/model_data.csv
#         outputs/model_results/tables/predictions_lot_hour.csv   (read only, for the check)
# Output: outputs/model_results/tables/predictions_lot_dow_hour.csv   every lot x day of week x hour, with CIs
#
# Check: the weekday / weekend rows of predictions_lot_hour.csv are averages of
# these day-level predictions (Mon-Fri and Sat-Sun). The script recomputes them
# from the same fits and bootstrap draws and stops if they don't match.
#
# Run from the repo root:  Rscript R/07_predictions_dow.R   (about 4 minutes on 4 cores)
# Needs: data.table, glmnet (parallel ships with R)
# =============================================================================

suppressPackageStartupMessages({ library(data.table); library(glmnet) })

tab_dir <- "outputs/model_results/tables"
B <- 500                                     # bootstrap replications (as in R/05)

lot_order <- c("McCarthy Way", "Downey Way", "Figueroa St.", "Royal St.", "Shrine",
               "Lot 2", "Jefferson St.", "Flower St.", "Lot V", "37th Place", "Grand Ave.")
wd_levels <- c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

# ---- Everything in this block is identical to R/05_predictions.R -------------------
load_data <- function(file) {
  d <- fread(file)
  d[, `:=`(hour_f   = factor(hour),
           weekday  = factor(weekday, levels = wd_levels),
           semester = factor(semester, levels = c("fall", "spring")))]
  d
}
half_life <- 182.5
recency_weights <- function(dates, half_life) {
  age <- as.numeric(max(as.IDate(dates)) - as.IDate(dates))
  w <- 0.5 ^ (age / half_life)
  w / mean(w)
}
lasso_x <- function(d) model.matrix(~ hour_f * weekday * semester, data = d)[, -1]
grid <- CJ(hour = 7:20, weekday = factor(wd_levels, levels = wd_levels),
           semester = factor(c("fall", "spring"), levels = c("fall", "spring")))
grid[, hour_f := factor(hour, levels = 7:20)]
grid[, daytype := ifelse(weekday %in% c("Sat", "Sun"), "Weekend", "Weekday")]
x_grid <- lasso_x(grid)
by_daytype <- function(p) grid[, .(hour, daytype, p)][, .(p = mean(p)), by = .(daytype, hour)]
# -------------------------------------------------------------------------------------

# New: for each day of week and hour, the average of the fall and spring predictions
# (fall and spring weighted equally, as in R/05). 7 x 14 = 98 numbers per lot.
by_dow <- function(p) grid[, .(hour, dow = weekday, p)][, .(p = mean(p)), by = .(dow, hour)]

# Final fit on all class days: same code as fit_lot() in R/05.
fit_lot <- function(d) {
  w <- recency_weights(d$date, half_life)
  set.seed(460)
  days   <- unique(d$date)
  foldid <- sample(rep(1:10, length.out = length(days)))[match(d$date, days)]
  cv <- cv.glmnet(lasso_x(d), d$any_ticket, family = "binomial", weights = w,
                  type.measure = "deviance", foldid = foldid)
  p196 <- as.numeric(predict(cv, x_grid, s = "lambda.min", type = "response"))
  list(path = cv$lambda[cv$lambda >= cv$lambda.min],
       dow = by_dow(p196), daytype = by_daytype(p196))
}

# Bootstrap: same resamples as boot_lot() in R/05 (same seed, same draws, same
# skipped failures). Each draw's 196 predictions are turned into both the 98
# day-of-week numbers (saved) and the 28 weekday/weekend numbers (for the check).
boot_lot <- function(d, path) {
  lambda <- min(path)
  set.seed(460)
  days   <- unique(d$date)
  rows   <- split(seq_len(nrow(d)), match(d$date, days))
  x_all  <- lasso_x(d)
  w      <- recency_weights(d$date, half_life)
  glmnet.control(fdev = 0)
  draws_dow <- list(); draws_dt <- list()
  failed <- 0
  while (length(draws_dow) < B) {
    idx <- unlist(rows[sample(length(days), replace = TRUE)], use.names = FALSE)
    p <- tryCatch(suppressWarnings({
      m <- glmnet(x_all[idx, ], d$any_ticket[idx], family = "binomial", weights = w[idx], lambda = path)
      as.numeric(predict(m, x_grid, s = lambda, type = "response"))
    }), error = function(e) NULL)
    if (is.null(p)) failed <- failed + 1 else {
      draws_dow[[length(draws_dow) + 1]] <- by_dow(p)$p
      draws_dt[[length(draws_dt) + 1]]   <- by_daytype(p)$p
    }
  }
  glmnet.control(factory = TRUE)
  ci <- function(draws) {
    q <- apply(do.call(cbind, draws), 1, quantile, probs = c(0.025, 0.975))
    data.table(ci_low = q[1, ], ci_high = q[2, ], boot_failed = failed)
  }
  list(dow = ci(draws_dow), daytype = ci(draws_dt))
}

d <- load_data("data/processed/model_data.csv")
res <- parallel::mclapply(lot_order, mc.cores = 4, FUN = function(l) {
  dl  <- d[lot == l]
  fit <- fit_lot(dl)
  bt  <- boot_lot(dl, fit$path)
  list(dow     = cbind(lot = l, fit$dow, bt$dow),
       daytype = cbind(lot = l, fit$daytype, bt$daytype))
})
dow <- rbindlist(lapply(res, `[[`, "dow"))
dt  <- rbindlist(lapply(res, `[[`, "daytype"))

r4 <- function(x) { x <- copy(x); num <- names(x)[sapply(x, is.double)]; x[, (num) := lapply(.SD, round, 4), .SDcols = num]; x }
dow[, lot := factor(lot, levels = lot_order)]
setorder(dow, lot, dow, hour)
setcolorder(dow, c("lot", "dow", "hour", "p", "ci_low", "ci_high", "boot_failed"))
fwrite(r4(dow), file.path(tab_dir, "predictions_lot_dow_hour.csv"))
cat("Wrote", nrow(dow), "rows to predictions_lot_dow_hour.csv\n")

# ---- Check against predictions_lot_hour.csv -----------------------------------------
old <- fread(file.path(tab_dir, "predictions_lot_hour.csv"))

# (a) Averaging the day-of-week predictions gives the weekday / weekend predictions.
avg <- dow[, .(p_avg = mean(p)), by = .(lot, daytype = ifelse(dow %in% c("Sat", "Sun"), "Weekend", "Weekday"), hour)]
chk <- merge(old, avg, by = c("lot", "daytype", "hour"))
stopifnot(nrow(chk) == nrow(old))
cat(sprintf("Max |mean of unrounded day-of-week p - published p|      = %.2e (published p is rounded to 4 decimals)\n",
            max(abs(chk$p_avg - chk$p))))
avg_csv <- r4(dow)[, .(p_avg = mean(p)), by = .(lot, daytype = ifelse(dow %in% c("Sat", "Sun"), "Weekend", "Weekday"), hour)]
chk_csv <- merge(old, avg_csv, by = c("lot", "daytype", "hour"))
cat(sprintf("Max |mean of rounded day-of-week p (CSV) - published p| = %.2e\n",
            max(abs(chk_csv$p_avg - chk_csv$p))))

# (b) The same fits and bootstrap draws reproduce every column of the published file
#     exactly (p, CIs, failed resamples), which shows the model is the same one.
dt[, lot := factor(lot, levels = lot_order)]
setorder(dt, daytype, lot, hour)
same <- isTRUE(all.equal(as.data.frame(r4(dt)), as.data.frame(old[, lot := factor(lot, levels = lot_order)]),
                         check.attributes = FALSE))
cat("Weekday/weekend rows recomputed from the same draws identical to predictions_lot_hour.csv:", same, "\n")
stopifnot(same, max(abs(chk$p_avg - chk$p)) < 5e-5)
