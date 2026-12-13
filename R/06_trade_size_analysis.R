source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

m[, size_category := fifelse(
  SIZE >= 1 & SIZE <= 100, "Small (1-100)",
  fifelse(SIZE <= 1000, "Medium (101-1000)",
  fifelse(SIZE <= 10000, "Large (1001-10000)", "Very large (>10000)")
))]
m <- m[!is.na(size_category)]

size_summary <- m[, .(
  trade_count = .N,
  share_trades = .N / nrow(m),
  valid_quoted_spreads = sum(is.finite(quoted_spread)),
  valid_effective_spreads = sum(is.finite(effective_spread)),
  mean_trade_size = as.numeric(mean(SIZE, na.rm = TRUE)),
  median_trade_size = as.numeric(median(SIZE, na.rm = TRUE)),
  mean_quoted_dollar = mean(quoted_spread, na.rm = TRUE),
  median_quoted_dollar = median(quoted_spread, na.rm = TRUE),
  mean_effective_dollar = mean(effective_spread, na.rm = TRUE),
  median_effective_dollar = median(effective_spread, na.rm = TRUE),
  mean_effective_bps = mean(effective_spread_bps, na.rm = TRUE),
  mean_realized_dollar = mean(realized_spread, na.rm = TRUE),
  median_realized_dollar = median(realized_spread, na.rm = TRUE),
  mean_realized_bps = mean(realized_spread_bps, na.rm = TRUE),
  mean_price_impact = mean(price_impact, na.rm = TRUE),
  cost_observations = sum(is.finite(effective_spread)),
  mean_estimated_cost_per_trade = mean(effective_spread / 2 * SIZE, na.rm = TRUE)
), by = size_category]
size_summary[, share_trades := 100 * share_trades]
fwrite(size_summary, "outputs/tables/trade_size_liquidity.csv")

size_distribution <- m[, .(
  minimum = min(SIZE),
  median = median(SIZE),
  mean = mean(SIZE),
  p75 = quantile(SIZE, .75),
  p90 = quantile(SIZE, .90),
  p95 = quantile(SIZE, .95),
  p99 = quantile(SIZE, .99),
  maximum = max(SIZE)
)]
fwrite(size_distribution, "outputs/tables/trade_size_distribution.csv")

# Sample-relative sensitivity: four nearly equal-count groups, breaking ties by
# source sequence so the grouping is exhaustive and exactly reproducible.
size_order <- order(m$SIZE, m$source_seq)
quartile <- integer(nrow(m))
quartile[size_order] <- pmin(4L, ceiling(seq_len(nrow(m)) * 4 / nrow(m)))
m[, size_quartile := factor(quartile, levels = 1:4,
                            labels = c("Q1 smallest", "Q2", "Q3", "Q4 largest"))]
quantile_size_summary <- m[, .(
  trade_count = .N,
  share_trades = 100 * .N / nrow(m),
  valid_quoted_spreads = sum(is.finite(quoted_spread)),
  valid_effective_spreads = sum(is.finite(effective_spread)),
  min_size = min(SIZE),
  median_size = median(SIZE),
  max_size = max(SIZE),
  mean_quoted_dollar = mean(quoted_spread, na.rm = TRUE),
  mean_effective_dollar = mean(effective_spread, na.rm = TRUE),
  mean_effective_bps = mean(effective_spread_bps, na.rm = TRUE),
  mean_realized_dollar = mean(realized_spread, na.rm = TRUE),
  mean_price_impact = mean(price_impact, na.rm = TRUE)
), by = size_quartile]
setorder(quantile_size_summary, size_quartile)
fwrite(quantile_size_summary, "outputs/tables/trade_size_quartile_sensitivity.csv")
