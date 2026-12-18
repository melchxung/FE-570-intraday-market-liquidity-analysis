source("R/00_setup.R")
source("R/helpers.R")

raw <- readRDS("outputs/processed/raw_with_timestamp.rds")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched
quotes <- clean$valid_future_quotes

checks <- data.table(
  check = character(),
  observed = character(),
  passed = logical()
)
record_check <- function(name, observed, passed) {
  checks <<- rbind(checks, data.table(
    check = name,
    observed = as.character(observed),
    passed = isTRUE(passed)
  ))
}

event_counts <- raw[, .N, by = Type]
record_check(
  "Expected raw event counts",
  paste(event_counts$Type, event_counts$N, collapse = "; "),
  nrow(raw) == 277833L &&
    event_counts[Type == "Trade", N] == 188008L &&
    event_counts[Type == "Quote", N] == 89815L &&
    event_counts[Type == "Mkt. Condition", N] == 7L &&
    event_counts[Type == "Correction", N] == 3L
)
regular_start <- as.POSIXct("2025-10-15 09:30:00", tz = tz_et)
regular_close <- as.POSIXct("2025-10-15 16:00:00", tz = tz_et)
raw_trades <- raw[Type == "Trade"]
regular_raw_trades <- raw_trades[
  timestamp >= regular_start & timestamp < regular_close
]
invalid_price <- is.na(regular_raw_trades$Price) |
  !is.finite(regular_raw_trades$Price) | regular_raw_trades$Price <= 0
invalid_volume <- is.na(regular_raw_trades$Volume) |
  !is.finite(regular_raw_trades$Volume) | regular_raw_trades$Volume <= 0
missing_exchange <- is.na(regular_raw_trades[["Ex/Cntrb.ID"]]) |
  regular_raw_trades[["Ex/Cntrb.ID"]] == ""
invalid_required_fields <- invalid_price | invalid_volume | missing_exchange
exclusion_table <- fread("outputs/tables/exclusion_log.csv")
trade_disposition <- exclusion_table[count_scope == "raw_trade_disposition"]
record_check(
  "Raw trade disposition reconciles without double-counting",
  paste("raw", nrow(raw_trades), "eligible", nrow(m),
        "invalid required-field rows", sum(invalid_required_fields)),
  sum(trade_disposition$count) == nrow(raw_trades) &&
    trade_disposition[reason == "pre_regular_session", count] ==
      sum(raw_trades$timestamp < regular_start) &&
    trade_disposition[
      reason == "after_regular_session_or_at_16_00", count
    ] == sum(raw_trades$timestamp >= regular_close) &&
    trade_disposition[
      reason == "invalid_required_trade_fields_during_session", count
    ] == sum(invalid_required_fields) &&
    trade_disposition[reason == "eligible_regular_session_trade", count] ==
      nrow(m) &&
    sum(invalid_required_fields) == 4L &&
    all(invalid_price == invalid_volume & invalid_volume == missing_exchange)
)
record_check(
  "Field-level invalid counts are marked as overlapping diagnostics",
  "four rows have all three required fields missing",
  all(exclusion_table[
    count_scope == "regular_session_field_audit",
    count_type == "overlapping_field_diagnostic"
  ]) &&
    all(exclusion_table[
      count_scope == "regular_session_field_audit", count
    ] == 4L)
)
record_check("Source event times are nondecreasing",
             sum(diff(raw$event_time_num) < 0),
             all(diff(raw$event_time_num) >= 0))
record_check("Regular-session sample is within [09:30, 16:00)",
             paste(format(min(m$DT)), format(max(m$DT))),
             all(m$DT >= as.POSIXct("2025-10-15 09:30:00", tz = tz_et)) &&
               all(m$DT < as.POSIXct("2025-10-15 16:00:00", tz = tz_et)))
record_check("Every trade has a strictly preceding complete quote event",
             sum(is.na(m$prev_quote_seq) | m$prev_quote_seq >= m$source_seq),
             all(!is.na(m$prev_quote_seq) & m$prev_quote_seq < m$source_seq))
prior_index <- findInterval(m$source_seq, clean$complete_quotes$source_seq)
expected_prior_seq <- clean$complete_quotes$source_seq[prior_index]
record_check("Selected quote is the latest complete prior event",
             sum(m$prev_quote_seq != expected_prior_seq),
             all(m$prev_quote_seq == expected_prior_seq))
record_check("Prior quote fields equal trade snapshots",
             sum(m$BID != m$bid_snapshot | m$OFR != m$ask_snapshot, na.rm = TRUE),
             all(m$BID == m$bid_snapshot & m$OFR == m$ask_snapshot))
record_check(
  "Valid prevailing and future quotes have finite prices and midpoints",
  paste("valid prevailing", sum(m$quote_valid), "future quotes", nrow(quotes)),
  all(is_valid_quote(m$BID[m$quote_valid], m$OFR[m$quote_valid])) &&
    all(is.finite(m$MIDQUOTE[m$quote_valid])) &&
    all(is_valid_quote(quotes$BID, quotes$OFR)) &&
    all(is.finite(quotes$MIDQUOTE))
)
record_check(
  "Quote validity rejects non-finite and crossed prices but permits locks",
  "finite locked quote accepted; NA, NaN, infinity, and crossed quotes rejected",
  identical(
    is_valid_quote(c(10, 10, NA_real_, NaN, Inf, 10, -Inf, 11, 1e308),
                   c(10, 11, 11, 11, 11, Inf, 11, 10, 1e308)),
    c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE)
  )
)
record_check("Crossed quotes are invalidated, not replaced by stale quotes",
             sum(!m$quote_valid),
             sum(!m$quote_valid) == 153L &&
               all(m$quote_valid == (m$BID <= m$OFR)))
record_check(
  "Crossed-quote trades have a distinct unclassified label",
  sum(m$classification_method == "unclassified_crossed_quote"),
  sum(m$classification_method == "unclassified_crossed_quote") == 153L &&
    all(is.na(m$direction[m$classification_method ==
                            "unclassified_crossed_quote"]))
)
record_check("Quoted spread and midpoint identities",
             "OFR-BID; (BID+OFR)/2",
             all(abs(m$quoted_spread[m$quote_valid] -
                       (m$OFR[m$quote_valid] - m$BID[m$quote_valid])) < 1e-10) &&
               all(abs(m$MIDQUOTE[m$quote_valid] -
                         (m$BID[m$quote_valid] + m$OFR[m$quote_valid]) / 2) < 1e-10))
record_check("Effective spread identity",
             "2 * direction * (PRICE - MIDQUOTE)",
             all(abs(m$effective_spread -
                       2 * m$direction * (m$PRICE - m$MIDQUOTE)) < 1e-10,
                 na.rm = TRUE))
record_check("Future 5-minute quote is at or after target",
             paste0("min delay = ", min(m$target_delay_seconds, na.rm = TRUE)),
             all(m$target_delay_seconds >= -1e-6, na.rm = TRUE))
future_index <- findInterval(
  m$event_time_num + 300,
  quotes$event_time_num,
  left.open = TRUE
) + 1L
expected_future_seq <- quotes$source_seq[future_index]
record_check("Selected future quote is the first valid event at/after target",
             sum(m$future_quote_seq != expected_future_seq),
             all(m$future_quote_seq == expected_future_seq))
record_check("Future midpoint and realized-spread identity",
             "first valid quote at/after target; 2*d*(P-future midpoint)",
             all(abs(m$realized_spread -
                       2 * m$direction * (m$PRICE - m$future_midpoint)) < 1e-10,
                 na.rm = TRUE))
record_check("Price impact decomposition",
             "effective spread - realized spread",
             all(abs(m$price_impact -
                       (m$effective_spread - m$realized_spread)) < 1e-10,
                 na.rm = TRUE))
record_check("Size categories cover all eligible trades",
             nrow(fread("outputs/tables/trade_size_liquidity.csv")),
             sum(fread("outputs/tables/trade_size_liquidity.csv")$trade_count) == nrow(m))

horizon_table <- fread("outputs/tables/realized_spread_by_horizon.csv")
primary <- horizon_table[horizon_seconds == 300L]
cutoff <- as.numeric(as.POSIXct("2025-10-15 16:00:00", tz = tz_et)) - 300
primary_trades <- m[event_time_num < cutoff]
primary_future <- asof_future_quotes(primary_trades, quotes, 300)
primary_rs <- 2 * primary_trades$direction *
  (primary_trades$PRICE - primary_future$future_midpoint)
primary_valid <- is.finite(primary_rs) & !primary_future$future_quote_after_close
primary_es <- primary_trades$effective_spread[primary_valid]
primary_pi <- primary_es - primary_rs[primary_valid]
primary_decomposition <- fread("outputs/tables/primary_spread_decomposition.csv")
primary_sample_audit <- fread("outputs/tables/primary_5min_sample_audit.csv")
record_check("Five-minute primary trades are strictly before 15:55",
             primary$n_trade_exec_before_15_55,
             primary$n_trade_exec_before_15_55 == nrow(primary_trades) &&
               primary$n_primary_5min_observations == sum(primary_valid) &&
               all(primary_trades$event_time_num < cutoff) &&
               all(primary_future$future_quote_after_close[primary_valid] == FALSE))
record_check(
  "15:55 cutoff and primary-sample exclusions reconcile",
  paste("exact-boundary trades",
        primary_sample_audit[
          diagnostic == "trades_exactly_at_15_55_cutoff", count
        ],
        "crossed quotes",
        primary_sample_audit[
          diagnostic == "unclassified_crossed_quote", count
        ]),
  primary_sample_audit[
    diagnostic == "trades_exactly_at_15_55_cutoff", count
  ] == sum(m$event_time_num == cutoff) &&
    sum(primary_sample_audit[
      audit_scope == "strict_pre_cutoff_partition", count
    ]) == nrow(primary_trades) &&
    primary_sample_audit[
      diagnostic == "unclassified_crossed_quote", count
    ] == sum(primary_trades$classification_method ==
               "unclassified_crossed_quote") &&
    primary_sample_audit[
      diagnostic == "classified_trade_missing_future_midpoint", count
    ] == sum(is.finite(primary_trades$direction) &
               !is.finite(primary_future$future_midpoint)) &&
    primary_sample_audit[
      diagnostic == "classified_trade_future_quote_at_or_after_16_00", count
    ] == sum(is.finite(primary_trades$direction) &
               is.finite(primary_future$future_midpoint) &
               primary_future$future_quote_after_close)
)
record_check("Five-minute estimates reconcile to their stated samples",
             paste("primary", primary$mean_rs_5min_primary_before_close,
                   "all available", primary$mean_rs_dollar),
             abs(primary$mean_rs_5min_primary_before_close -
                   mean(primary_rs[primary_valid])) < 1e-10 &&
               abs(primary$difference_all_available_minus_primary -
                     (primary$mean_rs_dollar -
                        primary$mean_rs_5min_primary_before_close)) < 1e-10)
record_check(
  "Primary five-minute ES, RS, and PI use the same observations",
  paste("n", sum(primary_valid), "ES", mean(primary_es),
        "RS", mean(primary_rs[primary_valid]), "PI", mean(primary_pi)),
  primary_decomposition$n_same_sample_observations == sum(primary_valid) &&
    primary_decomposition$n_trades_executed_before_15_55 == nrow(primary_trades) &&
    abs(primary_decomposition$mean_effective_spread_dollar -
          mean(primary_es)) < 1e-10 &&
    abs(primary_decomposition$mean_realized_spread_dollar -
          mean(primary_rs[primary_valid])) < 1e-10 &&
    abs(primary_decomposition$mean_price_impact_dollar -
          mean(primary_pi)) < 1e-10 &&
    abs(primary_decomposition$decomposition_residual_dollar) < 1e-10 &&
    abs(mean(primary_es) - mean(primary_rs[primary_valid]) -
          mean(primary_pi)) < 1e-10)

cost_table <- fread("outputs/tables/trade_size_liquidity.csv")
cost_sample <- copy(m)
cost_sample[, size_category := fifelse(
  SIZE >= 1 & SIZE <= 100, "Small (1-100)",
  fifelse(SIZE <= 1000, "Medium (101-1000)",
          fifelse(SIZE <= 10000, "Large (1001-10000)",
                  "Very large (>10000)"))
)]
cost_recalculation <- cost_sample[, .(
  cost_observations = sum(is.finite(effective_spread)),
  recalculated_mean = mean(effective_spread / 2 * SIZE, na.rm = TRUE)
), by = size_category]
cost_comparison <- merge(cost_table, cost_recalculation, by = "size_category")
record_check("Trade-size cost is labeled as a per-trade mean",
             "mean_estimated_cost_per_trade",
             "mean_estimated_cost_per_trade" %in% names(cost_table) &&
               !"estimated_dollar_cost" %in% names(cost_table) &&
               all(cost_comparison$cost_observations.x ==
                     cost_comparison$cost_observations.y) &&
               all(abs(cost_comparison$mean_estimated_cost_per_trade -
                         cost_comparison$recalculated_mean) < 1e-10))
size_valid_counts <- cost_sample[, .(
  quoted_count = sum(is.finite(quoted_spread)),
  effective_count = sum(is.finite(effective_spread))
), by = size_category]
size_valid_comparison <- merge(cost_table, size_valid_counts, by = "size_category")
exchange_valid_counts <- m[, .(
  quoted_count = sum(is.finite(quoted_spread)),
  effective_count = sum(is.finite(effective_spread))
), by = EX]
exchange_valid_comparison <- merge(
  fread("outputs/tables/exchange_liquidity.csv"), exchange_valid_counts, by = "EX"
)
record_check(
  "Trade-size and exchange tables report valid spread denominators",
  "quoted and effective counts independently recomputed",
  nrow(size_valid_comparison) == nrow(size_valid_counts) &&
    all(size_valid_comparison$valid_quoted_spreads == size_valid_comparison$quoted_count) &&
    all(size_valid_comparison$valid_effective_spreads == size_valid_comparison$effective_count) &&
    nrow(exchange_valid_comparison) == nrow(exchange_valid_counts) &&
    all(exchange_valid_comparison$valid_quotes == exchange_valid_comparison$quoted_count) &&
    all(exchange_valid_comparison$valid_effective_spreads ==
          exchange_valid_comparison$effective_count)
)
exchange_table <- fread("outputs/tables/exchange_liquidity.csv")
primary_exchange_expected <- m[
  event_time_num < as.numeric(regular_close) - 300 &
    is.finite(realized_spread) & is.finite(effective_spread) &
    !future_quote_after_close,
  .(n = .N, es = mean(effective_spread), rs = mean(realized_spread),
    pi = mean(price_impact)), by = EX
]
primary_exchange_check <- merge(exchange_table, primary_exchange_expected, by = "EX")
record_check(
  "Exchange primary five-minute spreads reconcile by trade code",
  paste("primary observations", sum(exchange_table$primary_5min_observations)),
  nrow(primary_exchange_check) == nrow(primary_exchange_expected) &&
    sum(exchange_table$primary_5min_observations) == sum(primary_valid) &&
    all(primary_exchange_check$primary_5min_observations == primary_exchange_check$n) &&
    all(abs(primary_exchange_check$primary_5min_effective_dollar - primary_exchange_check$es) < 1e-10) &&
    all(abs(primary_exchange_check$primary_5min_realized_dollar - primary_exchange_check$rs) < 1e-10) &&
    all(abs(primary_exchange_check$primary_5min_price_impact - primary_exchange_check$pi) < 1e-10)
)
size_order <- order(m$SIZE, m$source_seq)
quartile <- integer(nrow(m))
quartile[size_order] <- pmin(4L, ceiling(seq_len(nrow(m)) * 4 / nrow(m)))
quartile_counts <- m[, .(
  valid_quoted_spreads = sum(is.finite(quoted_spread)),
  valid_effective_spreads = sum(is.finite(effective_spread))
), by = .(quartile = quartile)][order(quartile)]
quartile_table <- fread("outputs/tables/trade_size_quartile_sensitivity.csv")
record_check(
  "Trade-size quartile tables report valid spread denominators",
  paste("valid effective spreads", paste(quartile_counts$valid_effective_spreads,
                                          collapse = ", ")),
  all(quartile_table$valid_quoted_spreads == quartile_counts$valid_quoted_spreads) &&
    all(quartile_table$valid_effective_spreads ==
          quartile_counts$valid_effective_spreads)
)

roll_table <- fread("outputs/tables/roll_estimates.csv")
pooled_roll <- roll_table[grouping == "pooled"]
roll_prices <- m[quote_valid == TRUE]
setorder(roll_prices, source_seq)
roll_price_changes <- diff(roll_prices$PRICE)
expected_roll_covariance <- stats::cov(
  roll_price_changes[-1L],
  roll_price_changes[-length(roll_price_changes)]
)
record_check(
  "Pooled Roll uses sample covariance of adjacent eligible price changes",
  paste("reported", pooled_roll$covariance_lag1,
        "recalculated", expected_roll_covariance),
  abs(pooled_roll$covariance_lag1 - expected_roll_covariance) < 1e-12
)
unidentified_exchange_roll <- roll_table[
  grouping == "exchange" & covariance_lag1 >= 0
]
record_check("Roll table reports intraday groups and undefined exchange estimates",
             paste(nrow(roll_table[grouping == "intraday_interval"]),
                   "intraday groups;",
                   nrow(unidentified_exchange_roll), "nonnegative exchange covariances"),
             nrow(roll_table[grouping == "intraday_interval"]) == 7L &&
               sum(roll_table[grouping == "intraday_interval", n_trades]) ==
                 sum(m$quote_valid) &&
               all(grepl("nonnegative covariance",
                         roll_table[grouping == "exchange" &
                                      covariance_lag1 >= 0, status])))

synthetic_trades <- data.table(
  source_seq = 30L,
  DT = as.POSIXct(100, origin = "1970-01-01", tz = tz_et),
  event_time_num = 100
)
synthetic_quotes <- data.table(
  source_seq = c(10L, 20L, 21L),
  DT = as.POSIXct(c(199, 200, 200), origin = "1970-01-01", tz = tz_et),
  event_time_num = c(199, 200, 200),
  EVENT_TS = c("199", "200a", "200b"),
  MIDQUOTE = c(9, 10, 11)
)
synthetic <- asof_future_quotes(synthetic_trades, synthetic_quotes, 100)
record_check("Exact horizon ties select the first same-time quote event",
             paste("selected source sequence", synthetic$future_quote_seq,
                   "from two quote events at the exact target"),
             identical(synthetic$future_quote_seq, 20L))
synthetic_nonfinite <- copy(synthetic_quotes)
synthetic_nonfinite[, `:=`(BID = c(9, Inf, 10), OFR = c(9, Inf, 12))]
synthetic_nonfinite[, MIDQUOTE := (BID + OFR) / 2]
synthetic_future <- asof_future_quotes(
  synthetic_trades,
  synthetic_nonfinite[is_valid_quote(BID, OFR)],
  100
)
record_check(
  "Future matching skips non-finite quote states",
  paste("selected source sequence", synthetic_future$future_quote_seq),
  identical(synthetic_future$future_quote_seq, 21L) &&
    identical(synthetic_future$future_midpoint, 11)
)

fwrite(checks, "outputs/tables/validation_checks.csv")
if (!all(checks$passed)) {
  stop("One or more validation checks failed: ",
       paste(checks[passed == FALSE, check], collapse = ", "))
}
