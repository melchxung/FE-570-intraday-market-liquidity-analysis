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
  estimated_dollar_cost = mean(effective_spread / 2 * SIZE, na.rm = TRUE)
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
