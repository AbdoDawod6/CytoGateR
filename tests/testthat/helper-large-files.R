# tests/testthat/helper-large-files.R
# Machinery for test-large-pipeline.R: generated FCS files of millions of
# events, and running each step of the analysis in its own R process with a
# time limit while measuring its run time and peak memory.

# CYTOGATER_LARGE_TESTS=true runs everything; =quick runs one 600,000-event
# file and three fast methods (a few minutes), to check the setup.
large_tests_mode <- function() tolower(Sys.getenv("CYTOGATER_LARGE_TESTS"))
large_tests_enabled <- function() large_tests_mode() %in% c("true", "quick")

# Generated files are kept between runs (they take a minute to write).
large_test_dir <- function() {
  dir <- Sys.getenv("CYTOGATER_LARGE_TEST_DIR",
                    file.path(Sys.getenv("USERPROFILE", path.expand("~")), ".cytogater", "large-test-files"))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  normalizePath(dir, winslash = "/")
}

if (!exists("%||%")) `%||%` <- function(a, b) if (is.null(a)) b else a

# FSC-A, SSC-A, (n_channels - 3) fluorescence channels and Time, 32-bit float
# data, 4 populations. Written in blocks, so memory stays small at any size.
#
# Time runs from 0 to 1000 whatever the event count (steady flow; 10 s at
# flowAI's default TIMESTEP of 0.01, so 100 bins in its flow-rate check).
# flowAI's flow-rate check is unstable on long steady recordings: on simulated
# steady flow (random arrival times) it flagged 0-60% of events with 200-500
# bins and 5-13% with 1,000-3,000, but 0% with 100-150 bins at 500,000 events
# (2026-12-02). A longer Time axis would make these tests fail on flowAI, not
# on CytoGateR. The "v2" in the name keeps files made with the old Time axis
# (event index / 1000) from being reused.
large_test_file <- function(n_events, n_channels) {
  name <- sprintf("synthetic_v2_%s_events_%dch.fcs",
                  format(n_events, big.mark = "", scientific = FALSE), n_channels)
  path <- file.path(large_test_dir(), name)
  n_fluor <- n_channels - 3
  channels <- c("FSC-A", "SSC-A", sprintf("FL%d-A", seq_len(n_fluor)), "Time")
  markers <- c("", "", sprintf("CD%d", seq_len(n_fluor)), "")
  expected_bytes <- 4 * as.numeric(n_events) * n_channels
  if (!file.exists(path) || file.size(path) < expected_bytes) {
    gen <- synthetic_events(n_channels - 1)
    events <- function(start, end) cbind(gen(start, end), (start:end) * (1000 / n_events))
    write_raw_fcs(path, n_events, channels, events, markers = markers,
                  block_events = 1000000L)
  }
  list(path = path, n_events = n_events, n_channels = n_channels,
       fluor = channels[3:(n_channels - 1)], mb = file.size(path) / 2^20)
}

project_root <- function() {
  for (p in c(".", file.path("..", ".."))) {
    if (file.exists(file.path(p, "global.R"))) return(normalizePath(p, winslash = "/"))
  }
  stop("Run the tests from the project root.")
}

# Runs fun(...) in a new R process with the app's utilities loaded, so a step
# that hangs can be stopped and its memory is its own. Returns
#   list(status = "ok" | "timeout" | "error", value, seconds, peak_mb,
#        baseline_mb, detail)
# peak_mb is the process's peak memory; baseline_mb is the memory after
# loading packages, before the step.
run_in_child <- function(fun, args = list(), timeout_s = 1800) {
  environment(fun) <- globalenv()  # do not ship the caller's environment
  child <- function(fun, args, root) {
    setwd(root)
    suppressPackageStartupMessages({
      for (p in c("flowCore", "FlowSOM", "Rphenograph", "dbscan", "Rtsne", "uwot",
                  "FNN", "yaml", "ape", "igraph", "flowAI", "data.table", "future", "promises")) {
        library(p, character.only = TRUE)
      }
    })
    for (f in list.files("R/utils", pattern = "\\.R$", full.names = TRUE)) source(f)
    mem_mb <- function(peak) {
      mi <- ps::ps_memory_info()
      if (peak && "peak_wset" %in% names(mi)) return(mi[["peak_wset"]] / 2^20)
      if (peak && file.exists("/proc/self/status")) {
        hwm <- grep("^VmHWM", readLines("/proc/self/status"), value = TRUE)
        if (length(hwm)) return(as.numeric(gsub("[^0-9]", "", hwm)) / 1024)
      }
      mi[["rss"]] / 2^20
    }
    gc()
    baseline <- mem_mb(peak = FALSE)
    t0 <- proc.time()[["elapsed"]]
    value <- do.call(fun, args)
    list(value = value, seconds = proc.time()[["elapsed"]] - t0,
         peak_mb = mem_mb(peak = TRUE), baseline_mb = baseline)
  }
  out <- tryCatch(
    c(list(status = "ok", detail = ""),
      callr::r(child, args = list(fun, args, project_root()), timeout = timeout_s,
               libpath = .libPaths(), show = FALSE)),
    callr_timeout_error = function(e) {
      list(status = "timeout", detail = sprintf("stopped after %d s", timeout_s),
           seconds = timeout_s, peak_mb = NA_real_, baseline_mb = NA_real_)
    },
    error = function(e) {
      msg <- conditionMessage(e)
      if (!is.null(e$parent)) msg <- paste(msg, conditionMessage(e$parent))
      list(status = "error", detail = gsub("\\s+", " ", msg),
           seconds = NA_real_, peak_mb = NA_real_, baseline_mb = NA_real_)
    })
  out
}

# One row per measured step, appended to tests/large-file-results.csv so run
# times can be compared across versions of the app.
record_large_result <- function(file_info, step, res, setting = "") {
  row <- data.frame(
    date = format(Sys.time(), "%Y-%m-%d %H:%M"),
    commit = tryCatch(system2("git", c("-C", project_root(), "rev-parse", "--short", "HEAD"),
                              stdout = TRUE, stderr = FALSE)[1], error = function(e) NA),
    machine_cores = parallel::detectCores(),
    machine_ram_gb = round(ps::ps_system_memory()$total / 2^30),
    file_events = format(file_info$n_events, scientific = FALSE),
    file_channels = file_info$n_channels,
    file_mb = round(file_info$mb), step = step, setting = setting,
    status = res$status, seconds = round(res$seconds %||% NA_real_, 1),
    peak_mb = round(res$peak_mb %||% NA_real_), baseline_mb = round(res$baseline_mb %||% NA_real_),
    detail = substr(res$detail %||% "", 1, 200))
  csv <- file.path(project_root(), "tests", "large-file-results.csv")
  utils::write.table(row, csv, sep = ",", row.names = FALSE, qmethod = "double",
                     col.names = !file.exists(csv), append = file.exists(csv))
  invisible(row)
}
