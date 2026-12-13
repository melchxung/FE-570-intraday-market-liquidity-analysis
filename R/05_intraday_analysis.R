source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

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

intraday <- m[, .(
  trade_count = .N,
  valid_quoted_spread_count = sum(is.finite(quoted_spread)),
  valid_effective_spread_count = sum(is.finite(effective_spread)),
  valid_realized_spread_count = sum(is.finite(realized_spread)),
  mean_quoted_dollar = mean(quoted_spread, na.rm = TRUE),
  mean_quoted_bps = mean(quoted_spread_bps, na.rm = TRUE),
  mean_effective_dollar = mean(effective_spread, na.rm = TRUE),
  mean_effective_bps = mean(effective_spread_bps, na.rm = TRUE),
  mean_realized_dollar = mean(realized_spread, na.rm = TRUE),
  mean_trade_size = mean(SIZE, na.rm = TRUE),
  mean_midpoint = mean(MIDQUOTE, na.rm = TRUE)
), by = interval][order(interval)]
fwrite(intraday, "outputs/tables/intraday_liquidity.csv")
