# =============================================================================
# R/05_predictions.R
# Uses the winning method from R/04_compare_methods.R (lasso logit), with the
# recency weights chosen in R/06_recency_weights.R (half-life one semester), to predict
# the chance of a ticket in every lot x hour, for weekdays and weekends, with
# bootstrap 95% confidence intervals, and each lot's safest and riskiest hour.
# Also reruns the predictions with event days kept (robustness check).
# How every number is calculated: outputs/model_results/EXPLANATION.md
#
# Input : data/processed/model_data.csv, data/processed/model_data_events_kept.csv
# Output: outputs/model_results/tables/predictions_lot_hour.csv        every lot x day type x hour, with CIs
#         outputs/model_results/tables/safest_riskiest_hour.csv        one row per lot x day type
#         outputs/model_results/tables/robustness_events_kept.csv      safest/riskiest hour, events kept vs removed
#         outputs/model_results/figures/1_predicted_heatmap.png         lot x hour heatmap, weekday and weekend
#         outputs/model_results/figures/2_royal_st_predicted.png        Royal St. worked example with CIs
#         outputs/model_results/figures/3_downey_way_predicted.png      Downey Way with CIs
#
# Run from the repo root:  Rscript R/05_predictions.R   (about 10 minutes on 4 cores)
# Needs: data.table, ggplot2, glmnet (parallel ships with R)
# =============================================================================

library(data.table)
library(ggplot2)
library(glmnet)

out     <- "outputs/model_results"
fig_dir <- file.path(out, "figures")
tab_dir <- file.path(out, "tables")
for (d in c(fig_dir, tab_dir)) dir.create(d, showWarnings = FALSE, recursive = TRUE)
B   <- 500                                   # bootstrap replications

lot_order <- c("McCarthy Way", "Downey Way", "Figueroa St.", "Royal St.", "Shrine",
               "Lot 2", "Jefferson St.", "Flower St.", "Lot V", "37th Place", "Grand Ave.")
wd_levels <- c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

load_data <- function(file) {
  d <- fread(file)
  d[, `:=`(hour_f   = factor(hour),
           weekday  = factor(weekday, levels = wd_levels),
           semester = factor(semester, levels = c("fall", "spring")))]
  d
}

# Recency weights (see R/06_recency_weights.R): a day's weight halves for every
# half-life (one semester = 182.5 days) it lies before the latest day in the data.
half_life <- 182.5
recency_weights <- function(dates, half_life) {
  age <- as.numeric(max(as.IDate(dates)) - as.IDate(dates))
  w <- 0.5 ^ (age / half_life)
  w / mean(w)
}

# Same design as in R/04_compare_methods.R: all hour x weekday x semester interactions.
lasso_x <- function(d) model.matrix(~ hour_f * weekday * semester, data = d)[, -1]

# The grid we predict for: every hour x weekday x semester (14 x 7 x 2 = 196 cells).
grid <- CJ(hour = 7:20, weekday = factor(wd_levels, levels = wd_levels),
           semester = factor(c("fall", "spring"), levels = c("fall", "spring")))
grid[, hour_f := factor(hour, levels = 7:20)]
grid[, daytype := ifelse(weekday %in% c("Sat", "Sun"), "Weekend", "Weekday")]
x_grid <- lasso_x(grid)

# Turn 196 cell predictions into 28 numbers: for each hour, the average over
# Mon-Fri (weekday) or Sat-Sun (weekend), and over fall and spring equally.
by_daytype <- function(p) grid[, .(hour, daytype, p)][, .(p = mean(p)), by = .(daytype, hour)]

# ---- Final model for one lot -------------------------------------------------------
# Now that the method is chosen, it is refit on ALL class days (train + test,
# Fall 2024 to Fall 2026) so the forecast uses every day we have, with recent
# days weighted more.
# The penalty (lambda) is picked by 10-fold CV with whole days as folds.
fit_lot <- function(d) {
  w <- recency_weights(d$date, half_life)
  set.seed(460)
  days   <- unique(d$date)
  foldid <- sample(rep(1:10, length.out = length(days)))[match(d$date, days)]
  cv <- cv.glmnet(lasso_x(d), d$any_ticket, family = "binomial", weights = w,
                  type.measure = "deviance", foldid = foldid)
  list(lambda = cv$lambda.min,
       path   = cv$lambda[cv$lambda >= cv$lambda.min],    # penalty path down to lambda.min
       pred   = by_daytype(as.numeric(predict(cv, x_grid, s = "lambda.min", type = "response"))))
}

# ---- Bootstrap for one lot ---------------------------------------------------------
# Resample whole days with replacement (a day keeps all 14 of its hours, since
# hours on the same day are related), refit the lasso at the same lambda, and
# predict again. The 95% CI is the 2.5th to 97.5th percentile of the B predictions.
boot_lot <- function(d, path) {
  lambda <- min(path)
  set.seed(460)
  days   <- unique(d$date)
  rows   <- split(seq_len(nrow(d)), match(d$date, days))
  x_all  <- lasso_x(d)
  w      <- recency_weights(d$date, half_life)   # a resampled day keeps its original weight
  glmnet.control(fdev = 0)     # fit every lambda on the path (no early stop), so lambda.min always exists
  draws  <- list()
  failed <- 0
  # Very rarely the lasso fails to converge on a resample (a lot with few
  # tickets can draw days where one hour-weekday cell never has a ticket).
  # That resample is skipped and a new one is drawn, until B good ones exist.
  while (length(draws) < B) {
    idx <- unlist(rows[sample(length(days), replace = TRUE)], use.names = FALSE)
    p <- tryCatch(suppressWarnings({
      m <- glmnet(x_all[idx, ], d$any_ticket[idx], family = "binomial", weights = w[idx], lambda = path)
      by_daytype(as.numeric(predict(m, x_grid, s = lambda, type = "response")))$p
    }), error = function(e) NULL)
    if (is.null(p)) failed <- failed + 1 else draws[[length(draws) + 1]] <- p
  }
  glmnet.control(factory = TRUE)
  ci <- apply(do.call(cbind, draws), 1, quantile, probs = c(0.025, 0.975))
  data.table(ci_low = ci[1, ], ci_high = ci[2, ], boot_failed = failed)
}

predict_all <- function(d, with_ci) {
  # Lots run in parallel (4 cores); each lot sets its own seed, so results are identical.
  rbindlist(parallel::mclapply(lot_order, mc.cores = 4, FUN = function(l) {
    dl  <- d[lot == l]
    fit <- fit_lot(dl)
    res <- cbind(lot = l, fit$pred)
    if (with_ci) res <- cbind(res, boot_lot(dl, fit$path))
    res
  }))
}

pred     <- predict_all(load_data("data/processed/model_data.csv"), with_ci = TRUE)
pred_rob <- predict_all(load_data("data/processed/model_data_events_kept.csv"), with_ci = FALSE)

# ---- Safest and riskiest hour per lot and day type ---------------------------------
# Safest = hour with the lowest predicted chance; riskiest = the highest.
# "Clearly different" = the two hours' 95% CIs don't overlap.
extremes <- function(p) {
  p[, .(safest_hour = hour[which.min(p)], safest_p = min(p),
        riskiest_hour = hour[which.max(p)], riskiest_p = max(p)), by = .(lot, daytype)]
}
ext <- extremes(pred)
ext <- merge(ext, pred[, .(lot, daytype, safest_hour = hour, safest_ci_low = ci_low, safest_ci_high = ci_high)],
             by = c("lot", "daytype", "safest_hour"))
ext <- merge(ext, pred[, .(lot, daytype, riskiest_hour = hour, riskiest_ci_low = ci_low, riskiest_ci_high = ci_high)],
             by = c("lot", "daytype", "riskiest_hour"))
ext[, clearly_different := riskiest_ci_low > safest_ci_high]
# Evenings are almost always safest, so also give the safest hour during the
# class day (hours starting 9am to 4pm, i.e. 9:00 to 4:59pm).
day <- pred[hour %in% 9:16, .SD[which.min(p)], by = .(lot, daytype)]
ext <- merge(ext, day[, .(lot, daytype, safest_daytime_hour = hour, safest_daytime_p = p,
                          safest_daytime_ci_low = ci_low, safest_daytime_ci_high = ci_high)],
             by = c("lot", "daytype"))
setcolorder(ext, c("lot", "daytype", "safest_hour", "safest_p", "safest_ci_low", "safest_ci_high",
                   "riskiest_hour", "riskiest_p", "riskiest_ci_low", "riskiest_ci_high", "clearly_different",
                   "safest_daytime_hour", "safest_daytime_p", "safest_daytime_ci_low", "safest_daytime_ci_high"))
ext[, lot := factor(lot, levels = lot_order)]
setorder(ext, daytype, lot)

rob <- merge(extremes(pred)[, .(lot, daytype, safest_hour, riskiest_hour, riskiest_p)],
             extremes(pred_rob)[, .(lot, daytype, safest_hour_events_kept = safest_hour,
                                    riskiest_hour_events_kept = riskiest_hour,
                                    riskiest_p_events_kept = riskiest_p)],
             by = c("lot", "daytype"))
rob <- merge(rob, pred[, .(mean_p = mean(p)), by = .(lot, daytype)], by = c("lot", "daytype"))
rob <- merge(rob, pred_rob[, .(mean_p_events_kept = mean(p)), by = .(lot, daytype)], by = c("lot", "daytype"))
rob[, lot := factor(lot, levels = lot_order)]
setorder(rob, daytype, lot)

r4 <- function(x) { x <- copy(x); num <- names(x)[sapply(x, is.double)]; x[, (num) := lapply(.SD, round, 4), .SDcols = num]; x }
pred[, lot := factor(lot, levels = lot_order)]
setorder(pred, daytype, lot, hour)
fwrite(r4(pred), file.path(tab_dir, "predictions_lot_hour.csv"))
fwrite(r4(ext),  file.path(tab_dir, "safest_riskiest_hour.csv"))
fwrite(r4(rob),  file.path(tab_dir, "robustness_events_kept.csv"))
print(r4(ext)); print(r4(rob))

# ---- Charts ------------------------------------------------------------------------
hour_lab <- function(h) ifelse(h == 12, "12pm", ifelse(h < 12, paste0(h, "am"), paste0(h - 12, "pm")))
pct_lab  <- function(s) as.character(round(100 * s))       # whole percent; "0" means under 0.5%
note <- paste("Lasso logit with recency weights (half-life one semester), one model per lot, fit on USC fall and spring class days, Nov 2024 to Nov 2026 (event days removed).",
              "Chance that at least one ticket is written in the lot during that hour.", sep = "\n")
theme_set(theme_minimal(base_size = 13) +
            theme(plot.title = element_text(face = "bold"),
                  plot.caption = element_text(hjust = 0, colour = "grey40"),
                  panel.grid.minor = element_blank(),
                  panel.grid.major.x = element_blank()))

# Chart 1: heatmap. Cells that round to 0% are white; everything else is shaded.
heat <- copy(pred)[, lot := factor(lot, levels = rev(lot_order))]
p1 <- ggplot(heat, aes(hour, lot)) +
  geom_tile(aes(fill = ifelse(round(100 * p) == 0, NA, p)), colour = "grey85") +
  geom_text(aes(label = pct_lab(p)), size = 3) +
  scale_fill_gradient(low = "#dbeafe", high = "#1d4ed8", na.value = "white",
                      labels = scales::percent, name = "Predicted\nchance") +
  scale_x_continuous(breaks = 7:20, labels = hour_lab(7:20), expand = c(0, 0)) +
  facet_wrap(~ daytype, ncol = 1,
             labeller = as_labeller(c(Weekday = "Weekdays (Mon-Fri)", Weekend = "Weekends (Sat-Sun)"))) +
  labs(title = "Predicted chance of a ticket, by lot and hour",
       subtitle = "% chance at least one ticket is written in that hour (white = rounds to 0%)",
       x = "Hour starting", y = NULL, caption = note) +
  theme(panel.grid = element_blank(), strip.text = element_text(face = "bold", hjust = 0))
ggsave(file.path(fig_dir, "1_predicted_heatmap.png"), p1, width = 11, height = 9, dpi = 200, bg = "white")

# Charts 2 and 3: one lot, weekday vs weekend, with 95% bootstrap CIs.
lot_bars <- function(lot_name, file) {
  d <- pred[lot == lot_name]
  p <- ggplot(d, aes(hour, p, fill = daytype)) +
    geom_col(position = position_dodge(0.85), width = 0.8) +
    geom_errorbar(aes(ymin = ci_low, ymax = ci_high), position = position_dodge(0.85),
                  width = 0.3, colour = "grey30") +
    scale_fill_manual(values = c(Weekday = "#2563eb", Weekend = "#f97316"), name = NULL) +
    scale_x_continuous(breaks = 7:20, labels = hour_lab(7:20)) +
    scale_y_continuous(labels = scales::percent, expand = expansion(mult = c(0, 0.05))) +
    labs(title = paste0(lot_name, ": predicted chance of a ticket, by hour"),
         subtitle = "Bars = lasso logit prediction; lines = 95% bootstrap confidence interval",
         x = "Hour starting", y = NULL, caption = note) +
    theme(legend.position = "top", legend.justification = "left")
  ggsave(file.path(fig_dir, file), p, width = 10, height = 5, dpi = 200, bg = "white")
}
lot_bars("Royal St.",  "2_royal_st_predicted.png")
lot_bars("Downey Way", "3_downey_way_predicted.png")
