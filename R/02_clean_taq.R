source("R/00_setup.R")
raw <- readRDS("outputs/processed/raw_with_timestamp.rds")
if (!exists("raw")) stop("Run R/01_inspect_data.R first")

trades <- raw[
  Type == "Trade",
  .(
    DT = timestamp,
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
    DT = timestamp,
    SYMBOL = `#RIC`,
    BID = `Bid Price`,
    OFR = `Ask Price`,
    BIDSIZ = `Bid Size`,
    OFRSIZ = `Ask Size`,
    EX = fifelse(is.na(`Seller ID`), `Buyer ID`, `Seller ID`)
  )
]
quotes[, MIDQUOTE := (BID + OFR) / 2]

regular_start <- as.POSIXct("2025-10-15 09:30:00", tz = tz_et)
regular_end <- as.POSIXct("2025-10-15 16:00:00", tz = tz_et)

regular_trades <- trades[
  DT >= regular_start & DT < regular_end &
  !is.na(PRICE) & !is.na(SIZE) & SIZE > 0 &
  !is.na(EX) & EX != ""
]

valid_quotes <- quotes[
  !is.na(BID) & !is.na(OFR) & BID > 0 & OFR > 0 &
  BID <= OFR
]

setkey(regular_trades, SYMBOL, DT)
setkey(valid_quotes, SYMBOL, DT)

# Embedded snapshots are used consistently for the primary as-of analysis.
# They are trade-attached and therefore avoid combining a different quote update source
# with the trade timing. The separate quote stream is retained for comparison and diagnostics.
matched <- copy(regular_trades)
matched[
  is.na(bid_snapshot) | is.na(ask_snapshot) |
  bid_snapshot <= 0 | ask_snapshot <= 0 | bid_snapshot > ask_snapshot,
  c("bid_snapshot", "ask_snapshot", "bid_size_snapshot", "ask_size_snapshot") := NA_real_
]

matched[, mid_snapshot := (bid_snapshot + ask_snapshot) / 2]
matched[, quoted_spread := ask_snapshot - bid_snapshot]
matched[, quoted_spread_bps := quoted_spread / mid_snapshot * 10000]

# Lee-Ready midpoint classification; midpoint trades remain unclassified.
matched[, direction := fifelse(
  quoted_spread > 0 & !is.na(PRICE) & !is.na(mid_snapshot),
  fifelse(PRICE > mid_snapshot, 1,
    fifelse(PRICE < mid_snapshot, -1, NA_real_)),
  NA_real_
)]

matched[, effective_spread := 2 * direction * (PRICE - mid_snapshot)]
matched[, effective_spread_bps := effective_spread / mid_snapshot * 10000]

# Future midpoint at or after the trade + 300 seconds.
future_quote_times <- sort(unique(valid_quotes$DT))
future_quote_mids <- valid_quotes[match(future_quote_times, DT), MIDQUOTE]
target_times <- matched$DT + 300
future_index <- findInterval(target_times, future_quote_times) + 1L
future_index[future_index > length(future_quote_times)] <- NA_integer_
matched[, future_midpoint := future_quote_mids[future_index]]

matched[, realized_spread := 2 * direction * (PRICE - future_midpoint)]
matched[, realized_spread_bps := realized_spread / mid_snapshot * 10000]
matched[, price_impact := effective_spread - realized_spread]

exclusions <- rbindlist(list(
  data.table(reason = "pre_regular_session", count = sum(trades$DT < regular_start)),
  data.table(reason = "after_regular_session", count = sum(trades$DT >= regular_end)),
  data.table(reason = "missing_price", count = sum(trades$DT >= regular_start & trades$DT < regular_end & is.na(trades$PRICE))),
  data.table(reason = "missing_or_zero_volume", count = sum(trades$DT >= regular_start & trades$DT < regular_end & (is.na(trades$SIZE) | trades$SIZE <= 0))),
  data.table(reason = "missing_exchange", count = sum(trades$DT >= regular_start & trades$DT < regular_end & (is.na(trades$EX) | trades$EX == ""))),
  data.table(reason = "invalid_embedded_quote", count = sum(trades$DT >= regular_start & trades$DT < regular_end & is.na(trades$PRICE) == FALSE & (
    is.na(trades$bid_snapshot) | is.na(trades$ask_snapshot) | trades$bid_snapshot <= 0 | trades$ask_snapshot <= 0 | trades$bid_snapshot > trades$ask_snapshot
  )))
), use.names = TRUE)
exclusions[, count := as.integer(count)]

fwrite(trades, "outputs/processed/trade_stream.csv")
fwrite(valid_quotes, "outputs/processed/quote_stream.csv")
fwrite(matched, "outputs/processed/regular_session_matched.csv")
fwrite(exclusions, "outputs/tables/exclusion_log.csv")

saveRDS(list(trades = trades, quotes = valid_quotes, matched = matched, exclusions = exclusions),
        "outputs/processed/cleaned_taq.rds")
