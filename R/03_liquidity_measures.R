source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

summary_measure <- function(x, name) {
  x <- x[is.finite(x)]
  data.table(
    measure = name,
    n = length(x),
    mean = mean(x),
    median = median(x),
    sd = sd(x),
    p25 = quantile(x, .25),
    p75 = quantile(x, .75),
    minimum = min(x),
    maximum = max(x)
  )
}

overall <- rbind(
  summary_measure(m$quoted_spread, "quoted_spread_dollars"),
  summary_measure(m$quoted_spread_bps, "quoted_spread_bps"),
  summary_measure(m$effective_spread, "effective_spread_dollars"),
  summary_measure(m$effective_spread_bps, "effective_spread_bps"),
  summary_measure(m$realized_spread, "realized_spread_dollars"),
  summary_measure(m$realized_spread_bps, "realized_spread_bps"),
  summary_measure(m$price_impact, "price_impact_dollars")
)
fwrite(overall, "outputs/tables/overall_liquidity.csv")

direction_counts <- m[, .N, by = direction][order(direction)]
direction_counts[, fraction := N / sum(N)]
direction_counts[, direction_label := fifelse(direction == 1, "buyer", fifelse(direction == -1, "seller", "unclassified"))]
fwrite(direction_counts, "outputs/tables/trade_direction_counts.csv")

saveRDS(overall, "outputs/processed/overall_liquidity.rds")
