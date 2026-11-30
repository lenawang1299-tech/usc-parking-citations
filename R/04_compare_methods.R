# =============================================================================
# 03_compare_methods.R
# Fits the six methods separately for each of the 11 lots on the training data
# (Fall 2024 to Spring 2026) and scores them on the test data (Fall 2026).
# How every number is calculated: outputs/model_results/EXPLANATION.md
#
# Input : data/processed/model_data.csv              (main comparison)
#         data/processed/model_data_events_kept.csv  (robustness: same comparison)
# Output: outputs/model_results/tables/method_comparison_by_lot.csv          AUC and deviance, lot x method
#         outputs/model_results/tables/method_comparison_summary.csv         averages over lots, wins
#         outputs/model_results/tables/method_comparison_events_kept.csv     same, events kept
#         outputs/model_results/figures/4_method_comparison.png               chart
#
# Run from the repo root:  Rscript R/04_compare_methods.R
# Needs: data.table, ggplot2, randomForest, glmnet, rpart
# =============================================================================

library(data.table)
library(ggplot2)
library(randomForest)
library(glmnet)
library(rpart)

out     <- "outputs/model_results"
fig_dir <- file.path(out, "figures")
tab_dir <- file.path(out, "tables")
for (d in c(fig_dir, tab_dir)) dir.create(d, showWarnings = FALSE, recursive = TRUE)

lot_order <- c("McCarthy Way", "Downey Way", "Figueroa St.", "Royal St.", "Shrine",
               "Lot 2", "Jefferson St.", "Flower St.", "Lot V", "37th Place", "Grand Ave.")
methods   <- c("Logit", "Random forest", "Lasso logit", "Pruned tree", "LPM", "Baseline")

load_data <- function(file) {
  d <- fread(file)
  d[, `:=`(hour_f   = factor(hour),
           weekday  = factor(weekday, levels = c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")),
           semester = factor(semester, levels = c("fall", "spring")))]
  d
}

# ---- Scoring --------------------------------------------------------------------
# Probabilities are kept inside [0.001, 0.999] so one confident miss can't make
# the deviance infinite. The same rule is used for every method.
clip <- function(p) pmin(pmax(p, 0.001), 0.999)

# Mean deviance per row = -2 x average log-likelihood (lower is better).
deviance_per_row <- function(y, p) { p <- clip(p); -2 * mean(y * log(p) + (1 - y) * log(1 - p)) }

# AUC = chance that a random hour WITH a ticket gets a higher predicted
# probability than a random hour WITHOUT one (ties count half). 0.5 = coin flip.
auc <- function(y, p) {
  r  <- rank(p)
  n1 <- sum(y == 1); n0 <- sum(y == 0)
  (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}

# ---- The six methods ------------------------------------------------------------
# Each function takes the training rows and the test rows of one lot and
# returns the predicted probability of a ticket for every test row.
# Predictors: hour, weekday, semester (never ticket status or appeals).

fit_logit <- function(tr, te) {
  m <- glm(any_ticket ~ hour_f + weekday + semester, data = tr, family = binomial)
  predict(m, te, type = "response")
}

fit_lpm <- function(tr, te) {
  m <- lm(any_ticket ~ hour_f + weekday + semester, data = tr)
  predict(m, te)                        # can fall outside 0-1; clipped when scored
}

fit_rf <- function(tr, te) {
  # Regression forest on the 0/1 outcome: each tree's leaf average is a
  # probability, so the forest gives a probability (not just a vote).
  # Hour is numeric so trees can split it into time windows.
  set.seed(460)
  m <- randomForest(any_ticket ~ hour + weekday + semester, data = tr, ntree = 500)
  predict(m, te)
}

lasso_x <- function(d) model.matrix(~ hour_f * weekday * semester, data = d)[, -1]

fit_lasso <- function(tr, te) {
  # All hour x weekday x semester interactions; penalty chosen by 10-fold CV.
  # Folds are whole days, so the hours of one day never sit in two folds.
  set.seed(460)
  days   <- unique(tr$date)
  foldid <- sample(rep(1:10, length.out = length(days)))[match(tr$date, days)]
  cv <- cv.glmnet(lasso_x(tr), tr$any_ticket, family = "binomial",
                  type.measure = "deviance", foldid = foldid)
  as.numeric(predict(cv, lasso_x(te), s = "lambda.min", type = "response"))
}

fit_tree <- function(tr, te) {
  # A regression tree on the 0/1 outcome, so each leaf's prediction is the
  # share of hours with a ticket (a probability). A classification tree that
  # splits on misclassification never splits here: tickets are the minority in
  # every leaf, so "no ticket" is always the best guess and the tree stays one
  # leaf. Grow a big tree, then prune it back to the size with the lowest
  # 10-fold cross-validated error.
  set.seed(460)
  big <- rpart(any_ticket ~ hour + weekday + semester, data = tr, method = "anova",
               control = rpart.control(cp = 0.0005, xval = 10))
  best_cp <- big$cptable[which.min(big$cptable[, "xerror"]), "CP"]
  predict(prune(big, cp = best_cp), te)
}

fit_baseline <- function(tr, te) {
  # Share of training days with a ticket in that hour (ignores weekday and semester).
  share <- tr[, .(p = mean(any_ticket)), by = hour]
  share$p[match(te$hour, share$hour)]
}

fitters <- list("Logit" = fit_logit, "Random forest" = fit_rf, "Lasso logit" = fit_lasso,
                "Pruned tree" = fit_tree, "LPM" = fit_lpm, "Baseline" = fit_baseline)

# ---- Run every method on every lot -------------------------------------------------
compare <- function(d) {
  rbindlist(lapply(lot_order, function(l) {
    tr <- d[lot == l & split == "train"]
    te <- d[lot == l & split == "test"]
    rbindlist(lapply(methods, function(m) {
      p <- fitters[[m]](tr, te)
      data.table(lot = l, method = m, test_rows = nrow(te), test_tickets = sum(te$any_ticket),
                 auc = auc(te$any_ticket, p), deviance = deviance_per_row(te$any_ticket, p))
    }))
  }))
}

summarise <- function(res) {
  res[, `:=`(rank_auc = frank(-auc, ties.method = "min"),
             rank_dev = frank(deviance, ties.method = "min")), by = lot]
  s <- res[, .(mean_auc = mean(auc), mean_deviance = mean(deviance),
               lots_best_auc = sum(rank_auc == 1), lots_best_deviance = sum(rank_dev == 1),
               mean_rank_auc = mean(rank_auc), mean_rank_deviance = mean(rank_dev)), by = method]
  s[order(mean_deviance)]
}

main <- compare(load_data("data/processed/model_data.csv"))
summ <- summarise(main)
rob  <- compare(load_data("data/processed/model_data_events_kept.csv"))
summ_rob <- summarise(rob)

r4 <- function(x) { x <- copy(x); num <- names(x)[sapply(x, is.double)]; x[, (num) := lapply(.SD, round, 4), .SDcols = num]; x }
fwrite(r4(main), file.path(tab_dir, "method_comparison_by_lot.csv"))
fwrite(r4(summ), file.path(tab_dir, "method_comparison_summary.csv"))
fwrite(r4(rbind(cbind(data = "events removed (main)", summ), cbind(data = "events kept", summ_rob))),
       file.path(tab_dir, "method_comparison_events_kept.csv"))
print(summ)
print(summ_rob)

# ---- Chart: test AUC and deviance, one dot per lot, per method ---------------------
long <- melt(main, id.vars = c("lot", "method"), measure.vars = c("auc", "deviance"))
long[, variable := factor(variable, levels = c("auc", "deviance"),
                          labels = c("AUC (higher is better)", "Deviance per row (lower is better)"))]
long[, method := factor(method, levels = rev(summ$method))]
avg <- long[, .(value = mean(value)), by = .(method, variable)]
p <- ggplot(long, aes(value, method)) +
  geom_point(colour = "grey60", size = 2) +
  geom_point(data = avg, colour = "#1d4ed8", size = 4, shape = 18) +
  facet_wrap(~ variable, scales = "free_x") +
  labs(title = "How well each method predicts Fall 2026",
       subtitle = "Grey dot = one lot; blue diamond = average over the 11 lots",
       x = NULL, y = NULL,
       caption = "Trained on Fall 2024 to Spring 2026 class days, tested on Fall 2026. Event days removed.") +
  theme_minimal(base_size = 13) +
  theme(plot.title = element_text(face = "bold"), plot.caption = element_text(hjust = 0, colour = "grey40"),
        panel.grid.minor = element_blank(), strip.text = element_text(face = "bold", hjust = 0))
ggsave(file.path(fig_dir, "4_method_comparison.png"), p, width = 10, height = 4.5, dpi = 200, bg = "white")
