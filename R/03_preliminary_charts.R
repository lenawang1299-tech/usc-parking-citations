# =============================================================================
# R/03_preliminary_charts.R
# Makes the three preliminary-results charts (raw shares, no model yet).
# How each number is calculated: outputs/preliminary/EXPLANATION.md
#
# Run from the repo root, after R/01_build_panel.R:
#   Rscript R/03_preliminary_charts.R
# Needs: data.table, ggplot2, scales
# =============================================================================

library(data.table)
library(ggplot2)

out     <- "outputs/preliminary"
fig_dir <- file.path(out, "figures")
tab_dir <- file.path(out, "tables")
for (d in c(fig_dir, tab_dir)) dir.create(d, showWarnings = FALSE, recursive = TRUE)
panel <- fread("data/interim/panel_main.csv")

lot_order <- c("McCarthy Way", "Downey Way", "Figueroa St.", "Royal St.", "Shrine",
               "Lot 2", "Jefferson St.", "Flower St.", "Lot V", "37th Place", "Grand Ave.")

# ---- Calculation --------------------------------------------------------------
# share = (class days with >= 1 ticket in that hour) / (class days of that type)
panel[, daytype := ifelse(weekday %in% c("Sat", "Sun"), "Weekend", "Weekday")]
share <- panel[, .(days_with_ticket = sum(any_ticket), days = .N, share = mean(any_ticket)),
               by = .(lot, daytype, hour)]
setorder(share, daytype, lot, hour)
fwrite(share, file.path(tab_dir, "share_lot_hour_daytype.csv"))

# ---- Shared style ---------------------------------------------------------------
hour_lab <- function(h) ifelse(h == 12, "12pm", ifelse(h < 12, paste0(h, "am"), paste0(h - 12, "pm")))
pct_lab  <- function(s) ifelse(s == 0, "0", ifelse(s < 0.005, "<1", round(100 * s)))
note <- paste("USC parking citations, Nov 11 2024 to Nov 11 2026.",
              "Fall and spring class days only; event days removed. Raw shares, before modeling.",
              sep = "\n")
theme_set(theme_minimal(base_size = 13) +
            theme(plot.title = element_text(face = "bold"),
                  plot.caption = element_text(hjust = 0, colour = "grey40"),
                  panel.grid.minor = element_blank(),
                  panel.grid.major.x = element_blank()))

# ---- Chart 1: heatmap, lot x hour, weekday and weekend panels ----------------------
# Cells at exactly 0% are white; anything above 0 is shaded blue.
heat <- copy(share)[, lot := factor(lot, levels = rev(lot_order))]
p1 <- ggplot(heat, aes(hour, lot)) +
  geom_tile(aes(fill = ifelse(share == 0, NA, share)), colour = "grey85") +
  geom_text(aes(label = pct_lab(share)), size = 3) +
  scale_fill_gradient(low = "#dbeafe", high = "#1d4ed8", na.value = "white",
                      labels = scales::percent, name = "Days with\na ticket") +
  scale_x_continuous(breaks = 7:20, labels = hour_lab(7:20), expand = c(0, 0)) +
  facet_wrap(~ daytype, ncol = 1,
             labeller = as_labeller(c(Weekday = "Weekdays (Mon-Fri)", Weekend = "Weekends (Sat-Sun)"))) +
  labs(title = "When enforcement is active, by lot and hour",
       subtitle = "% of class days with at least one ticket in that hour (white = 0%)",
       x = "Hour starting", y = NULL, caption = note) +
  theme(panel.grid = element_blank(), strip.text = element_text(face = "bold", hjust = 0))
ggsave(file.path(fig_dir, "1_heatmap_lot_hour_weekday_weekend.png"), p1,
       width = 11, height = 9, dpi = 200, bg = "white")

# ---- Charts 2 and 3: one lot by hour, weekday vs weekend bars ---------------------
lot_bars <- function(lot_name, file) {
  d <- share[lot == lot_name]
  p <- ggplot(d, aes(hour, share, fill = daytype)) +
    geom_col(position = position_dodge(0.85), width = 0.8) +
    geom_text(aes(label = pct_lab(share)), position = position_dodge(0.85),
              vjust = -0.4, size = 3) +
    scale_fill_manual(values = c(Weekday = "#2563eb", Weekend = "#f97316"), name = NULL) +
    scale_x_continuous(breaks = 7:20, labels = hour_lab(7:20)) +
    scale_y_continuous(labels = scales::percent, expand = expansion(mult = c(0, 0.1))) +
    labs(title = paste0(lot_name, ": share of class days with a ticket, by hour"),
         subtitle = sprintf("%% of class days (%d weekdays, %d weekend days)",
                            d[daytype == "Weekday", days[1]], d[daytype == "Weekend", days[1]]),
         x = "Hour starting", y = NULL, caption = note) +
    theme(legend.position = "top", legend.justification = "left")
  ggsave(file.path(fig_dir, file), p, width = 10, height = 5, dpi = 200, bg = "white")
}
lot_bars("Royal St.",  "2_royal_st_hourly_weekday_weekend.png")
lot_bars("Downey Way", "3_downey_way_hourly_weekday_weekend.png")
