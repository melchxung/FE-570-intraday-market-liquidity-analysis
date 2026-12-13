source("R/00_setup.R")
clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched

roll_for_group <- function(dt) {
  setorder(dt, DT)
  dp <- diff(dt$PRICE)
  lag_dp <- dp[-length(dp)]
  cov_dp <- cov(dp[-1], lag_dp, use = "complete.obs")
  roll_dollar <- if (is.finite(cov_dp) && cov_dp < 0) 2 * sqrt(-cov_dp) else NA_real_
  data.table(cov_price_changes = cov_dp, roll_dollar = roll_dollar)
}

pooled_roll <- roll_for_group(copy(m))
pooled_roll[, scope := "pooled"]

exchange_roll <- m[, roll_for_group(.SD), by = EX][order(EX)]
exchange_roll[, scope := EX]

fwrite(rbind(pooled_roll, exchange_roll, fill = TRUE),
       "outputs/tables/roll_estimates.csv")
