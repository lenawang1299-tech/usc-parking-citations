# =============================================================================
# R/06_recency_weights.R
# Do the models predict better if recent days count more than old days?
# Refits all six methods with exponential recency weights and compares them
# with the unweighted fits. How every number is calculated:
# outputs/model_results/EXPLANATION.md (section "Recency weights")
#
# 1. Tune: try three half-lives (none, one year, one semester). Train on
#    Fall 2024 to Fall 2025, score on Spring 2026 (validation). Fall 2026 is
#    not touched. Each method keeps the half-life with the lowest average
#    validation deviance.
# 2. Test: refit every method on the full training data (Fall 2024 to
#    Spring 2026) with and without its chosen weights, score both on Fall 2026.
#
# Input : data/processed/model_data.csv
# Output: outputs/model_results/tables/recency_validation.csv     step 1, method x half-life
#         outputs/model_results/tables/recency_test_by_lot.csv    step 2, lot x method
#         outputs/model_results/tables/recency_test_summary.csv   step 2, averages over lots
#         outputs/model_results/figures/5_recency_weights.png     chart of step 2
#
# Run from the repo root:  Rscript R/06_recency_weights.R   (about 10 minutes on 4 cores)
# Needs: data.table, ggplot2, ranger, glmnet, rpart
# =============================================================================

library(data.table)
library(ggplot2)
library(ranger)
library(glmnet)
library(rpart)

out     <- "outputs/model_results"
fig_dir <- file.path(out, "figures")
tab_dir <- file.path(out, "tables")
for (d in c(fig_dir, tab_dir)) dir.create(d, showWarnings = FALSE, recursive = TRUE)

lot_order <- c("McCarthy Way", "Downey Way", "Figueroa St.", "Royal St.", "Shrine",
               "Lot 2", "Jefferson St.", "Flower St.", "Lot V", "37th Place", "Grand Ave.")
methods   <- c("Logit", "Random forest", "Lasso logit", "Pruned tree", "LPM", "Baseline")

# Half-lives in calendar days. "Semester" = half a year, so a day from the
# previous semester counts half as much as a day from the latest one.
half_lives <- c("None" = Inf, "One year" = 365, "One semester" = 182.5)

d <- fread("data/processed/model_data.csv")
d[, `:=`(date     = as.IDate(date),
         hour_f   = factor(hour),
         weekday  = factor(weekday, levels = c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")),
         semester = factor(semester, levels = c("fall", "spring")))]

# ---- Recency weights ---------------------------------------------------------------
# weight = 0.5 ^ (age / half-life), where age = days between that day and the
# last training day. The last day gets weight 1, a day one half-life older gets
# 0.5, two half-lives older 0.25. Weights are rescaled to average 1, so only
# their relative size matters. Half-life Inf gives every day weight 1.
recency_weights <- function(dates, half_life) {
  age <- as.numeric(max(dates) - dates)
  w <- 0.5 ^ (age / half_life)
  w / mean(w)
}

# ---- Scoring (same as R/04_compare_methods.R) ---------------------------------------
clip <- function(p) pmin(pmax(p, 0.001), 0.999)
deviance_per_row <- function(y, p) { p <- clip(p); -2 * mean(y * log(p) + (1 - y) * log(1 - p)) }
auc <- function(y, p) {
  r <- rank(p); n1 <- sum(y == 1); n0 <- sum(y == 0)
  (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}

# ---- The six methods, each taking weights w -----------------------------------------
# Same specifications as R/04_compare_methods.R, with weights added.
# Test rows are never weighted: every Fall 2026 hour counts equally in the score.
fit_logit <- function(tr, te, w) {
  m <- suppressWarnings(glm(any_ticket ~ hour_f + weekday + semester, data = tr,
                            family = binomial, weights = w))   # warns about non-integer weights
  predict(m, te, type = "response")
}

fit_lpm <- function(tr, te, w) {
  m <- lm(any_ticket ~ hour_f + weekday + semester, data = tr, weights = w)
  predict(m, te)
}

fit_rf <- function(tr, te, w) {
  # randomForest can't take weights, so the forest here uses ranger, where each
  # tree's bootstrap sample draws days in proportion to their weight. Same
  # settings as R/04: 500 regression trees, mtry 1, leaves of at least 5.
  m <- ranger(any_ticket ~ hour + weekday + semester, data = tr, num.trees = 500,
              mtry = 1, min.node.size = 5, case.weights = w, seed = 460, num.threads = 1)
  predict(m, te)$predictions
}

lasso_x <- function(d) model.matrix(~ hour_f * weekday * semester, data = d)[, -1]

fit_lasso <- function(tr, te, w) {
  set.seed(460)
  days   <- unique(tr$date)
  foldid <- sample(rep(1:10, length.out = length(days)))[match(tr$date, days)]
  cv <- cv.glmnet(lasso_x(tr), tr$any_ticket, family = "binomial", weights = w,
                  type.measure = "deviance", foldid = foldid)
  as.numeric(predict(cv, lasso_x(te), s = "lambda.min", type = "response"))
}

fit_tree <- function(tr, te, w) {
  set.seed(460)
  big <- rpart(any_ticket ~ hour + weekday + semester, data = tr, weights = w, method = "anova",
               control = rpart.control(cp = 0.0005, xval = 10))
  best_cp <- big$cptable[which.min(big$cptable[, "xerror"]), "CP"]
  predict(prune(big, cp = best_cp), te)
}

fit_baseline <- function(tr, te, w) {
  # Weighted share of training days with a ticket in that hour.
  share <- data.table(hour = tr$hour, y = tr$any_ticket, w = w)[, .(p = sum(w * y) / sum(w)), by = hour]
  share$p[match(te$hour, share$hour)]
}

fitters <- list("Logit" = fit_logit, "Random forest" = fit_rf, "Lasso logit" = fit_lasso,
                "Pruned tree" = fit_tree, "LPM" = fit_lpm, "Baseline" = fit_baseline)

# Score every method x half-life on one lot. hl is a named vector of half-lives.
score_lot <- function(tr, te, hl, meths = methods) {
  rbindlist(lapply(names(hl), function(h) {
    w <- recency_weights(tr$date, hl[[h]])
    rbindlist(lapply(meths, function(m) {
      p <- fitters[[m]](tr, te, w)
      data.table(method = m, half_life = h,
                 auc = auc(te$any_ticket, p), deviance = deviance_per_row(te$any_ticket, p))
    }))
  }))
}

run_lots <- function(f) {
  # Lots run in parallel (4 cores); every fit sets its own seed, so results are identical.
  rbindlist(parallel::mclapply(lot_order, mc.cores = 4, FUN = function(l) cbind(lot = l, f(l))))
}

# ---- Step 1: choose the half-life on Spring 2026 -----------------------------------
val <- run_lots(function(l) {
  dl <- d[lot == l & split == "train"]
  score_lot(dl[term != "Spring 2026"], dl[term == "Spring 2026"], half_lives)
})
val_summ <- val[, .(mean_auc = mean(auc), mean_deviance = mean(deviance)), by = .(method, half_life)]
chosen   <- val_summ[, .SD[which.min(mean_deviance)], by = method][, .(method, chosen = half_life)]
val_summ <- merge(val_summ, chosen, by = "method")[, chosen := half_life == chosen]
val_summ[, `:=`(method = factor(method, levels = methods),
                half_life = factor(half_life, levels = names(half_lives)))]
setorder(val_summ, method, half_life)

# ---- Step 2: refit on all training data, score on Fall 2026 ------------------------
test <- run_lots(function(l) {
  tr <- d[lot == l & split == "train"]
  te <- d[lot == l & split == "test"]
  rbindlist(lapply(methods, function(m) {
    h  <- chosen[method == m, chosen]
    hl <- if (h == "None") half_lives["None"] else half_lives[c("None", h)]
    score_lot(tr, te, hl, meths = m)
  }))
})
test[, weighting := ifelse(half_life == "None", "Unweighted", "Weighted")]
test_summ <- test[, .(half_life = half_life[weighting == "Weighted"][1],
                      auc_unweighted = mean(auc[weighting == "Unweighted"]),
                      auc_weighted   = mean(auc[weighting == "Weighted"]),
                      dev_unweighted = mean(deviance[weighting == "Unweighted"]),
                      dev_weighted   = mean(deviance[weighting == "Weighted"]),
                      lots_weighted_better_dev = sum(deviance[weighting == "Weighted"] <
                                                     deviance[weighting == "Unweighted"])),
                  by = method]
test_summ[is.na(half_life), half_life := "None"]

r4 <- function(x) { x <- copy(x); num <- names(x)[sapply(x, is.double)]; x[, (num) := lapply(.SD, round, 4), .SDcols = num]; x }
fwrite(r4(val_summ), file.path(tab_dir, "recency_validation.csv"))
fwrite(r4(test[, .(lot, method, weighting, half_life, auc, deviance)]), file.path(tab_dir, "recency_test_by_lot.csv"))
fwrite(r4(test_summ), file.path(tab_dir, "recency_test_summary.csv"))
print(r4(val_summ)); print(r4(test_summ))

# ---- Chart: Fall 2026 deviance, unweighted vs weighted, per method ------------------
cd <- melt(test_summ, id.vars = c("method", "half_life"), measure.vars = c("dev_unweighted", "dev_weighted"),
           variable.name = "fit", value.name = "deviance")
cd[, fit := ifelse(fit == "dev_unweighted", "Unweighted", "Recency weighted")]
cd[, method := factor(method, levels = rev(test_summ[order(dev_unweighted), method]))]
p <- ggplot(cd, aes(deviance, method, colour = fit)) +
  geom_point(size = 3.5) +
  scale_colour_manual(values = c("Unweighted" = "grey55", "Recency weighted" = "#1d4ed8"), name = NULL) +
  labs(title = "Do recency weights help? Fall 2026 test deviance",
       subtitle = "Average over the 11 lots (lower is better). Half-life chosen per method on Spring 2026.",
       x = "Deviance per row", y = NULL,
       caption = "Trained on Fall 2024 to Spring 2026 class days, tested on Fall 2026. Event days removed.") +
  theme_minimal(base_size = 13) +
  theme(plot.title = element_text(face = "bold"), plot.caption = element_text(hjust = 0, colour = "grey40"),
        panel.grid.minor = element_blank(), legend.position = "top", legend.justification = "left")
ggsave(file.path(fig_dir, "5_recency_weights.png"), p, width = 10, height = 4.5, dpi = 200, bg = "white")
