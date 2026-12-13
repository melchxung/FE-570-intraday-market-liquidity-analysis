source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

m <- m[order(DT)]
mid_prices <- m[, .(mid = mid_snapshot), by = DT]
setorder(mid_prices, DT)
mid_prices[, r := c(NA_real_, diff(log(mid)))]
mid_prices[, interval := cut(DT,
  breaks = seq(as.POSIXct("2025-10-15 09:30:00", tz = tz_et),
               as.POSIXct("2025-10-15 16:00:00", tz = tz_et),
               by = "15 mins"),
  right = FALSE)]

rv <- mid_prices[!is.na(r), .(realized_volatility = sqrt(sum(r^2))), by = interval]

breaks_15 <- seq(as.POSIXct("2025-10-15 09:30:00", tz = tz_et),
                 as.POSIXct("2025-10-15 16:00:00", tz = tz_et),
                 by = "15 mins")
m[, interval := cut(DT, breaks = breaks_15, right = FALSE)]
effective <- m[, .(effective_spread = mean(effective_spread, na.rm = TRUE)), by = interval]

vol_liq <- merge(rv, effective, by = "interval")
fit <- lm(effective_spread ~ realized_volatility, data = vol_liq)
regression <- data.table(
  term = names(coef(fit)),
  estimate = coef(fit),
  std_error = coef(summary(fit))[,"Std. Error"],
  r_squared = summary(fit)$r.squared,
  n = nrow(vol_liq)
)
fwrite(vol_liq, "outputs/tables/volatility_liquidity.csv")
fwrite(regression, "outputs/tables/volatility_regression.csv")
