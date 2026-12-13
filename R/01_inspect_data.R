source("R/00_setup.R")

raw_path <- "data/raw/JPM-15Oct25.csv"
raw <- fread(raw_path, na.strings = c("", "NA"),
             colClasses = list(character = c("Date-Time")))
raw[, source_seq := .I]

timestamp_text <- gsub("T", " ", raw$`Date-Time`, fixed = TRUE)
timestamp_text <- substr(timestamp_text, 1, nchar(timestamp_text) - 3)
raw[, timestamp := as.POSIXct(timestamp_text,
                              format = "%Y-%m-%d %H:%M:%OS",
                              tz = tz_et)]
timestamp_whole <- sub("\\.[0-9]+$", "", timestamp_text)
timestamp_fraction <- sub("^.*\\.", "", timestamp_text)
timestamp_fraction[!grepl("\\.", timestamp_text)] <- "0"
raw[, event_time_num := as.numeric(as.POSIXct(
  timestamp_whole, format = "%Y-%m-%d %H:%M:%S", tz = tz_et
)) + as.numeric(paste0("0.", timestamp_fraction))]

if (any(is.na(raw$timestamp))) {
  stop("One or more timestamps failed to parse")
}
if (any(diff(raw$event_time_num) < 0)) {
  stop("Source rows are not timestamp ordered; event sequence cannot safely break timestamp ties")
}
if (any(!grepl("-04$", raw$`Date-Time`))) {
  stop("Expected explicit -04 offsets throughout the supplied October 15, 2025 file")
}

event_counts <- raw[, .N, by = Type][order(-N)]
ric_counts <- raw[, .N, by = `#RIC`][order(-N)]
missingness <- raw[, lapply(.SD, function(x) sum(is.na(x))), .SDcols = setdiff(names(raw), c("timestamp"))]

trades_raw <- raw[Type == "Trade"]
quotes_raw <- raw[Type == "Quote"]
conditions_raw <- raw[Type == "Mkt. Condition"]
corrections_raw <- raw[Type == "Correction"]

trade_audit <- trades_raw[, .(
  n = .N,
  missing_price = sum(is.na(Price)),
  missing_volume = sum(is.na(Volume)),
  missing_exchange = sum(is.na(`Ex/Cntrb.ID`) | `Ex/Cntrb.ID` == ""),
  zero_volume = sum(Volume == 0, na.rm = TRUE),
  min_price = min(Price, na.rm = TRUE),
  max_price = max(Price, na.rm = TRUE),
  median_volume = median(Volume, na.rm = TRUE),
  p75_volume = quantile(Volume, .75, na.rm = TRUE),
  p90_volume = quantile(Volume, .90, na.rm = TRUE),
  p95_volume = quantile(Volume, .95, na.rm = TRUE),
  p99_volume = quantile(Volume, .99, na.rm = TRUE),
  max_volume = max(Volume, na.rm = TRUE)
)]

quote_audit <- quotes_raw[, .(
  n = .N,
  missing_bid = sum(is.na(`Bid Price`)),
  missing_ask = sum(is.na(`Ask Price`)),
  missing_bid_size = sum(is.na(`Bid Size`)),
  missing_ask_size = sum(is.na(`Ask Size`)),
  crossed = sum(`Bid Price` > `Ask Price`, na.rm = TRUE),
  locked = sum(`Bid Price` == `Ask Price`, na.rm = TRUE)
)]

embedded_audit <- trades_raw[
  !is.na(`Bid Price`) & !is.na(`Ask Price`),
  .(
    n = .N,
    crossed = sum(`Bid Price` > `Ask Price`),
    locked = sum(`Bid Price` == `Ask Price`)
  )
]

timestamp_summary <- raw[, .(
  first = format(min(timestamp), "%Y-%m-%d %H:%M:%OS9 %z", tz = tz_et),
  last = format(max(timestamp), "%Y-%m-%d %H:%M:%OS9 %z", tz = tz_et)
)]

fwrite(event_counts, "outputs/tables/event_type_counts.csv")
fwrite(ric_counts, "outputs/tables/ric_counts.csv")
fwrite(as.data.table(t(missingness), keep.rownames = "column"), "outputs/tables/missingness_by_type.csv")
fwrite(trade_audit, "outputs/tables/trade_audit.csv")
fwrite(quote_audit, "outputs/tables/quote_audit.csv")
fwrite(embedded_audit, "outputs/tables/embedded_quote_audit.csv")
fwrite(timestamp_summary, "outputs/tables/timestamp_summary.csv")
saveRDS(raw, "outputs/processed/raw_with_timestamp.rds")

cat("Rows:", nrow(raw), " Columns:", ncol(raw), "\n")
print(event_counts)
print(ric_counts)
print(timestamp_summary)
print(trade_audit)
print(quote_audit)
print(embedded_audit)
