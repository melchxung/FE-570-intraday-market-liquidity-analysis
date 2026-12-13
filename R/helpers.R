is_valid_quote <- function(bid, ask) {
  is.finite(bid) & is.finite(ask) & bid > 0 & ask > 0 & bid <= ask &
    is.finite((bid + ask) / 2)
}

asof_future_quotes <- function(trades, quotes, horizon_seconds,
                               regular_close = as.POSIXct("2025-10-15 16:00:00",
                                                         tz = "America/New_York")) {
  if (nrow(quotes) == 0L) {
    return(data.table(
      future_quote_seq = rep(NA_integer_, nrow(trades)),
      future_quote_time = as.POSIXct(rep(NA_real_, nrow(trades)),
                                     origin = "1970-01-01",
                                     tz = "America/New_York"),
      future_midpoint = rep(NA_real_, nrow(trades)),
      actual_elapsed_seconds = rep(NA_real_, nrow(trades)),
      target_delay_seconds = rep(NA_real_, nrow(trades)),
      future_quote_after_close = rep(NA, nrow(trades))
    ))
  }

  quote_times <- quotes$event_time_num
  target_times <- trades$event_time_num + horizon_seconds
  # left.open selects the first event at an exactly matching timestamp,
  # including the first of several quote events sharing that timestamp.
  index <- findInterval(target_times, quote_times, left.open = TRUE) + 1L
  available <- index <= nrow(quotes)
  safe_index <- pmax(1L, pmin(index, nrow(quotes)))
  quote_time_num <- quote_times[safe_index]
  quote_time_num[!available] <- NA_real_
  midpoint <- quotes$MIDQUOTE[safe_index]
  midpoint[!available] <- NA_real_
  quote_seq <- quotes$source_seq[safe_index]
  quote_seq[!available] <- NA_integer_
  actual_elapsed <- quote_time_num - trades$event_time_num

  data.table(
    future_quote_seq = quote_seq,
    future_quote_time = as.POSIXct(quote_time_num, origin = "1970-01-01",
                                   tz = "America/New_York"),
    future_midpoint = midpoint,
    actual_elapsed_seconds = actual_elapsed,
    target_delay_seconds = actual_elapsed - horizon_seconds,
    future_quote_event_ts = replace(quotes$EVENT_TS[safe_index],
                                    !available, NA_character_),
    future_quote_after_close = !is.na(quote_time_num) &
      quote_time_num >= as.numeric(regular_close)
  )
}
