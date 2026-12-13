source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

horizons <- c(0, 30, 60, 120, 300)
realized <- rbindlist(lapply(horizons, function(seconds) {
  if (seconds == 0) {
    mid_future <- m$mid_snapshot
  } else {
    qtimes <- sort(unique(clean$quotes$DT))
    qmids <- clean$quotes[match(qtimes, DT), MIDQUOTE]
    targets <- m$DT + seconds
    idx <- findInterval(targets, qtimes) + 1L
    idx[idx > length(qtimes)] <- NA_integer_
    mid_future <- qmids[idx]
  }
  rs <- 2 * m$direction * (m$PRICE - mid_future)
  rs_bps <- rs / m$mid_snapshot * 10000
  data.table(
    horizon_seconds = seconds,
    n = sum(is.finite(rs)),
    mean_rs_dollar = mean(rs, na.rm = TRUE),
    median_rs_dollar = median(rs, na.rm = TRUE),
    mean_rs_bps = mean(rs_bps, na.rm = TRUE)
  )
}))
fwrite(realized, "outputs/tables/realized_spread_by_horizon.csv")

lags <- c(1, 5, 10, 30, 60)
subsampled <- rbindlist(lapply(lags, function(lag) {
  x <- m[seq(1, .N, by = lag)]
  data.table(
    sampling_lag_trades = lag,
    n = nrow(x),
    mean_quoted = mean(x$quoted_spread, na.rm = TRUE),
    mean_effective = mean(x$effective_spread, na.rm = TRUE)
  )
}))
subsampled_full <- data.table(
  sampling_lag_trades = 0,
  n = nrow(m),
  mean_quoted = mean(m$quoted_spread, na.rm = TRUE),
  mean_effective = mean(m$effective_spread, na.rm = TRUE)
)
subsampled <- rbind(subsampled_full, subsampled)
fwrite(subsampled, "outputs/tables/subsampled_spreads.csv")
