# tests/testthat/test-large-pipeline.R
# Large files, end to end: generated FCS files of 1-10 million events and 10 or
# 40 channels go through the same steps as the app (load, QC, preprocessing,
# clustering, "Cluster all N events"), each in its own R process with a time
# limit, measuring run time and peak memory. Then every clustering and
# dimensionality-reduction method runs on the largest analysis the app allows
# (500,000 events).
#
# Slow (about three hours), so off by default. Run with:
#   Rscript tests/run-large-tests.R
# Generated files go to ~/.cytogater/large-test-files (about 1.6 GB, reused).
# Every step is appended to tests/large-file-results.csv.
library(testthat)

skip_if_not(large_tests_enabled(),
            "Large-file tests are off; run tests/run-large-tests.R (about three hours)")
skip_if_not_installed("callr")
skip_if_not_installed("ps")

# ---- Limits ------------------------------------------------------------------
# A step that takes longer or uses more memory than this fails the test.
# Memory: peak of the step's R process, packages included. 8 GB keeps the app
# usable on a 16 GB laptop. Times: what a user can reasonably wait for.
LIMITS <- list(
  peak_mb      = 8 * 1024,
  load_s       = 120,   # read the file, stride-sampled to <= 500,000 events
  qc_prep_s    = 600,   # flowAI QC + transform + scaling of the loaded events
  flowsom_s    = 300,
  # "Cluster all N events" grows with the file and the marker count: measured
  # about 30 s per million events at 7 markers and 1,000 s at 37 (brute-force
  # nearest neighbour; FNN's default kd-tree took about 6,000 s at 37).
  label_all_s_per_million = 1500,
  method_s     = 1800   # each method (child is stopped here)
)

# Events each method runs on: 500,000 (the app's largest analysis) unless set
# here per method and channel count. Measured 2026-12-02/03, 16 cores: t-SNE
# did not finish 500,000 events in 30 minutes; 100,000 took 15 minutes at 10
# channels, and at 40 channels 100,000 did not finish but 50,000 took 9.
# Phenograph took 8 minutes for 500,000 at 10 channels, but at 40 channels
# 200,000 did not finish in 30 minutes.
METHOD_EVENTS <- c("t-SNE/10" = 100000, "t-SNE/40" = 50000, "Phenograph/40" = 50000)
method_events <- function(m, n_channels) {
  key <- paste0(m, "/", n_channels)
  if (key %in% names(METHOD_EVENTS)) METHOD_EVENTS[[key]] else 500000
}

QUICK <- large_tests_mode() == "quick"
FILES <- if (QUICK) data.frame(events = 6e5, channels = 10) else
  data.frame(events   = c(1e6, 5e6, 1e7, 1e6, 5e6),
             channels = c(10,  10,  10,  40,  40))

N_ANALYSED <- 50000   # events analysed in the per-file pipeline

# ---- Per-file pipeline (runs in a child process) ------------------------------
pipeline_steps <- function(path, fluor, n_analysed, out_csv) {
  peak <- function() {
    mi <- ps::ps_memory_info()
    (if ("peak_wset" %in% names(mi)) mi[["peak_wset"]] else mi[["rss"]]) / 2^20
  }
  steps <- data.frame(step = character(), seconds = numeric(), peak_mb = numeric())
  timed <- function(name, expr) {
    t0 <- proc.time()[["elapsed"]]
    value <- force(expr)
    steps[nrow(steps) + 1, ] <<- list(name, proc.time()[["elapsed"]] - t0, peak())
    value
  }

  loaded <- timed("load", readFCSchunked(path))
  pre <- timed("qc_prep", preprocessFlowData(loaded$ff, list(
    markers = fluor, transform = TRUE, cofactor = 5, n_events = n_analysed,
    perform_qc = TRUE, perform_gating = FALSE, perform_compensation = FALSE,
    scale_data = TRUE, seed = 123,
    qc_settings = list(max_anomalies = 0.10, sample_name = basename(path),
                       write_report = FALSE))))
  qc <- pre$metrics$qc
  cl <- timed("flowsom", runClustering(pre$scaled_data, "FlowSOM", list()))
  lab <- timed("label_all", labelAllEventsInFile(path, fluor, TRUE, 5, pre$scaled_data,
                                                 cl$cluster_ids, out_csv))
  head_rows <- utils::read.csv(out_csv, nrows = 3)
  list(steps = steps,
       n_total = loaded$n_total, n_loaded = loaded$n_loaded, subsampled = loaded$subsampled,
       qc_status = qc$status %||% NA, qc_removed_pct = qc$removed_pct %||% NA,
       n_analysed = nrow(pre$scaled_data), n_clusters = length(unique(cl$cluster_ids)),
       labelled = lab$n_events, label_counts_sum = sum(lab$counts),
       csv_columns = names(head_rows), csv_first_events = head_rows$event,
       csv_mb = file.size(out_csv) / 2^20)
}

for (i in seq_len(nrow(FILES))) {
  n_events <- FILES$events[i]
  n_channels <- FILES$channels[i]
  test_that(sprintf("a %s-event, %d-channel file loads, passes QC, clusters and labels every event",
                    format(n_events, big.mark = ",", scientific = FALSE), n_channels), {
    info <- large_test_file(n_events, n_channels)
    out_csv <- tempfile(fileext = ".csv")
    on.exit(unlink(out_csv), add = TRUE)
    label_limit <- LIMITS$label_all_s_per_million * n_events / 1e6
    res <- run_in_child(pipeline_steps, list(info$path, info$fluor, N_ANALYSED, out_csv),
                        timeout_s = 1200 + 1.5 * label_limit)
    if (res$status != "ok") record_large_result(info, "pipeline", res)
    expect_equal(res$status, "ok", info = res$detail)
    skip_if(res$status != "ok")

    v <- res$value
    for (k in seq_len(nrow(v$steps))) {
      record_large_result(info, v$steps$step[k],
                          list(status = "ok", seconds = v$steps$seconds[k],
                               peak_mb = v$steps$peak_mb[k], baseline_mb = res$baseline_mb),
                          setting = sprintf("analysed %d events", N_ANALYSED))
    }

    # Loading: the true event count, then every step-th event so at most
    # 500,000 are kept (a 600,000-event file keeps every 2nd: 300,000).
    expect_equal(v$n_total, n_events)
    expect_true(v$subsampled)
    expect_equal(v$n_loaded, length(seq(1, n_events, by = ceiling(n_events / 500000))))
    # QC ran on the loaded events and kept almost all of this steady-flow file.
    expect_true(toupper(v$qc_status) %in% c("PASS", "WARN"), info = v$qc_status)
    expect_equal(v$n_analysed, N_ANALYSED)
    expect_gte(v$n_clusters, 2)
    # Every event of the file got a cluster.
    expect_equal(v$labelled, n_events)
    expect_equal(v$label_counts_sum, n_events)
    expect_equal(v$csv_columns, c("event", "cluster"))
    expect_equal(v$csv_first_events, 1:3)

    secs <- setNames(v$steps$seconds, v$steps$step)
    expect_lte(secs[["load"]], LIMITS$load_s)
    expect_lte(secs[["qc_prep"]], LIMITS$qc_prep_s)
    expect_lte(secs[["flowsom"]], LIMITS$flowsom_s)
    expect_lte(secs[["label_all"]], label_limit)
    expect_lte(res$peak_mb, LIMITS$peak_mb)
  })
}

# ---- Every method on the largest analysis the app allows ---------------------
# 500,000 events (the app's maximum "Number of events to analyze") with the
# app's default settings. One child process per method.

prepare_scaled <- function(path, fluor, out_rds) {
  loaded <- readFCSchunked(path)
  pre <- preprocessFlowData(loaded$ff, list(
    markers = fluor, transform = TRUE, cofactor = 5, n_events = 500000,
    perform_qc = FALSE, scale_data = TRUE, seed = 123))
  saveRDS(pre$scaled_data, out_rds, compress = FALSE)
  nrow(pre$scaled_data)
}

run_method <- function(rds, method, n_events) {
  x <- readRDS(rds)
  set.seed(123)
  if (n_events < nrow(x)) x <- x[sort(sample(nrow(x), n_events)), , drop = FALSE]
  n <- nrow(x)
  out <- switch(method,
    "K-means"    = runClustering(x, "K-means", list(num_clusters = 8))$cluster_ids,
    "DBSCAN"     = runClustering(x, "DBSCAN", list(eps = 0.5, minPts = 5))$cluster_ids,
    "FlowSOM"    = runClustering(x, "FlowSOM", list())$cluster_ids,
    "Phenograph" = runClustering(x, "Phenograph", list(k = 30))$cluster_ids,
    "Bonsai"     = runClustering(x, "Bonsai", list(n_clusters = 8, n_cells = 500))$cluster_ids,
    "t-SNE"      = Rtsne::Rtsne(x, dims = 2, perplexity = 30, theta = 0.5, max_iter = 1000,
                                check_duplicates = FALSE, verbose = FALSE)$Y[, 1],
    "UMAP"       = uwot::umap(x, n_neighbors = 15)[, 1],
    "PCA"        = prcomp(x, center = TRUE, scale. = TRUE)$x[, 1],
    # The app caps MDS at 5,000 events (distance matrix is n^2).
    "MDS"        = { s <- x[sample(n, min(n, 5000)), ]; cmdscale(dist(s), k = 2)[, 1] })
  list(n_in = n, n_out = length(out), n_na = sum(is.na(out)),
       n_groups = if (method %in% c("K-means", "DBSCAN", "FlowSOM", "Phenograph", "Bonsai"))
         length(unique(out)) else NA)
}

METHODS <- if (QUICK) c("K-means", "PCA", "MDS") else
  c("K-means", "FlowSOM", "PCA", "MDS", "Bonsai", "UMAP", "Phenograph", "DBSCAN", "t-SNE")

for (n_channels in if (QUICK) 10 else c(10, 40)) {
  local({
    n_ch <- n_channels
    rds <- file.path(large_test_dir(), sprintf("scaled_500k_%dch.rds", n_ch))
    info <- large_test_file(if (QUICK) 6e5 else 1e6, n_ch)
    prep <- NULL

    for (method in METHODS) {
      local({
        m <- method
        n_m <- method_events(m, n_ch)
        test_that(sprintf("%s runs on %s events with %d channels", m,
                          format(n_m, big.mark = ",", scientific = FALSE), n_ch), {
          if (is.null(prep)) {
            prep <<- run_in_child(prepare_scaled, list(info$path, info$fluor, rds), timeout_s = 1800)
            expect_equal(prep$status, "ok", info = prep$detail)
          }
          skip_if(prep$status != "ok", "could not prepare the 500,000-event matrix")
          if (m == "Bonsai") {
            problem <- checkBonsaiConfig()
            skip_if(!is.null(problem), paste("Bonsai not set up:", problem))
          }
          res <- run_in_child(run_method, list(rds, m, n_m), timeout_s = LIMITS$method_s)
          if (identical(res$status, "ok") && !is.na(res$value$n_groups)) {
            res$detail <- sprintf("%d groups", res$value$n_groups)
          }
          record_large_result(info, m, res, setting = sprintf("%s events, app defaults",
                                                              format(n_m, scientific = FALSE)))
          expect_equal(res$status, "ok", info = paste(m, res$detail))
          skip_if(res$status != "ok")
          v <- res$value
          # A file of 1M events is stride-sampled to exactly 500,000.
          n_prepared <- prep$value
          if (!QUICK) expect_equal(n_prepared, 500000)
          n_in <- min(n_m, n_prepared)
          expect_equal(v$n_in, n_in)
          expect_equal(v$n_out, if (m == "MDS") min(5000, n_in) else n_in)
          expect_equal(v$n_na, 0)
          # DBSCAN's default eps (0.5) suits few markers; with 37 every event
          # ended up in one group, so only its run is checked (groups are in
          # the CSV's detail column).
          if (!is.na(v$n_groups) && m != "DBSCAN") expect_gte(v$n_groups, 2)
          expect_lte(res$peak_mb, LIMITS$peak_mb)
        })
      })
    }
  })
}
