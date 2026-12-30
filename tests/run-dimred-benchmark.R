# Times CytoGateR's four dimensionality-reduction methods on simulated data
# (Table 3 of the paper, docs/performance-benchmark.md). From the project root:
#
#   Rscript tests/run-dimred-benchmark.R                    # about 45 minutes
#   Rscript tests/run-dimred-benchmark.R 1000,2000 1 out.csv   # sizes, runs, file
#
# Every method is called as in the Data Upload & QC tab (R/modules/raw_data_module.R)
# with the app's default settings, inside a future::multisession worker, one at
# a time. Only the method itself is timed: no file reading, QC, preprocessing or
# plotting. Each run uses a new random matrix (seed = run number), and a small
# warm-up call first, so loading the packages is not counted.
#
# Clock: under WSL the system clock can run fast and be set back every half
# minute (seen here: 6% and 1.8 s; a PCA once "took" -1.58 s), so system.time()
# is not reliable. On Linux each call is timed with /proc/uptime, which is never
# set back. At the end all times are scaled by how far the system clock moved
# over the whole run compared with /proc/uptime (1 on a normal clock).
args  <- commandArgs(trailingOnly = TRUE)
sizes <- if (length(args) >= 1) as.integer(strsplit(args[1], ",")[[1]]) else c(5000L, 20000L, 50000L, 100000L)
runs  <- if (length(args) >= 2) as.integer(args[2]) else 3L
out   <- if (length(args) >= 3) args[3] else file.path("tests", "dimred-benchmark-results.csv")
n_markers <- 10L

source(file.path("R", "utils", "clustering.R"))  # classicalMDS()
library(future)
plan(multisession, workers = 2)  # as in global.R

methods <- list(
  "PCA"   = function(x) prcomp(x, center = TRUE, scale. = TRUE),
  "MDS"   = function(x) classicalMDS(x),
  "UMAP"  = function(x) uwot::umap(x, n_neighbors = 15),
  "t-SNE" = function(x) Rtsne::Rtsne(x, dims = 2, perplexity = 30, theta = 0.5, max_iter = 1000,
                                     verbose = FALSE, check_duplicates = FALSE)
)

# Seconds on a clock that is never set (Linux; steps of 0.01 s), else proc.time().
steady_seconds <- function() {
  if (file.exists("/proc/uptime")) scan("/proc/uptime", n = 1, quiet = TRUE) else proc.time()[["elapsed"]]
}

time_in_worker <- function(method, n, seed) {
  f <- methods[[method]]
  value(future({
    set.seed(seed)
    f(scale(matrix(rnorm(200 * n_markers), ncol = n_markers)))  # warm-up
    x <- scale(matrix(rnorm(n * n_markers), ncol = n_markers))
    gc(verbose = FALSE)
    set.seed(123)  # the app's seed
    started <- steady_seconds()
    f(x)
    steady_seconds() - started
  }, seed = NULL, globals = c("f", "n", "n_markers", "seed", "classicalMDS", "steady_seconds")))
}

cat(R.version.string, "|", sessionInfo()$running, "| Rtsne", format(packageVersion("Rtsne")),
    "| uwot", format(packageVersion("uwot")), "|", parallel::detectCores(), "logical CPUs\n")
both_clocks <- function() c(system = as.numeric(Sys.time()), steady = steady_seconds())
run_start <- both_clocks()
results <- NULL
# All sizes once, then again: a slow spell on the computer shows up as a
# difference between runs instead of shifting one size.
for (run in seq_len(runs)) for (n in sizes) for (method in names(methods)) {
  seconds <- time_in_worker(method, n, run)
  cat(sprintf("run %d  %6d events  %-5s %8.2f s (before clock scaling)\n", run, n, method, seconds))
  results <- rbind(results, data.frame(run = run, events = n, markers = n_markers,
                                       method = method, seconds = seconds))
}
elapsed <- both_clocks() - run_start
plan(sequential)

clock_scale <- elapsed[["system"]] / elapsed[["steady"]]
cat(sprintf("\nWhole run: %.1f s; times scaled by %.4f\n", elapsed[["system"]], clock_scale))
results$seconds <- round(results$seconds * clock_scale, 2)
write.csv(results, out, row.names = FALSE)

cat("\nMedian (range), seconds\n")
summary_of <- function(s) sprintf("%.2f (%.2f-%.2f)", median(s), min(s), max(s))
print(tapply(results$seconds, list(results$events, factor(results$method, names(methods))), summary_of),
      quote = FALSE)
