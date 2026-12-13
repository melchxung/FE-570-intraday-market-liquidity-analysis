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
classification_counts <- m[, .N, by = classification_method][order(-N)]
classification_counts[, fraction := N / sum(N)]
fwrite(direction_counts, "outputs/tables/trade_direction_counts.csv")
fwrite(classification_counts, "outputs/tables/trade_classification_counts.csv")

es <- m$effective_spread[is.finite(m$effective_spread)]
es_bps <- m$effective_spread_bps[is.finite(m$effective_spread_bps)]
es_limits <- quantile(es, c(.005, .99, .999, .995), names = FALSE)
bps_limits <- quantile(es_bps, c(.005, .99, .999, .995), names = FALSE)
spread_robustness <- data.table(
  measure = c("effective_spread_dollars", "effective_spread_bps"),
  n = c(length(es), length(es_bps)),
  mean = c(mean(es), mean(es_bps)),
  median = c(median(es), median(es_bps)),
  p99 = c(es_limits[2], bps_limits[2]),
  p99_9 = c(es_limits[3], bps_limits[3]),
  maximum = c(max(es), max(es_bps)),
  count_above_p99_9 = c(sum(es > es_limits[3]), sum(es_bps > bps_limits[3])),
  winsorized_mean_0_5pct = c(
    mean(pmin(pmax(es, es_limits[1]), es_limits[4])),
    mean(pmin(pmax(es_bps, bps_limits[1]), bps_limits[4]))
  )
)
fwrite(spread_robustness, "outputs/tables/spread_outlier_robustness.csv")

quote_state_comparison <- m[quote_valid == TRUE, .(
  trades = .N,
  locked_quote_count = sum(BID == OFR),
  mean_quoted_dollar = mean(quoted_spread),
  mean_effective_dollar = mean(effective_spread, na.rm = TRUE),
  mean_effective_bps = mean(effective_spread_bps, na.rm = TRUE),
  median_effective_dollar = median(effective_spread, na.rm = TRUE)
), by = .(quote_state = fifelse(BID == OFR, "locked", "positive_spread"))]
fwrite(quote_state_comparison, "outputs/tables/locked_quote_robustness.csv")

outlier_cutoff <- quantile(es, .999, names = FALSE)
outlier_rows <- m[
  is.finite(effective_spread) & effective_spread > outlier_cutoff,
  .(source_seq, EVENT_TS, EX, PRICE, SIZE, BID, OFR, MIDQUOTE,
    direction, effective_spread, effective_spread_bps,
    realized_spread, future_quote_event_ts, actual_elapsed_seconds)
][order(-effective_spread)]
fwrite(outlier_rows, "outputs/tables/effective_spread_upper_outliers.csv")

saveRDS(overall, "outputs/processed/overall_liquidity.rds")
