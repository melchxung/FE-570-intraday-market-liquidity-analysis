source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

exchange_counts <- m[, .N, by = EX][order(-N)]
exchange_counts[, percentage := 100 * N / sum(N)]
fwrite(exchange_counts, "outputs/tables/exchange_counts.csv")

exchange_liq <- m[, .(
  trades = .N,
  valid_quotes = sum(is.finite(quoted_spread)),
  valid_effective_spreads = sum(is.finite(effective_spread)),
  mean_quoted_dollar = mean(quoted_spread, na.rm = TRUE),
  median_quoted_dollar = median(quoted_spread, na.rm = TRUE),
  sd_quoted_dollar = sd(quoted_spread, na.rm = TRUE),
  mean_quoted_bps = mean(quoted_spread_bps, na.rm = TRUE),
  mean_effective_dollar = mean(effective_spread, na.rm = TRUE),
  median_effective_dollar = median(effective_spread, na.rm = TRUE),
  sd_effective_dollar = sd(effective_spread, na.rm = TRUE),
  mean_effective_bps = mean(effective_spread_bps, na.rm = TRUE),
  mean_realized_dollar = mean(realized_spread, na.rm = TRUE),
  mean_realized_bps = mean(realized_spread_bps, na.rm = TRUE),
  mean_price_impact = mean(price_impact, na.rm = TRUE)
), by = EX][order(-trades)]
fwrite(exchange_liq, "outputs/tables/exchange_liquidity.csv")
