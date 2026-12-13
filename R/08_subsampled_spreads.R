source("R/00_setup.R")
source("R/helpers.R")

clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- copy(clean$matched)
quotes <- clean$valid_future_quotes

summarize_sample <- function(x, method, frequency) {
  data.table(
    sampling_method = method,
    frequency = frequency,
    sampled_trades = nrow(x),
    valid_quoted_spreads = sum(is.finite(x$quoted_spread)),
    valid_effective_spreads = sum(is.finite(x$effective_spread)),
    mean_quoted_dollar = mean(x$quoted_spread, na.rm = TRUE),
    mean_effective_dollar = mean(x$effective_spread, na.rm = TRUE)
  )
}

# Trade-index subsampling: take every kth eligible trade, anchored at row one.
trade_index_lags <- c(1L, 5L, 10L, 30L, 60L)
index_samples <- rbindlist(lapply(trade_index_lags, function(k) {
  summarize_sample(m[seq.int(1L, .N, by = k)], "trade_index",
                   paste0("every_", k, "_trades"))
}))

# Time-based sampling: anchor fixed-width bins at 09:30 ET and take the
# first eligible trade in each nonempty bin.
session_open_num <- as.numeric(as.POSIXct("2025-10-15 09:30:00", tz = tz_et))
time_bin_widths <- c(60L, 300L, 900L)
time_samples <- rbindlist(lapply(time_bin_widths, function(width) {
  m[, time_bin := floor((event_time_num - session_open_num) / width)]
  sample <- m[order(source_seq), .SD[1], by = time_bin]
  summarize_sample(sample, "time_bin_first_trade",
                   paste0(width, "_seconds"))
}))

full_sample <- summarize_sample(m, "full_frequency", "all_eligible_trades")
subsampled <- rbind(full_sample, index_samples, time_samples, fill = TRUE)
fwrite(subsampled, "outputs/tables/subsampled_spreads.csv")

horizons <- c(0, 30, 60, 120, 300)
regular_close_num <- as.numeric(as.POSIXct("2025-10-15 16:00:00", tz = tz_et))
five_minute_trade_cutoff <- regular_close_num - 300
primary_decomposition <- NULL
primary_sample_audit <- NULL
realized <- rbindlist(lapply(horizons, function(seconds) {
  if (seconds == 0L) {
    future_mid <- m$MIDQUOTE
    elapsed <- rep(0, nrow(m))
    after_close <- rep(FALSE, nrow(m))
    delay <- rep(0, nrow(m))
  } else {
    future <- asof_future_quotes(m, quotes, seconds)
    future_mid <- future$future_midpoint
    elapsed <- future$actual_elapsed_seconds
    after_close <- future$future_quote_after_close
    delay <- future$target_delay_seconds
  }
  rs <- 2 * m$direction * (m$PRICE - future_mid)
  rs_bps <- rs / m$MIDQUOTE * 10000
  valid_rs <- is.finite(rs)
  regular_session_rs <- valid_rs & !after_close
  if (seconds == 300L) {
    restricted <- m[event_time_num < five_minute_trade_cutoff]
    restricted_future <- asof_future_quotes(restricted, quotes, seconds)
    restricted_rs <- 2 * restricted$direction *
      (restricted$PRICE - restricted_future$future_midpoint)
    primary_rs <- is.finite(restricted_rs) &
      !restricted_future$future_quote_after_close
    n_primary_trades <- nrow(restricted)
    n_primary_rs <- sum(primary_rs)
    mean_primary_rs <- if (any(primary_rs)) mean(restricted_rs[primary_rs]) else NA_real_
    primary_es <- restricted$effective_spread[primary_rs]
    primary_pi <- primary_es - restricted_rs[primary_rs]
    unclassified_methods <- c(
      "unclassified_no_prior_quote",
      "unclassified_crossed_quote",
      "unclassified_no_valid_quote",
      "unclassified_no_tick_direction"
    )
    primary_sample_audit <<- data.table(
      diagnostic = c(
        "trades_strictly_before_15_55",
        "trades_exactly_at_15_55_cutoff",
        unclassified_methods,
        "classified_trade_missing_future_midpoint",
        "classified_trade_future_quote_at_or_after_16_00",
        "primary_included_observation"
      ),
      count = c(
        nrow(restricted),
        sum(m$event_time_num == five_minute_trade_cutoff),
        vapply(unclassified_methods, function(method) {
          sum(restricted$classification_method == method)
        }, integer(1)),
        sum(is.finite(restricted$direction) &
              !is.finite(restricted_future$future_midpoint)),
        sum(is.finite(restricted$direction) &
              is.finite(restricted_future$future_midpoint) &
              restricted_future$future_quote_after_close),
        n_primary_rs
      ),
      audit_scope = c(
        "denominator",
        "cutoff_boundary_excluded",
        rep("strict_pre_cutoff_partition", length(unclassified_methods) + 3L)
      )
    )
    primary_decomposition <<- data.table(
      sample = "Trades strictly before 15:55 ET; first valid future quote before 16:00 ET",
      n_trades_executed_before_15_55 = n_primary_trades,
      n_same_sample_observations = n_primary_rs,
      mean_effective_spread_dollar = mean(primary_es),
      mean_realized_spread_dollar = mean(restricted_rs[primary_rs]),
      mean_price_impact_dollar = mean(primary_pi),
      decomposition_residual_dollar =
        mean(primary_es) - mean(restricted_rs[primary_rs]) - mean(primary_pi)
    )
    primary_difference <- mean(rs[valid_rs]) - mean_primary_rs
  } else {
    n_primary_trades <- NA_integer_
    n_primary_rs <- NA_integer_
    mean_primary_rs <- NA_real_
    primary_difference <- NA_real_
  }
  data.table(
    horizon_seconds = seconds,
    n_direction_classified = sum(is.finite(m$direction)),
    n_valid_future_midpoint = sum(!is.na(future_mid)),
    n_valid_realized_spread = sum(valid_rs),
    n_future_quotes_after_close = sum(after_close, na.rm = TRUE),
    n_future_quotes_before_close = sum(!after_close & !is.na(future_mid)),
    mean_actual_elapsed_seconds = mean(elapsed[!is.na(elapsed)]),
    median_actual_elapsed_seconds = median(elapsed[!is.na(elapsed)]),
    p99_actual_elapsed_seconds = quantile(elapsed[!is.na(elapsed)], .99),
    maximum_actual_elapsed_seconds = max(elapsed, na.rm = TRUE),
    median_delay_past_target_seconds = median(delay, na.rm = TRUE),
    p99_delay_past_target_seconds = quantile(delay, .99, na.rm = TRUE),
    mean_rs_dollar = mean(rs[valid_rs]),
    median_rs_dollar = median(rs[valid_rs]),
    mean_rs_bps = mean(rs_bps[valid_rs]),
    n_realized_spread_before_close = sum(regular_session_rs),
    mean_rs_dollar_before_close = if (any(regular_session_rs)) {
      mean(rs[regular_session_rs])
    } else {
      NA_real_
    },
    n_trade_exec_before_15_55 = n_primary_trades,
    n_primary_5min_observations = n_primary_rs,
    mean_rs_5min_primary_before_close = mean_primary_rs,
    difference_all_available_minus_primary = primary_difference
  )
}))
fwrite(realized, "outputs/tables/realized_spread_by_horizon.csv")
fwrite(primary_decomposition, "outputs/tables/primary_spread_decomposition.csv")
fwrite(primary_sample_audit, "outputs/tables/primary_5min_sample_audit.csv")
