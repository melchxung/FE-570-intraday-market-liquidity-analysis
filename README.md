# Intraday Market Liquidity Analysis: JPM

This project analyzes JPMorgan Chase & Co. (JPM) on October 15, 2025 using the supplied raw event export.

## Files and requirements

- `R/`: all 14 analysis scripts, including the entry point `run_all.R`.
- `data/raw/JPM-15Oct25.csv`: raw input required to rerun the pipeline.
  The submission ZIP omits this file because redistribution permission is
  unverified. Obtain the original input from the data provider or instructor
  and place it at this path. The pipeline does not modify it.
- `outputs/processed/regular_session_matched.csv`: cleaned, matched trades for sharing.
- `report/jpm_liquidity_template.pdf`: the standalone report.

Use R 4.x with `highfrequency`, `data.table`, `dplyr`, `ggplot2`,
`lubridate`, `xts`, `readr`, `rmarkdown`, and `knitr`. Building the
standalone PDF also requires `pdflatex` and `biber` (for example, via TinyTeX).

## Run

From the repository root in R:

```r
source("R/run_all.R")
rmarkdown::render("report/liquidity_analysis_report.Rmd", output_format = "html_document")
```

The pipeline regenerates `outputs/tables/`, `outputs/figures/`, and
`outputs/processed/`, then stops if a validation check fails. The cleaned CSV
contains one row per eligible regular-session trade, including 153 with crossed
quotes and missing spreads. `EX`, `PRICE`, and `SIZE` identify the trade
exchange code, dollar price, and shares; `EVENT_TS` retains the source timestamp
and offset, while `DT` is exported in UTC. Quote, direction, spread, and
future-quote columns document the matching. See `exclusion_log.csv` and
`quote_match_validation.csv` in `outputs/tables/` for the audits.

The standalone report's numbers are a static snapshot; check them against the
regenerated tables if the input or analysis changes.

## Template-format LaTeX report

Compile from the `report/` directory with `pdflatex`, `biber`, and two further `pdflatex` passes:

```text
pdflatex -interaction=nonstopmode -halt-on-error jpm_liquidity_template.tex
biber jpm_liquidity_template
pdflatex -interaction=nonstopmode -halt-on-error jpm_liquidity_template.tex
pdflatex -interaction=nonstopmode -halt-on-error jpm_liquidity_template.tex
```

For Overleaf, upload the `.tex` and `.bib` files and the `intraday_price.png`
and `stevens_logo.png` images from
`outputs/figures/` to the project root (or a `figures/` folder). Select the
`.tex` file as the main document and use Biber for the bibliography. The R
scripts are supplied separately and are not needed to compile the static PDF.

## Interpretation

- Regular-session trades are matched to the latest complete prior quote in
  source event order. Trade direction is estimated, not observed.
- The full-session effective-spread mean uses 183,871 valid observations;
  the primary five-minute decomposition uses 165,821 trades before 15:55
  with eligible future quotes before 16:00.
- Venue-specific spreads cannot be calculated from the supplied quote data.
  Exchange tables group trades by execution code using a shared feed quote;
  they do not establish venue quality or confirm NBBO coverage.
