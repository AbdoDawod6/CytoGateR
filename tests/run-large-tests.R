# Runs the large-file tests (tests/testthat/test-large-pipeline.R).
# From the project root:
#   Rscript tests/run-large-tests.R
# Takes about three hours. The first run writes about 1.6 GB of generated
# FCS files to ~/.cytogater/large-test-files (set CYTOGATER_LARGE_TEST_DIR to
# use another folder); later runs reuse them. Each step's time and peak memory
# is appended to tests/large-file-results.csv.
#   Rscript tests/run-large-tests.R quick    # a few minutes: checks the setup
if (file.exists("renv/activate.R")) suppressMessages(source("renv/activate.R"))
mode <- if ("quick" %in% commandArgs(trailingOnly = TRUE)) "quick" else "true"
Sys.setenv(CYTOGATER_LARGE_TESTS = mode)
library(testthat)
# The Bonsai test needs the app's helpers loaded here to check its setup.
source("R/utils/clustering.R")
source("R/utils/bonsai_utils.R")
source("R/utils/hd_loading.R")
res <- test_file("tests/testthat/test-large-pipeline.R", reporter = "progress",
                 stop_on_failure = FALSE)
df <- as.data.frame(res)
cat(sprintf("\n%d tests: %d passed, %d failed, %d skipped\n", nrow(df),
            sum(df$failed == 0 & !df$error & !df$skipped), sum(df$failed > 0 | df$error),
            sum(df$skipped)))
quit(status = if (any(df$failed > 0 | df$error)) 1 else 0)
