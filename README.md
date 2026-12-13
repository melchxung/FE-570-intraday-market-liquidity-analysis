# Intraday Market Liquidity Analysis: JPM

This project analyzes JPMorgan Chase & Co. (JPM) on October 15, 2025 using the supplied raw event export.

## Raw input

- `data/raw/JPM-15Oct25.csv`
- The raw file is never modified.

## Run

From the repository root in R:

```r
source("R/run_all.R")
rmarkdown::render("report/liquidity_analysis_report.Rmd", output_format = "html_document")
rmarkdown::render("report/liquidity_analysis_report.Rmd", output_format = "pdf_document")
```

## Output

- `outputs/tables/` contains the CSV results behind the report and figures.
- `outputs/figures/` contains PNG charts.
- `outputs/processed/` contains the raw timestamped stream and cleaned regular-session matched data.
- `report/liquidity_analysis_report.Rmd` contains the written report.
- `report/jpm_liquidity_template.tex` and `report/references.bib` contain the standalone template-format report and its APA bibliography. The figures come from `outputs/figures/`; the report's numerical results are a static snapshot and should be checked against regenerated tables after rerunning the analysis.

## Template-format LaTeX report

Compile from the `report/` directory with `pdflatex`, `biber`, and two further `pdflatex` passes:

```text
pdflatex -interaction=nonstopmode -halt-on-error jpm_liquidity_template.tex
biber jpm_liquidity_template
pdflatex -interaction=nonstopmode -halt-on-error jpm_liquidity_template.tex
pdflatex -interaction=nonstopmode -halt-on-error jpm_liquidity_template.tex
```

For Overleaf, upload the `.tex` and `.bib` files and the `intraday_effective_spread.png`, `realized_spread_by_horizon.png`, and `stevens_logo.png` images from `outputs/figures/` to the project root (or put the images in a `figures/` folder). Upload the repository's `R/` directory into an `R/` folder in the Overleaf project; the appendix imports selected scripts as code listings, and the directory contains the complete analysis. Select the `.tex` file as the main document and use Biber for the bibliography.

## Method

The primary sample contains regular-session trades from 09:30:00 inclusive to 16:00:00 exclusive. Raw Trade dispositions are mutually exclusive; field-level missingness counts are overlapping diagnostics because one row can fail multiple required fields. Prevailing quotes are matched from the separate quote stream using source event order and compared directly with trade-attached quote snapshots. The supplied fields do not establish that this feed-provided two-sided quote state is NBBO or consolidated. Effective and realized spreads use the full-spread convention, `2*d*(price-midpoint)`. Trade direction uses quote-midpoint classification with a tick-test fallback (Lee-Ready-style); it is an estimate, not observed aggressor-side data. Crossed prevailing quotes are separately labeled as unclassified, not as absent quotes.

Valid quotes require finite, positive, non-crossed bid and ask prices and a finite midpoint. A selected two-sided state with a non-finite price is invalidated rather than replaced by an older quote; future-quote matching only uses valid states.

The primary five-minute realized-spread sample is trades executed strictly before 15:55 ET with a valid future quote strictly before 16:00 ET. Effective spread, realized spread, and price impact are reported on the same primary observations and reconcile as ES = RS + PI. The sample audit reports exact-boundary trades and reasons for otherwise eligible trades not entering the estimate. Estimates using the full regular-session trade sample with and without extended-hours future quotes are reported as sensitivities. Trade-index subsampling and fixed-time-bin subsampling are reported separately.

The Roll estimate uses sample covariance between adjacent transaction-price changes in source order within each reported group. Filtering to a group precedes differencing, so successive trades in an exchange group can have trades from other exchanges between them. It is an indirect estimator relying on bid-ask-bounce and price-process assumptions, not a direct quoted-spread measure; the classic estimate is undefined for nonnegative covariance.

Matching uses an explicit as-of procedure rather than relying on timestamp-only matching defaults: source sequence resolves repeated timestamps, and the saved validation checks confirm the selected prior event and future event. The `highfrequency` package remains part of the project environment, but its matcher is not used to obscure this feed-specific event-order rule.

## Requirements

R 4.x with `highfrequency`, `data.table`, `dplyr`, `ggplot2`, `lubridate`, `xts`, `readr`, `rmarkdown`, and `knitr`.

The optional PDF render additionally requires a LaTeX installation, such as TinyTeX.
