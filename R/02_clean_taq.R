source("R/00_setup.R")
source("R/helpers.R")

raw <- readRDS("outputs/processed/raw_with_timestamp.rds")
stopifnot("source_seq" %in% names(raw))

trades <- raw[
  Type == "Trade",
  .(
    source_seq,
    EVENT_TS = `Date-Time`,
    DT = timestamp,
    event_time_num,
    EX = `Ex/Cntrb.ID`,
    SYMBOL = `#RIC`,
    PRICE = Price,
    SIZE = Volume,
    bid_snapshot = `Bid Price`,
    ask_snapshot = `Ask Price`,
    bid_size_snapshot = `Bid Size`,
    ask_size_snapshot = `Ask Size`
  )
]

quotes <- raw[
  Type == "Quote",
  .(
    source_seq,
    EVENT_TS = `Date-Time`,
    DT = timestamp,
    event_time_num,
    SYMBOL = `#RIC`,
    BID = `Bid Price`,
    OFR = `Ask Price`,
    BIDSIZ = `Bid Size`,
    OFRSIZ = `Ask Size`,
    BID_ID = `Buyer ID`,
    ASK_ID = `Seller ID`
  )
]
quotes[, MIDQUOTE := (BID + OFR) / 2]

regular_start <- as.POSIXct("2025-10-15 09:30:00", tz = tz_et)
regular_close <- as.POSIXct("2025-10-15 16:00:00", tz = tz_et)

pre_session_trades <- trades[DT < regular_start]
after_session_trades <- trades[DT >= regular_close]
regular_raw_trades <- trades[DT >= regular_start & DT < regular_close]
invalid_price <- is.na(regular_raw_trades$PRICE) |
  !is.finite(regular_raw_trades$PRICE) | regular_raw_trades$PRICE <= 0
invalid_size <- is.na(regular_raw_trades$SIZE) |
  !is.finite(regular_raw_trades$SIZE) | regular_raw_trades$SIZE <= 0
missing_exchange <- is.na(regular_raw_trades$EX) | regular_raw_trades$EX == ""
invalid_required_fields <- invalid_price | invalid_size | missing_exchange
eligible_trades <- regular_raw_trades[
  !invalid_required_fields
]
setorder(eligible_trades, source_seq)

# Keep observed two-sided positive states for event-order matching, including
# crossed and non-finite states, so they cannot be replaced by stale quotes.
complete_quotes <- quotes[
  !is.na(BID) & !is.na(OFR) & BID > 0 & OFR > 0
]
setorder(complete_quotes, source_seq)
valid_future_quotes <- complete_quotes[is_valid_quote(BID, OFR)]
setorder(valid_future_quotes, event_time_num, source_seq)

# Event sequence, not timestamp alone, determines which equal-time quote precedes a trade.
prior_index <- findInterval(eligible_trades$source_seq, complete_quotes$source_seq)
has_prior <- prior_index > 0L
safe_prior <- pmax(1L, prior_index)

matched <- copy(eligible_trades)
matched[, prev_quote_seq := fifelse(has_prior, complete_quotes$source_seq[safe_prior], NA_integer_)]
matched[, prev_quote_time := fifelse(has_prior, complete_quotes$event_time_num[safe_prior], NA_real_)]
matched[, BID := fifelse(has_prior, complete_quotes$BID[safe_prior], NA_real_)]
matched[, OFR := fifelse(has_prior, complete_quotes$OFR[safe_prior], NA_real_)]
matched[, BIDSIZ := fifelse(has_prior, complete_quotes$BIDSIZ[safe_prior], NA_real_)]
matched[, OFRSIZ := fifelse(has_prior, complete_quotes$OFRSIZ[safe_prior], NA_real_)]
matched[, prev_quote_event_ts := fifelse(has_prior, complete_quotes$EVENT_TS[safe_prior], NA_character_)]
matched[, quote_age_seconds := event_time_num - prev_quote_time]

matched[, quote_valid := is_valid_quote(BID, OFR)]
matched[, MIDQUOTE := fifelse(quote_valid, (BID + OFR) / 2, NA_real_)]
matched[, quoted_spread := fifelse(quote_valid, OFR - BID, NA_real_)]
matched[, quoted_spread_bps := quoted_spread / MIDQUOTE * 10000]

matched[, snapshot_midpoint := (bid_snapshot + ask_snapshot) / 2]
matched[, snapshot_valid := is_valid_quote(bid_snapshot, ask_snapshot)]
matched[, snapshot_agrees := quote_valid & snapshot_valid &
          abs(BID - bid_snapshot) < 1e-8 & abs(OFR - ask_snapshot) < 1e-8]
matched[, snapshot_midpoint_difference := snapshot_midpoint - MIDQUOTE]
matched[, same_exact_quote_timestamp := !is.na(prev_quote_event_ts) &
          EVENT_TS == prev_quote_event_ts]

# Quote-midpoint rule with a Lee-Ready-style tick-test fallback. Tick changes
# compare consecutive eligible regular-session trades in source order. A zero
# tick carries forward the last nonzero tick direction.
matched[, tick_change := c(NA_real_, diff(PRICE))]
matched[, tick_direction_raw := sign(tick_change)]
matched[, tick_direction := nafill(
  fifelse(tick_direction_raw == 0, NA_real_, tick_direction_raw),
  type = "locf"
)]
midpoint_tolerance <- 1e-8
matched[, direction := fcase(
  quote_valid & PRICE > MIDQUOTE + midpoint_tolerance, 1,
  quote_valid & PRICE < MIDQUOTE - midpoint_tolerance, -1,
  quote_valid & abs(PRICE - MIDQUOTE) <= midpoint_tolerance, tick_direction,
  default = NA_real_
)]
matched[, classification_method := fcase(
  is.na(prev_quote_seq), "unclassified_no_prior_quote",
  is.finite(BID) & is.finite(OFR) & BID > OFR, "unclassified_crossed_quote",
  !quote_valid, "unclassified_no_valid_quote",
  PRICE > MIDQUOTE + midpoint_tolerance, "quote_midpoint_rule",
  PRICE < MIDQUOTE - midpoint_tolerance, "quote_midpoint_rule",
  !is.na(direction), "midpoint_tick_test",
  default = "unclassified_no_tick_direction"
)]

matched[, effective_spread := 2 * direction * (PRICE - MIDQUOTE)]
matched[, effective_spread_bps := effective_spread / MIDQUOTE * 10000]

future_match <- asof_future_quotes(matched, valid_future_quotes, 300,
                                   regular_close = regular_close)
matched[, `:=`(
  future_quote_seq = future_match$future_quote_seq,
  future_quote_time = future_match$future_quote_time,
  future_quote_event_ts = future_match$future_quote_event_ts,
  future_midpoint = future_match$future_midpoint,
  actual_elapsed_seconds = future_match$actual_elapsed_seconds,
  target_delay_seconds = future_match$target_delay_seconds,
  future_quote_after_close = future_match$future_quote_after_close
)]
matched[, realized_spread := 2 * direction * (PRICE - future_midpoint)]
matched[, realized_spread_bps := realized_spread / MIDQUOTE * 10000]
matched[, price_impact := effective_spread - realized_spread]

quote_comparable <- matched[
  is.finite(bid_snapshot) & is.finite(ask_snapshot) &
    is.finite(BID) & is.finite(OFR)
]
quote_validation <- data.table(
  metric = c(
    "eligible_regular_session_trades",
    "matched_to_prior_complete_quote_event",
    "trade_snapshots_comparable",
    "exact_bid_ask_snapshot_agreement",
    "snapshot_agreement_percent",
    "trade_and_prior_quote_with_identical_raw_timestamp",
    "crossed_prevailing_quotes",
    "locked_prevailing_quotes",
    "complete_quote_events",
    "quote_events_sharing_a_timestamp",
    "one_sided_or_invalid_quote_events",
    "quote_events_with_nonfinite_or_missing_bid_or_ask",
    "matched_trades_with_nonfinite_or_missing_bid_or_ask"
  ),
  value = c(
    nrow(matched),
    sum(matched$prev_quote_seq > 0, na.rm = TRUE),
    nrow(quote_comparable),
    sum(quote_comparable$BID == quote_comparable$bid_snapshot &
          quote_comparable$OFR == quote_comparable$ask_snapshot),
    100 * mean(quote_comparable$BID == quote_comparable$bid_snapshot &
                 quote_comparable$OFR == quote_comparable$ask_snapshot),
    sum(matched$same_exact_quote_timestamp, na.rm = TRUE),
    sum(is.finite(matched$BID) & is.finite(matched$OFR) & matched$BID > matched$OFR),
    sum(is.finite(matched$BID) & is.finite(matched$OFR) & matched$BID == matched$OFR),
    nrow(complete_quotes),
    quotes[, sum(duplicated(EVENT_TS))],
    nrow(quotes) - nrow(complete_quotes),
    sum(!is.finite(quotes$BID) | !is.finite(quotes$OFR)),
    sum(!is.finite(matched$BID) | !is.finite(matched$OFR))
  )
)

quote_age_summary <- data.table(
  n = sum(is.finite(matched$quote_age_seconds)),
  mean_seconds = mean(matched$quote_age_seconds, na.rm = TRUE),
  median_seconds = median(matched$quote_age_seconds, na.rm = TRUE),
  p90_seconds = quantile(matched$quote_age_seconds, .90, na.rm = TRUE),
  p99_seconds = quantile(matched$quote_age_seconds, .99, na.rm = TRUE),
  maximum_seconds = max(matched$quote_age_seconds, na.rm = TRUE)
)

snapshot_disagreements <- quote_comparable[
  BID != bid_snapshot | OFR != ask_snapshot,
  .(source_seq, EVENT_TS, PRICE, BID, OFR, bid_snapshot, ask_snapshot,
    quote_age_seconds, classification_method)
]

exclusions <- rbindlist(list(
  data.table(
    reason = c(
      "pre_regular_session",
      "invalid_required_trade_fields_during_session",
      "eligible_regular_session_trade",
      "after_regular_session_or_at_16_00"
    ),
    count = c(
      nrow(pre_session_trades),
      sum(invalid_required_fields),
      nrow(eligible_trades),
      nrow(after_session_trades)
    ),
    count_scope = "raw_trade_disposition",
    count_type = "mutually_exclusive"
  ),
  data.table(
    reason = c(
      "missing_or_invalid_price_during_session",
      "missing_or_nonpositive_volume_during_session",
      "missing_exchange_during_session"
    ),
    count = c(sum(invalid_price), sum(invalid_size), sum(missing_exchange)),
    count_scope = "regular_session_field_audit",
    count_type = "overlapping_field_diagnostic"
  ),
  data.table(
    reason = c("no_prior_complete_quote", "crossed_prior_quote"),
    count = c(
      sum(is.na(matched$prev_quote_seq)),
      sum(is.finite(matched$BID) & is.finite(matched$OFR) &
            matched$BID > matched$OFR)
    ),
    count_scope = "eligible_trade_quote_state",
    count_type = "quote_diagnostic_not_trade_exclusion"
  )
))
exclusions[, count := as.integer(count)]

fwrite(trades, "outputs/processed/trade_stream.csv")
fwrite(quotes, "outputs/processed/quote_stream.csv")
fwrite(complete_quotes, "outputs/processed/complete_quote_events.csv")
fwrite(valid_future_quotes, "outputs/processed/valid_future_quotes.csv")
fwrite(matched, "outputs/processed/regular_session_matched.csv")
fwrite(exclusions, "outputs/tables/exclusion_log.csv")
fwrite(quote_validation, "outputs/tables/quote_match_validation.csv")
fwrite(quote_age_summary, "outputs/tables/prevailing_quote_age.csv")
fwrite(snapshot_disagreements, "outputs/tables/quote_snapshot_disagreements.csv")

saveRDS(list(
  trades = trades,
  quotes = quotes,
  complete_quotes = complete_quotes,
  valid_future_quotes = valid_future_quotes,
  matched = matched,
  exclusions = exclusions,
  quote_validation = quote_validation,
  quote_age_summary = quote_age_summary
), "outputs/processed/cleaned_taq.rds")
