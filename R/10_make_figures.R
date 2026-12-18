source("R/00_setup.R")
library(scales)

clean <- readRDS("outputs/processed/cleaned_taq.rds")
m <- clean$matched
exchange_liq <- fread("outputs/tables/exchange_liquidity.csv")
intraday <- fread("outputs/tables/intraday_liquidity.csv")
size <- fread("outputs/tables/trade_size_liquidity.csv")
horizon <- fread("outputs/tables/realized_spread_by_horizon.csv")
subsampled <- fread("outputs/tables/subsampled_spreads.csv")

theme_set(theme_minimal(base_size = 11))

price_by_minute <- m[, .SD[.N], by = .(minute = floor_date(DT, "minute"))]
p_price <- ggplot(price_by_minute, aes(x = minute, y = PRICE)) +
  geom_line(color = "#1f4e79", linewidth = 0.6) +
  scale_x_datetime(date_breaks = "1 hour", date_labels = "%H:%M",
                   timezone = tz_et) +
  labs(title = "JPM intraday transaction price", x = "Time (ET)",
       y = "Last eligible trade price in minute (USD)",
       caption = "Regular session; last trade in each nonempty minute")
ggsave("outputs/figures/intraday_price.png", p_price, width = 10, height = 6, dpi = 200)

p1 <- ggplot(exchange_liq, aes(x = reorder(EX, -trades), y = trades)) +
  geom_col(fill = "#1f4e79") +
  labs(title = "JPM trade count by exchange", x = "Exchange code", y = "Trade count",
       caption = "Regular-session trades, 9:30-16:00 ET")
ggsave("outputs/figures/exchange_trade_counts.png", p1, width = 10, height = 6, dpi = 200)

p2 <- ggplot(exchange_liq, aes(x = reorder(EX, mean_effective_bps), y = mean_effective_bps)) +
  geom_col(fill = "#7aa6c2") +
  labs(title = "Mean effective spread by trade exchange", x = "Trade exchange code",
       y = "Effective spread (basis points)",
       caption = "Grouped by trade code; feed quote may not be venue-specific")
ggsave("outputs/figures/exchange_effective_spread.png", p2, width = 10, height = 6, dpi = 200)

p3 <- ggplot(intraday, aes(x = interval, y = mean_effective_dollar, group = 1)) +
  geom_line(color = "#1f4e79", linewidth = 1) + geom_point(size = 2) +
  labs(title = "Intraday mean effective spread", x = "Interval (ET)",
       y = "Effective spread (dollars)",
       caption = "All exchanges; 30-minute final interval")
ggsave("outputs/figures/intraday_effective_spread.png", p3, width = 10, height = 6, dpi = 200)

p4 <- ggplot(size, aes(x = size_category, y = mean_effective_bps)) +
  geom_col(fill = "#4c78a8") +
  labs(title = "Effective spread by trade-size category", x = "Trade size",
       y = "Effective spread (basis points)",
       caption = "Dollar-cost convention: ES/2 times shares")
ggsave("outputs/figures/trade_size_effective_spread.png", p4, width = 10, height = 6, dpi = 200)

p5 <- ggplot(horizon, aes(x = horizon_seconds, y = mean_rs_dollar)) +
  geom_line(color = "#b55a30", linewidth = 1) + geom_point(size = 2) +
  geom_hline(yintercept = mean(m$effective_spread, na.rm = TRUE),
             linetype = "dashed", color = "gray40") +
  labs(title = "Realized spread versus post-trade horizon",
       x = "Post-trade horizon (seconds)", y = "Realized spread (dollars)",
       caption = "Dashed line: overall mean effective spread")
ggsave("outputs/figures/realized_spread_by_horizon.png", p5, width = 10, height = 6, dpi = 200)

p6_data <- subsampled[sampling_method == "time_bin_first_trade"]
p6_data[, frequency := factor(frequency,
  levels = c("60_seconds", "300_seconds", "900_seconds"),
  labels = c("1 minute", "5 minutes", "15 minutes"))]
p6 <- ggplot(p6_data, aes(x = frequency, y = mean_quoted_dollar, group = 1)) +
  geom_line(color = "#1f4e79", linewidth = 1) +
  geom_point(size = 2) +
  labs(title = "Time-based subsampled mean quoted spread", x = "Sampling interval",
       y = "Quoted spread (dollars)",
       caption = "First eligible trade per fixed interval, anchored at 09:30 ET")
ggsave("outputs/figures/subsampled_quoted_spread.png", p6, width = 10, height = 6, dpi = 200)
