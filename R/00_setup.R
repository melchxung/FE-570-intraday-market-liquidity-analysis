options(stringsAsFactors = FALSE)
options(digits = 10)
options(digits.secs = 9)

Sys.setenv(TZ = "America/New_York")

required_packages <- c(
  "highfrequency", "data.table", "dplyr", "ggplot2",
  "lubridate", "xts", "readr", "rmarkdown", "knitr"
)

missing <- required_packages[!vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) {
  stop("Missing required packages: ", paste(missing, collapse = ", "))
}

invisible(lapply(required_packages, library, character.only = TRUE))

dir.create("data/raw", recursive = TRUE, showWarnings = FALSE)
dir.create("data/processed", recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/figures", recursive = TRUE, showWarnings = FALSE)
dir.create("outputs/processed", recursive = TRUE, showWarnings = FALSE)

tz_et <- "America/New_York"
