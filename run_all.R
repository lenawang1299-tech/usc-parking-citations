# =============================================================================
# run_all.R
# Rebuilds every data file, table and chart in the repo, in order.
# Run from the repo root:  Rscript run_all.R   (about 20 minutes in total)
# Needs: data.table, ggplot2, glmnet, randomForest, ranger, rpart
# =============================================================================

steps <- c(
  "R/01_build_panel.R",        # raw tickets       -> data/interim/
  "R/02_make_model_data.R",    # panel             -> data/processed/
  "R/03_preliminary_charts.R", # raw shares        -> outputs/preliminary/
  "R/04_compare_methods.R",    # six methods       -> outputs/model_results/
  "R/05_predictions.R",        # lasso predictions -> outputs/model_results/
  "R/06_recency_weights.R",    # recency weights   -> outputs/model_results/
  "R/07_predictions_dow.R"     # day-of-week predictions -> outputs/model_results/
)

for (s in steps) {
  cat("\n==== Running", s, "====\n")
  status <- system2("Rscript", s)
  if (status != 0) stop("Step failed: ", s)
}
cat("\nAll steps finished.\n")
