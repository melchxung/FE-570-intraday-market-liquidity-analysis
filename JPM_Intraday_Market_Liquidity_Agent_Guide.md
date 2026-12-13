# Agent Execution Guide: Intraday Market Liquidity & Transaction Cost Analysis

> **Corrected data source:** Use `JPM-15Oct25.csv` (JPM, October 15, 2025). Do not use the previously referenced KO RData file; that was an earlier, incorrect file reference. The supplied CSV is a raw event export with separate Trade and Quote rows, not a prebuilt RData/xts TAQ object.

> **Preliminary file inspection:** 277,833 rows; 188,008 Trade events; 89,815 Quote events; 7 Mkt. Condition events; 3 Correction events. These are initial file-level counts and must be reproduced by the agent. The raw timestamps span extended hours as well as the regular session and carry a `-04` offset.


## 1. Mission and deliverable

Complete an empirical market-microstructure project using the supplied event-level CSV dataset:

- **Dataset:** `JPM-15Oct25.csv`
- **Security:** JPMorgan Chase & Co. (JPM), confirmed by the CSV `#RIC` field
- **Trading date:** October 15, 2025, confirmed by the `Date-Time` field
- **Primary language:** R
- **Primary package:** `highfrequency`
- **Reference report:** `LiquidityMeasuresJPM.pdf` (FE-570, April 26, 2022)

The objective is to reproduce the analytical structure and core methods of the reference report using the supplied JPM data, while extending the analysis to compare liquidity across exchanges and trade-size categories.

Do not copy the reference report's JPM results, exchange rankings, numerical values, or conclusions. Those results belong to January 13, 2021, whereas this dataset is JPM on October 15, 2025. Recalculate every statistic from the supplied CSV.

### Required outputs

1. Reproducible R scripts that run from a clean R session.
2. A cleaned and validated TAQ dataset (or a documented transformation of the supplied TAQ object, depending on the data audit).
3. CSV files containing the numerical results behind every table and chart.
4. Publication-quality figures.
5. A written report that mirrors the reference report's structure and level of technical detail, adapted to JPM.
6. A concise README explaining how to run the project and where outputs are stored.

The report must distinguish facts observed in the supplied data from methodological assumptions and interpretation.

---

## 2. Source hierarchy and methodological fidelity

Use the reference PDF as the template for the analysis. Its main structure is:

1. The microstructure dataset
2. Liquidity analysis
3. Quoted spread and effective spread
4. Realized spread
5. Sub-sampled spreads
6. Intraday liquidity
7. Conclusions and discussion
8. Appendix with R code

The reference report's appendix loads a file named `JPM-15Oct25.csv` in a commented example, but its displayed analysis subsequently loads a JPM file and uses a JPM market-hours object. The supplied JPM file is therefore the actual project input; do not mistake the JPM output values for JPM results.

### Important distinction: supplied data versus raw RFQ records

The project brief describes a raw-data workflow in which separate trade and quote tables are constructed and matched. However, the supplied `.csv` file may already contain a merged or preprocessed TAQ object. The reference appendix uses a preprocessed xts object with fields such as `PRICE`, `EX`, `BID`, `OFR`, `BIDSIZ`, and `OFRSIZ`. Your CSV instead has the raw-export fields documented below, so the agent must construct the separate trade and quote inputs and then match them.

**First inspect the CSV schema and event types. The file contains separate trade and quote records. Build the two streams and match them using the course workflow; do not treat the raw CSV as a pre-matched TAQ object. The trade records also contain bid/ask snapshot fields, so compare those fields with the separate quote stream and determine which quote source is appropriate for matching. Document this decision rather than silently choosing one.

The raw-data workflow in the course brief is:

1. Separate trades and quotes into the formats expected by `highfrequency`.
2. Clean and validate each stream.
3. Match trades to prevailing quotes using `matchTradesQuotes()`.
4. Retain regular-session trades from 9:30 a.m. to 4:00 p.m. Eastern Time.

Only execute the steps that are actually necessary for the supplied file. Record which steps were already completed upstream and which were performed in this project.

---

## 3. Initial data audit — mandatory before analysis

Create `R/01_inspect_data.R`. The actual supplied input is **`JPM-15Oct25.csv`**, a CSV export with 277,833 rows and 12 columns. The preliminary inspection found these event counts:

| `Type` | Rows |
|---|---:|
| Trade | 188,008 |
| Quote | 89,815 |
| Mkt. Condition | 7 |
| Correction | 3 |
| **Total** | **277,833** |

All rows have `#RIC = JPM`. The raw `Date-Time` strings include an explicit `-04` UTC offset and span approximately 01:02:28 to 19:59:19 on October 15, 2025. This includes activity outside regular U.S. equity-market hours. The agent must independently reproduce these counts and ranges from the file before relying on them.

### Actual CSV schema

| CSV column | Meaning / intended use |
|---|---|
| `#RIC` | Reuters Instrument Code / security identifier; observed value is JPM |
| `Date-Time` | Event timestamp with fractional seconds and `-04` offset |
| `Type` | Event type: `Trade`, `Quote`, `Mkt. Condition`, or `Correction` |
| `Ex/Cntrb.ID` | Trade execution / contributor identifier on Trade rows; observed exchange codes include ADF, NYS, THM, PSE, BAT, DEX, IEX and others |
| `Price` | Trade price on Trade rows |
| `Volume` | Trade size on Trade rows |
| `Buyer ID` | Bid-side contributor identifier on Quote rows |
| `Bid Price` | Bid price on Quote rows; also populated on most Trade rows as a quote snapshot |
| `Bid Size` | Bid size on Quote rows; also populated on most Trade rows |
| `Seller ID` | Ask-side contributor identifier on Quote rows |
| `Ask Price` | Ask price on Quote rows; also populated on most Trade rows as a quote snapshot |
| `Ask Size` | Ask size on Quote rows; also populated on most Trade rows |

The file has no `SIZE`, `EX`, `BID`, `OFR`, `BIDSIZ`, or `OFRSIZ` columns under those exact names. Map the CSV columns explicitly to the `highfrequency` schema after inspecting the package documentation.

### Preliminary quality observations that must be rechecked

- There are 188,008 rows labeled `Trade`; 188,003 have both `Price` and `Volume` populated in the preliminary pandas inspection. Investigate and account for the remaining records.
- 128 Trade rows have a missing `Ex/Cntrb.ID`.
- Trade rows generally contain bid/ask and size snapshots, but 153 rows with both bid and ask populated have `Bid Price > Ask Price`; 122 are locked (`Bid Price == Ask Price`). Recalculate after applying the relevant session and validity filters.
- Quote rows have `Buyer ID`, `Bid Price`, `Bid Size`, `Seller ID`, `Ask Price`, and `Ask Size` populated for nearly all records; inspect the few missing values.
- Trade `Volume` has a highly right-skewed distribution. Preliminary quantiles are median 15 shares, 75th percentile 59, 90th percentile 100, 95th percentile 104, 99th percentile 388, and maximum 1,213,181. Confirm units and investigate extreme values before choosing size buckets.
- Seven `Mkt. Condition` and three `Correction` records have no populated price/size fields in the preliminary inspection. Determine whether their event meaning affects the validity of trades; do not automatically interpret them as ordinary trades or quotes.

### Required audit work

1. Read the CSV without changing the raw file.
2. Preserve `Date-Time` as high-precision timestamps. Parse the explicit offset correctly; do not discard the fractional seconds.
3. Confirm all `#RIC` values and all `Type` values.
4. Produce separate counts and missingness summaries by `Type`.
5. Inspect examples of each event type.
6. For Trade rows, inspect price, volume, `Ex/Cntrb.ID`, and the embedded bid/ask snapshot fields.
7. For Quote rows, inspect both sides, contributor IDs, prices, and sizes.
8. Check timestamp ordering, duplicates, invalid prices/sizes, crossed/locked quotes, and unusual trade sizes.
9. Determine whether the separate Quote rows are quote updates suitable for prevailing-quote matching, and whether trade-row bid/ask fields represent a valid prevailing quote snapshot. Compare both sources on a sample of timestamps.
10. Save the audit summary and exclusion log to `outputs/tables/`.

Do not automatically delete unusual observations. Record the count, reason, and impact of each exclusion. Preserve raw input and a separate cleaned dataset.

## 4. Project structure

Use a clear, reproducible repository structure:

```text
intraday-market-liquidity-analysis/
├── README.md
├── data/
│   ├── raw/
│   │   └── JPM-15Oct25.csv
│   └── processed/
├── R/
│   ├── 00_setup.R
│   ├── 01_inspect_data.R
│   ├── 02_clean_taq.R
│   ├── 03_liquidity_measures.R
│   ├── 04_exchange_analysis.R
│   ├── 05_intraday_analysis.R
│   ├── 06_trade_size_analysis.R
│   ├── 07_roll_model.R
│   ├── 08_subsampled_spreads.R
│   ├── 09_volatility_analysis.R
│   └── 10_make_figures.R
├── outputs/
│   ├── figures/
│   ├── tables/
│   └── processed/
└── report/
    └── liquidity_analysis_report.Rmd
```

Adapt this structure if the repository already has an established convention. Never overwrite the raw input file.

### Reproducibility requirements

- Use relative paths, preferably through `here::here()`.
- Set and document the timezone before parsing or filtering timestamps.
- Set a consistent numeric display precision.
- Record package versions with `sessionInfo()` or `renv`.
- Avoid hard-coded row numbers or assumptions about the number of exchanges.
- Make scripts safe to rerun.
- Save intermediate outputs only when they are useful and clearly named.
- Keep all calculations in scripts; do not manually type computed results into the report.

---

## 5. Timestamp handling and regular trading hours

The CSV timestamps carry an explicit `-04` UTC offset. On October 15, 2025, this corresponds to Eastern Daylight Time. Parse the offset-aware timestamps correctly and convert/display them in `America/New_York`. Do not parse the strings as UTC and then relabel them, and do not truncate nanosecond/fractional-second precision unnecessarily.

The raw file spans pre-market, regular-session, and after-hours observations. The required primary analysis uses trades executed during regular U.S. equity-market hours:

- Start: 09:30:00 ET, inclusive
- End: 16:00:00 ET; document treatment of an event exactly at 16:00:00

Filter trades for the primary sample. Keep enough quote history before 09:30 to identify the prevailing quote at the first eligible trade, if that is consistent with the matching method. For realized spreads, retain quote history after trades as needed to identify the future midpoint at the chosen horizon. Do not discard pre-open or post-close quote records before calculating these matches.

Save both the full event stream and the regular-session trade sample. Report the number of trades excluded as pre-market, after-hours, invalid, or otherwise ineligible.

---

## 6. Construct trade and quote streams and match them

The CSV is an event-level file with distinct `Trade` and `Quote` records. It is not already in the `highfrequency` sampleTData/sampleQData format.

### 6.1 Construct the trade table

Filter `Type == "Trade"` and map:

- `Date-Time` → trade timestamp
- `Price` → trade price
- `Volume` → trade size / volume
- `Ex/Cntrb.ID` → execution venue / exchange code
- `#RIC` → symbol, if required

Do not use `Buyer ID` or `Seller ID` as trade direction. These columns are generally missing on Trade rows and identify quote-side contributors on Quote rows.

Investigate Trade rows with missing price, missing/zero volume, or missing exchange code. Confirm whether zero-volume records are valid or should be excluded. Document all exclusions.

### 6.2 Construct the quote table

Filter `Type == "Quote"` and map:

- `Date-Time` → quote timestamp
- `Bid Price` → bid
- `Ask Price` → ask
- `Bid Size` → bid size
- `Ask Size` → ask size
- `Buyer ID` → bid-side contributor
- `Seller ID` → ask-side contributor
- `#RIC` → symbol, if required

The quote stream appears to represent bid and ask sides with contributor IDs. Verify whether each Quote row is a complete two-sided quote update or whether the feed can contain one-sided updates / partial states. The sample contains repeated timestamps and changing contributor combinations; do not deduplicate by timestamp alone. Retain distinct quote events unless a documented feed rule says otherwise.

### 6.3 Embedded trade-row quote snapshots

Trade rows also contain `Bid Price`, `Bid Size`, `Ask Price`, and `Ask Size` for most observations. These may be quote snapshots attached to trades, but their exact timing and construction are not established by column names alone.

Compare the embedded trade-row bid/ask values with the latest valid separate Quote event at or before each trade. Quantify agreement, differences, missingness, crossed/locked cases, and timestamp gaps. Use the separate Quote stream for `matchTradesQuotes()` if it is the intended quote feed and the matching is valid. If the embedded snapshot is the authoritative prevailing quote, justify that choice and use it consistently. Do not combine quote sources opportunistically.

### 6.4 Cleaning and matching

Use the installed `highfrequency` package's documented input conventions and cleaning functions. Check `?matchTradesQuotes`, relevant package vignettes, and examples for the installed version. Build the sampleTData/sampleQData equivalents with the exact required column names and classes.

Use `matchTradesQuotes()` as required by the course workflow if the quote stream is suitable. Verify that:

- A trade is matched to the latest valid quote at or before execution.
- No future quote is used for the pre-trade midpoint.
- Quote matching is scoped correctly to JPM and the appropriate venue / consolidated quote definition.
- Repeated quote timestamps are handled according to event ordering, not arbitrarily removed.
- Unmatched trades are counted.
- The resulting TAQ object contains valid trade price, volume, exchange, bid, ask, bid size, and ask size fields.
- Any package-required quote or trade cleaning is applied transparently.

If the package's matching function requires a consolidated quote format that cannot be built reliably from this feed, document the limitation and implement a transparent as-of matching procedure consistent with the course methodology. Do not pretend matching succeeded if it did not.

### 6.5 Event ordering

For events with identical timestamps, inspect the source ordering and feed semantics. Timestamp equality alone does not establish whether a quote update occurred before or after a trade. Use the documented source sequence if available. If no sequence field exists, disclose the ambiguity and conduct a sensitivity check where possible.

## 7. Core liquidity measures

Use the reference report's definitions and the `highfrequency` implementation as the primary benchmark. Verify the exact output conventions in the installed package version before comparing results.

Let:

- \(p_i\): trade execution price
- \(a_i\): prevailing ask immediately before trade \(i\)
- \(b_i\): prevailing bid immediately before trade \(i\)
- \(m_i=(a_i+b_i)/2\): prevailing midpoint
- \(d_i\): trade direction, +1 for buyer-initiated and -1 for seller-initiated

### 7.1 Quoted spread

\[
QS_i=a_i-b_i
\]

Average quoted spread:

\[
\overline{QS}=\frac{1}{N}\sum_{i=1}^{N}(a_i-b_i)
\]

Quoted spread in basis points:

\[
QS_i^{bps}=\frac{a_i-b_i}{m_i}\times 10,000
\]

### 7.2 Effective spread

The reference report's direct calculation uses:

\[
ES_i=2d_i(p_i-m_i)
\]

Average effective spread:

\[
\overline{ES}=\frac{1}{N}\sum_{i=1}^{N}2d_i(p_i-m_i)
\]

Effective spread in basis points:

\[
ES_i^{bps}=\frac{2d_i(p_i-m_i)}{m_i}\times 10,000
\]

**Factor-of-two convention:** The PDF's prose equation (1) omits the factor of two, while equation (3) and its R code use `2 * tradeSigns * (p - mids)`. The reference implementation therefore uses the full-spread convention. Use the factor of two consistently for the main reported effective and realized spread results, and explicitly state this convention. If a package output differs, diagnose whether it reports a half-spread or full spread before comparing.

### 7.3 Trade direction

The sign \(d_i\) is essential. Do not infer direction from price minus midpoint without a documented method.

- Prefer a trade-direction field already present in the data if its definition is verified.
- Otherwise use the trade-classification method supported by the course/package workflow, such as a quote rule or Lee–Ready-style classification, after checking timestamp alignment.
- Report the method, the fraction of trades classified as buyer-initiated / seller-initiated, and the number of unclassified trades.
- Do not silently assign an arbitrary sign to zero-tick or midpoint trades.

### 7.4 Realized spread

The reference report defines realized spread at a future horizon \(\Delta\):

\[
RS_i(\Delta)=2d_i(p_i-m_{i+\Delta})
\]

The report's `getLiquidityMeasures()` implementation uses a five-minute horizon (300 seconds) for realized spread.

Use five minutes as the primary horizon to mirror the report. Also calculate alternative horizons only as a clearly labeled extension, if the data supports them.

Realized spread in basis points:

\[
RS_i^{bps}(\Delta)=\frac{2d_i(p_i-m_{i+\Delta})}{m_i}\times 10,000
\]

Use a consistent midpoint definition and explain the method used to find the future midpoint. Do not use the next trade price as a substitute for the future quote midpoint unless that is explicitly the chosen and justified methodology.

Trades without a valid future midpoint at the selected horizon should be excluded from that horizon's realized-spread calculation and counted. Do not treat missing future quotes as zero.

### 7.5 Price impact

Following the report's decomposition:

\[
PriceImpact_i(\Delta)=ES_i-RS_i(\Delta)
\]

Calculate the aggregate decomposition using the same sample and conventions for effective and realized spread. Explain that this is a measure of subsequent price impact under the chosen horizon and sign convention.

### 7.6 Package calculation

The reference report calls:

```r
liq.m <- highfrequency::getLiquidityMeasures(tqdata)
```

and summarizes the returned `quotedSpread`, `effectiveSpread`, and `realizedSpread` fields. Inspect `?getLiquidityMeasures` and the installed package version. Confirm defaults, required input columns, sign convention, and realized-spread lag. Do not assume defaults are identical across package versions.

For each measure, save:

- Observation count
- Mean
- Median
- Standard deviation
- 25th and 75th percentiles
- Minimum and maximum
- Dollar spread
- Basis-point spread, where applicable

If a package function does not directly return a desired statistic, calculate it transparently from the documented definitions.

---

## 8. Dataset overview and exchange distribution

Mirror Section 1 of the reference report.

Report:

- Security and date confirmed by the data
- Total number of trades
- Number of usable matched trade/quote observations
- Number of unique exchanges
- Trade counts by exchange
- Percentage of total trades by exchange

Produce a descending exchange-count table and a bar chart of trade counts by exchange.

Do not assume the top five exchanges from the JPM report will be the top five for JPM. Determine JPM's exchange distribution from the supplied data.

For exchange-level liquidity comparisons, include the largest exchanges by trade count, but also disclose the selection rule. If a venue has too few valid observations, either omit it from the comparison with an explicit minimum-observation rule or show it with a warning. Do not silently discard it.

---

## 9. Exchange-level spread analysis

Mirror the reference report's comparison of quoted and effective spreads by exchange.

For each exchange, calculate:

- Number of trades
- Number of valid quote matches
- Mean quoted spread (dollars and bps)
- Mean effective spread (dollars and bps)
- Mean realized spread (dollars and bps), where available
- Mean price impact
- Median and standard deviation for key measures

The reference report compares quoted and effective spreads for selected exchanges. Extend this to realized spread and price impact where the data and package support it.

Use a table and at least one chart. Make sure exchange codes are mapped to names only when a reliable mapping is available. Otherwise preserve the codes and state that their descriptions were not available.

Interpret differences cautiously. Exchange-level differences in this dataset are descriptive and may reflect order flow, trade mix, quote source, venue characteristics, or sample composition. They do not establish causal exchange quality.

---

## 10. Intraday liquidity analysis

Mirror Section 6 of the reference report.

The PDF divides 9:30 a.m.–4:00 p.m. into seven intervals:

1. 09:30–10:30
2. 10:30–11:30
3. 11:30–12:30
4. 12:30–13:30
5. 13:30–14:30
6. 14:30–15:30
7. 15:30–16:00

The first six intervals are one hour and the last is 30 minutes. Use these exact bins for the primary report replication.

For each interval, calculate:

- Trade count
- Average quoted spread
- Average effective spread
- Average realized spread, if the future horizon is valid
- Average trade size
- Average midpoint / price, optionally

Produce:
- A line chart of average effective spread by interval.
- A line chart of average quoted spread by interval.
- Optionally, one combined chart with clear units and a legend.

**Important:** The final 30-minute interval has half the duration of the others. Compare average spreads, not total spread sums. Always display the observation count per interval so that readers can assess differences in sample size.

The reference report's Figure 4 reports hourly average effective spread for ADF trades only and describes a decline in spreads through the day. Do not assume JPM will show the same pattern. Analyze all exchanges for the main JPM result, and optionally provide a selected-exchange comparison that mirrors the reference figure. State the scope in each chart title/caption.

### Finer intraday extension

The original project proposal suggests aggregating into smaller time intervals. If sufficient observations exist, also compute 5-minute or 15-minute averages. Treat the seven reference intervals as the report-replication result and the finer intervals as an extension.

---

## 11. Trade-size analysis — required project extension

The original project focus explicitly asks whether transaction costs vary by trade size. This is not a central section in the supplied reference report, so add a dedicated section.

First inspect the distribution of `SIZE`. Report its minimum, median, mean, 75th/90th/95th/99th percentiles, and maximum. Determine whether sizes are measured in shares, round lots, or another unit.

Use transparent categories. A possible initial grouping is:

- Small: 1–100 shares
- Medium: 101–1,000 shares
- Large: 1,001–10,000 shares
- Very large: greater than 10,000 shares

However, do not force these cutoffs if they create nearly empty groups or are inconsistent with the actual size distribution. If necessary, use quantile-based categories and clearly label them as sample-relative.

For each category calculate:

- Trade count and share of trades
- Mean and median quoted spread
- Mean and median effective spread
- Mean and median realized spread
- Mean price impact
- Average trade size
- Estimated transaction cost in dollars, where defensible

A simple dollar-cost approximation for an individual trade is:

\[
Cost_i = \frac{ES_i}{2}\times SIZE_i
\]

This uses the effective half-spread per share multiplied by shares traded. State the convention and units. If the full effective spread is used instead, do not multiply by the full spread without explaining the resulting interpretation.

Produce charts of effective spread (bps) and realized spread (bps) by trade-size category. Consider a scatter plot or binned plot of trade size against effective spread, preferably with a log scale for size if the distribution is highly skewed.

Interpret carefully: large trades may differ systematically in timing, venue, or trade type. Descriptive differences are not proof that size itself caused the spread difference.

---

## 12. Roll model — reproduce the reference report

The reference report calibrates the Roll model using trade prices only and compares its implied spread with other spread measures.

For transaction price changes \(\Delta p_t=p_t-p_{t-1}\), the classic Roll estimator is based on negative first-order serial covariance:

\[
\widehat{S}_{Roll}=2\sqrt{-\widehat{Cov}(\Delta p_t,\Delta p_{t-1})}
\]

This estimate is defined only when the estimated covariance is negative. If it is zero or positive, report that the classic estimator is not real-valued / not identified under this formula; do not force a value.

Implementation requirements:

1. Use a clearly defined trade-price sequence, sorted by timestamp.
2. State whether the analysis is pooled across venues or conducted separately by exchange.
3. Calculate price changes and lag-one covariance using a documented missing-value policy.
4. Estimate the Roll spread only where the covariance is negative.
5. Compare the Roll estimate with mean quoted and effective spreads on a comparable dollar basis.
6. Explain the model's assumptions and limitations, including its simplifying assumptions about trade signs and the source of bid-ask bounce.

Do not claim the Roll estimate is a direct observed spread. It is a model-based estimate.

---

## 13. Realized spread versus lag

The reference report plots realized spread against lag and notes that lag zero corresponds to effective spread. It describes a decreasing curve because effective spread exceeds realized spread by price impact.

Replicate this analysis if the timestamps and quotes support it.

Calculate realized spread at multiple post-trade horizons, including zero and five minutes. A practical set could include 0, 30, 60, 120, 300 seconds, subject to the quote frequency and sample coverage.

For each horizon:

- Use the midpoint observed at the specified horizon after the trade.
- Use the same eligible trade sample where feasible, or report changing sample counts by horizon.
- Calculate mean realized spread in dollars and basis points.
- Plot the result against the horizon.
- Include a horizontal or reference value for effective spread at zero lag.

Do not assume the curve must be monotonically decreasing. Report the observed pattern, sample size, and limitations. If the quote data cannot support exact horizon matching, explain the alternative matching rule and its implications.

---

## 14. Sub-sampled spreads

The reference report calculates daily average quoted and effective spreads sampled at different lags and plots the estimates against sampling lag. It uses only ADF trades for its illustrated plot.

Replicate the concept if the dataset supports it:

1. Define the sampling frequency / lag clearly.
2. Sample the relevant trade/quote observations consistently.
3. Recalculate the daily average quoted and effective spread for each sampling interval.
4. Plot each estimate against the sampling lag.
5. Include the full-frequency estimate as a benchmark.

Do not conflate subsampling with aggregating into hourly intervals. Explain the sampling rule, units, and observation counts. If the package's sampling function is used, verify its behavior in the installed version.

---

## 15. Quote size and order-book imbalance diagnostics

The reference report's appendix plots the best ask and bid sizes and calculates an imbalance series:

```r
ask.SIZE <- as.numeric(tqdata$OFRSIZ)
bid.SIZE <- -1 * as.numeric(tqdata$BIDSIZ)
LOB.imbalance <- ask.SIZE + bid.SIZE
```

This is equivalent to ask size minus bid size under the report's sign convention.

Reproduce the quote-size plots if `OFRSIZ` and `BIDSIZ` exist and their units are understood. Also consider the normalized imbalance:

\[
Imbalance_i=\frac{BIDSIZ_i-OFRSIZ_i}{BIDSIZ_i+OFRSIZ_i}
\]

Only calculate the normalized measure when the denominator is positive and both sizes are valid.

Be precise about interpretation: best-quote sizes are not necessarily the full depth of the order book. Do not call this full order-book depth or full-book imbalance unless the data actually contains multiple price levels.

---

## 16. Optional volatility and liquidity relationship

This is an extension, not a substitute for the core analyses.

If time and data quality permit:

1. Construct intraday midpoint returns or another clearly defined price series.
2. Aggregate returns into fixed intervals (preferably the same 5- or 15-minute intervals used for liquidity).
3. Calculate realized variance within interval \(t\):

\[
RV_t=\sum_{j=1}^{n_t}r_{j,t}^{2}
\]

4. Consider realized volatility as \(\sqrt{RV_t}\), and state which measure is used.
5. Regress interval-level effective spread on interval-level realized volatility:

\[
ES_t=\alpha+\beta RV_t+\epsilon_t
\]

6. Report coefficient estimates, standard errors, sample size, and \(R^2\).
7. Plot volatility and effective spread over time, and provide a scatter plot with fitted line.

With only one trading day, the number of independent time intervals is small. Treat the regression as exploratory and do not make strong statistical or causal claims. Avoid overstating inference from a single-day sample.

---

## 17. Statistical reporting and visual standards

Every table and figure must be generated from saved analysis outputs. Every chart must have:

- Descriptive title
- Clearly labeled axes
- Units (dollars, basis points, shares, seconds, or time ET)
- Legible time labels
- Legend where needed
- Sample size or an accompanying count table
- Caption explaining which observations are included

Recommended figures:

1. Trade price and prevailing midpoint over trade sequence (reference Figure 1).
2. Best bid and ask quote sizes (reference Figure 1).
3. Realized spread versus post-trade lag (reference Figure 2).
4. Quoted and effective spread under different subsampling lags (reference Figure 3).
5. Intraday effective spread by the seven reference intervals (reference Figure 4).
6. Exchange-level spread comparison.
7. Trade-size category spread comparison.
8. Optional volatility versus effective spread.

Recommended tables:

1. Dataset and data-quality summary.
2. Trade count by exchange.
3. Overall liquidity statistics.
4. Liquidity statistics by exchange.
5. Intraday liquidity statistics by interval.
6. Liquidity statistics by trade-size category.
7. Roll estimate compared with other spread measures.
8. Realized spread by horizon.
9. Optional volatility regression.

Use consistent units across tables. Do not compare dollar spreads and basis-point spreads in the same column without labeling them.

---

## 18. Written report: required outline

Mirror the supplied report while incorporating the project extensions.

### Title
**Intraday Liquidity Measures from Market Microstructure Data: JPM, October 15, 2025**

### 1. The microstructure dataset
- Identify the security and date.
- Describe the supplied data object and its structure.
- Explain whether the file was raw or already matched TAQ.
- Describe the trade and quote fields.
- Report the number of trades and exchange distribution.
- Explain cleaning and regular-session filtering.

### 2. Liquidity analysis
List the studies performed:
1. Compute quoted, effective, and realized spreads.
2. Estimate the Roll model and compare spread estimates.
3. Study intraday liquidity.
4. Compare liquidity across exchanges.
5. Compare liquidity across trade-size groups.
6. Include optional volatility analysis if completed.

### 3. Quoted spread and effective spread
- Define both measures.
- Explain trade direction.
- Show direct calculations and package results.
- Report overall and exchange-level results.
- Include trade-price/midpoint diagnostic figure.

### 4. Realized spread
- Define the future midpoint and lag.
- Use five minutes as the primary horizon to match the reference report.
- Explain the effective-spread / realized-spread / price-impact decomposition.
- Include realized spread versus lag.

### 5. Sub-sampled spreads
- Explain the sampling procedure.
- Plot quoted and effective spread estimates across sampling lags.
- Compare against the full-frequency benchmark.

### 6. Intraday liquidity
- Use the seven intervals in the reference report.
- Report hourly/interval averages and trade counts.
- Interpret the observed intraday pattern without assuming a U-shape or a decline in advance.

### 7. Exchange and trade-size comparisons
- Compare the spread measures across venues.
- Compare spreads and dollar costs across trade-size groups.
- Discuss sample composition and limitations.

### 8. Optional volatility analysis
- Define the volatility measure.
- Present the regression or descriptive relationship.
- Emphasize the single-day limitation.

### 9. Conclusions and discussion
- Summarize the actual findings.
- Compare quoted, effective, realized, and Roll spread estimates.
- Identify the intraday pattern observed.
- Summarize exchange and size differences.
- Discuss limitations and possible extensions.

### Appendix: R code
Include reproducible code or reference the scripts in the repository. The report should not rely on code fragments that cannot be run.

---

## 19. Interpretation rules and limitations

The agent must not:

- Copy JPM January 13, 2021 numerical values or conclusions into the JPM report.
- Invent exchange names or descriptions.
- Assume all quote records are consolidated national best bid/offer quotes.
- Treat RFQ quotes as exchange order-book quotes without evidence.
- Use future quotes to compute the pre-trade midpoint for effective spread.
- Use the pre-trade midpoint instead of the future midpoint for realized spread.
- Ignore the factor-of-two convention.
- Mix half-spread and full-spread definitions.
- Claim the Roll estimate is an observed spread.
- Claim causality from descriptive exchange or size comparisons.
- Claim broad market-wide results from a single stock on a single day.
- Describe best-quote size as full order-book depth.
- Remove observations without recording the reason and count.
- Fabricate results to match the reference report's charts or conclusions.

Discuss at least these limitations:

- One security and one trading day.
- Intraday event dependence and non-independent observations.
- Trade classification error.
- Quote/trade timestamp alignment and quote matching.
- Venue and order-flow composition.
- Potentially incomplete venue coverage or quote depth.
- Five-minute realized-spread horizon choice.
- Small sample size for interval-level volatility regression.

---

## 20. Validation and quality assurance

Before finalizing, run the project from a fresh R session and verify:

### Data validation
- The expected input file loads successfully.
- The object and field mapping are documented.
- Timestamps are ordered and timezone-correct.
- The symbol and date match the dataset.
- The regular-session filter is correct.
- All excluded observations are counted and explained.
- Trade and quote matching is valid, if required.

### Measure validation
- Midpoint equals `(BID + OFR) / 2`.
- Quoted spread equals `OFR - BID`.
- Effective spread uses the documented trade sign and factor-of-two convention.
- Realized spread uses a future midpoint at the specified horizon.
- Price impact is calculated on the same sample as ES and RS.
- Missing observations are not silently converted to zero.
- Package results are checked against direct calculations on a small sample.

### Analysis validation
- Exchange totals reconcile to the number of eligible trades.
- Trade-size groups are mutually exclusive and collectively exhaustive for eligible trades.
- Intraday intervals cover the full regular session without overlap or gaps.
- Every average is accompanied by an observation count.
- Roll model failures are reported rather than hidden.
- All chart values reconcile to their source tables.

### Report validation
- All numerical statements are generated from analysis outputs.
- Every chart and table is labeled and referenced in the text.
- All units and definitions are consistent.
- Findings describe JPM on October 15, 2025, not JPM on January 13, 2021.
- Conclusions are supported by the reported results.
- `sessionInfo()` or equivalent package/version information is included.

---

## 21. Suggested R setup and starter CSV inspection script

The agent should begin with an inspection script similar to the following, adapting it to the actual R environment and package versions.

```r
# R/00_setup.R
options(stringsAsFactors = FALSE)
options(digits.secs = 9)

Sys.setenv(TZ = "America/New_York")

required_packages <- c(
  "highfrequency", "data.table", "dplyr", "ggplot2",
  "lubridate", "xts", "readr"
)

# Install missing packages only if permitted.
# Record package versions; do not silently upgrade during analysis.
invisible(lapply(required_packages, require, character.only = TRUE))

dir.create("outputs/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/figures", recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/processed", recursive = TRUE, showWarnings = FALSE)
```

```r
# R/01_inspect_data.R
library(data.table)

raw <- fread("data/raw/JPM-15Oct25.csv", na.strings = c("", "NA"))

cat("Rows:", nrow(raw), " Columns:", ncol(raw), "\\n")
print(names(raw))
print(raw[, .N, by = Type][order(-N)])
print(raw[, .N, by = `#RIC`])
print(raw[, lapply(.SD, function(x) sum(is.na(x)))])
print(raw[, .(first = min(`Date-Time`), last = max(`Date-Time`))])

# Parse offset-aware timestamps. Confirm parsing retains the -04 offset.
# A parser that supports fractional seconds and explicit offsets is required.
raw[, timestamp := as.POSIXct(
  `Date-Time`,
  format = "%Y-%m-%dT%H:%M:%OS%z",
  tz = "America/New_York"
)]

stopifnot(!all(is.na(raw$timestamp)))

trades_raw <- raw[Type == "Trade"]
quotes_raw <- raw[Type == "Quote"]
conditions_raw <- raw[Type == "Mkt. Condition"]
corrections_raw <- raw[Type == "Correction"]

cat("Trade rows:", nrow(trades_raw), "\\n")
cat("Quote rows:", nrow(quotes_raw), "\\n")
cat("Market-condition rows:", nrow(conditions_raw), "\\n")
cat("Correction rows:", nrow(corrections_raw), "\\n")

# Trade-level validity and distribution diagnostics
print(trades_raw[, .(
  n = .N,
  missing_price = sum(is.na(Price)),
  missing_volume = sum(is.na(Volume)),
  missing_exchange = sum(is.na(`Ex/Cntrb.ID`)),
  zero_volume = sum(Volume == 0, na.rm = TRUE),
  min_price = min(Price, na.rm = TRUE),
  max_price = max(Price, na.rm = TRUE),
  median_volume = median(Volume, na.rm = TRUE),
  p99_volume = quantile(Volume, .99, na.rm = TRUE),
  max_volume = max(Volume, na.rm = TRUE)
)])

# Quote-level diagnostics
print(quotes_raw[, .(
  n = .N,
  missing_bid = sum(is.na(`Bid Price`)),
  missing_ask = sum(is.na(`Ask Price`)),
  missing_bid_size = sum(is.na(`Bid Size`)),
  missing_ask_size = sum(is.na(`Ask Size`)),
  crossed = sum(`Bid Price` > `Ask Price`, na.rm = TRUE),
  locked = sum(`Bid Price` == `Ask Price`, na.rm = TRUE)
)])

fwrite(raw[, .N, by = Type], "outputs/tables/event_type_counts.csv")
```

The starter code is an inspection scaffold, not a completed TAQ construction script. Confirm the timestamp parser's behavior on the actual strings and validate the resulting timezone and clock times. In R, `%z` parsing behavior can vary by platform; if necessary use a robust ISO-8601 parser such as `lubridate::ymd_hms()` with the offset preserved. Do not continue if timestamps become `NA` or shift unexpectedly.

After inspection, create explicit mapping functions for trade and quote records and convert them to the exact formats required by the installed `highfrequency` version.

## 22. Final completion checklist

The project is complete only when all applicable items below are satisfied.

- [ ] Supplied JPM CSV file inspected and object structure documented.
- [ ] Security symbol and date verified from the data.
- [ ] Raw-versus-preprocessed status established.
- [ ] Trade/quote fields mapped and documented.
- [ ] Cleaning rules and exclusions documented.
- [ ] Regular-session sample created.
- [ ] Trade/quote matching validated or confirmed unnecessary.
- [ ] Quoted spread calculated.
- [ ] Effective spread calculated with documented trade signs.
- [ ] Five-minute realized spread calculated.
- [ ] Price impact calculated.
- [ ] Overall summary statistics produced.
- [ ] Exchange-level comparison produced.
- [ ] Seven-period intraday analysis produced.
- [ ] Trade-size analysis produced.
- [ ] Roll model estimated or its non-estimability documented.
- [ ] Sub-sampled spread analysis produced or limitation documented.
- [ ] Realized spread versus lag produced or limitation documented.
- [ ] Quote-size / imbalance diagnostics produced if fields support them.
- [ ] Optional volatility analysis completed or explicitly omitted.
- [ ] All figures and tables generated reproducibly.
- [ ] Written report follows the reference report's organization.
- [ ] Findings and conclusions use only JPM results.
- [ ] Scripts run from a clean session.
- [ ] README and package/session information included.

## 23. Reference report page guide

Use these locations in `LiquidityMeasuresJPM.pdf`:

| Reference pages | Content to mirror |
|---|---|
| 1 | Dataset overview, exchange counts, list of analyses |
| 2–3 | Quoted and effective spread definitions, exchange comparison |
| 3–4 | Realized spread definition, five-minute lag, realized spread versus lag |
| 4 | Sub-sampled spreads and start of intraday analysis |
| 5 | Intraday liquidity figure and conclusions / estimator comparison |
| 6–8 | R code for data loading, exchange statistics, liquidity measures, and hourly analysis |
| 9 | Price/midpoint, quote-size, and imbalance diagnostics |

The PDF is a methodological and presentation template. The supplied JPM dataset is the empirical source for this project. All JPM results must be freshly computed.
