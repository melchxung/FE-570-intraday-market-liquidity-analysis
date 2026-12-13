source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched[quote_valid == TRUE]
setorder(m, source_seq)

roll_for_group <- function(dt, group, level) {
  setorder(dt, source_seq)
  dp <- diff(dt$PRICE)
  # Align adjacent price changes; cov() returns their sample covariance.
  covariance <- if (length(dp) >= 3L) {
    stats::cov(dp[-1L], dp[-length(dp)])
  } else {
    NA_real_
  }
  status <- if (!is.finite(covariance)) {
    "insufficient price changes"
  } else if (covariance >= 0) {
    "nonnegative covariance; classic Roll estimate undefined"
  } else {
    "negative covariance; estimate defined"
  }
  roll_dollar <- if (is.finite(covariance) && covariance < 0) {
    2 * sqrt(-covariance)
  } else {
    NA_real_
  }
  data.table(
    grouping = level,
    group = group,
    n_trades = nrow(dt),
    covariance_lag1 = covariance,
    roll_dollar = roll_dollar,
    mean_quoted_dollar = mean(dt$quoted_spread, na.rm = TRUE),
    mean_effective_dollar = mean(dt$effective_spread, na.rm = TRUE),
    status = status
  )
}

pooled_roll <- roll_for_group(copy(m), "Pooled", "pooled")
exchange_roll <- rbindlist(lapply(sort(unique(m$EX)), function(exchange) {
  roll_for_group(m[EX == exchange], exchange, "exchange")
}))

breaks <- as.POSIXct(c(
  "2025-10-15 09:30:00", "2025-10-15 10:30:00",
  "2025-10-15 11:30:00", "2025-10-15 12:30:00",
  "2025-10-15 13:30:00", "2025-10-15 14:30:00",
  "2025-10-15 15:30:00", "2025-10-15 16:00:00"
), tz = tz_et)
m[, interval := cut(DT, breaks = breaks, right = FALSE,
                    labels = c("09:30-10:30","10:30-11:30","11:30-12:30",
                               "12:30-13:30","13:30-14:30","14:30-15:30",
                               "15:30-16:00"))]
intraday_roll <- rbindlist(lapply(levels(m$interval), function(interval_label) {
  interval_rows <- m[as.character(m$interval) == interval_label]
  roll_for_group(interval_rows, interval_label, "intraday_interval")
}))

fwrite(rbindlist(list(pooled_roll, exchange_roll, intraday_roll), fill = TRUE),
       "outputs/tables/roll_estimates.csv")
