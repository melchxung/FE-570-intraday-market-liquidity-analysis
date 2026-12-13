# Intraday Market Liquidity Analysis: JPM

This project reproduces intraday liquidity analysis for JPMorgan Chase & Co. (JPM) on October 15, 2025 using the supplied raw event export.

## Raw input

- `data/raw/JPM-15Oct25.csv`
- The raw file is never modified.

## Run

From the repository root in R:

```r
source("R/run_all.R")
rmarkdown::render("report/liquidity_analysis_report.Rmd")
```

## Output

- `outputs/tables/` contains the CSV results behind the report and figures.
- `outputs/figures/` contains PNG charts.
- `outputs/processed/` contains the raw timestamped stream and cleaned regular-session matched data.
- `report/liquidity_analysis_report.Rmd` contains the written report.

## Method

The primary sample contains regular-session trades from 09:30:00 inclusive to 16:00:00 exclusive. Trade-attached bid/ask snapshots are used consistently for effective-spread midpoint matching; the separate quote stream is retained for data comparison and future-midpoint matching. Effective and realized spreads use the full-spread convention, `2*d*(price-midpoint)`. Trade direction uses a midpoint Lee-Ready rule: trades above the midpoint are buyer-initiated, trades below are seller-initiated, and midpoint trades remain unclassified.

## Requirements

R 4.x with `highfrequency`, `data.table`, `dplyr`, `ggplot2`, `lubridate`, `xts`, `readr`, `rmarkdown`, and `knitr`.
