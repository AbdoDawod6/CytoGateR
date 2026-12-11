# tests/testthat/test-pipeline-order.R
# Every clustering run follows CytoGateR's architecture, in order:
#   01 QC -> 02 compensation -> 03 preprocessing (live/dead filter,
#   transformation) -> 04 gating (chosen population) -> 05 analysis
# preprocessFlowData() (R/utils/preprocessing.R) runs 01-04; the step helpers
# are in R/utils/pipeline_utils.R.
#
# Run this file alone from the project root with:
#   testthat::test_file("tests/testthat/test-pipeline-order.R")
library(testthat)

.source_relative_to_root("R/utils/qc_utils.R")
.source_relative_to_root("R/utils/preprocessing.R")
.source_relative_to_root("R/utils/pipeline_utils.R")
.source_relative_to_root("R/utils/hd_loading.R")
.source_relative_to_root("R/utils/bonsai_utils.R")
if (!exists("%||%")) `%||%` <- function(a, b) if (is.null(a)) b else a

skip_if_not_installed("flowCore")
skip_if_not_installed("flowWorkspace")
suppressPackageStartupMessages({ library(flowCore); library(flowWorkspace) })

PBMC <- test_path("test_PBMC_10k_v2.fcs")
MARKERS <- c("CD3-FITC", "CD4-PE", "CD8-APC", "CD19-BV421")

# A spillover matrix for three of the file's channels, with real spill.
spill3 <- function() {
  m <- diag(3)
  dimnames(m) <- list(NULL, c("CD3-FITC", "CD4-PE", "CD8-APC"))
  m[1, 2] <- 0.15; m[2, 3] <- 0.05
  m
}

# A GatingSet built the way the Interactive Gating tab builds one, with a
# parent gate, a child gate and a negated child.
gated_tree <- function(ff) {
  gs <- GatingSet(flowSet(ff))
  gs <- applyGatingTransform(gs)
  d <- exprs(gh_pop_get_data(gs[[1]]))
  g1 <- rectangleGate(list("FSC-A" = quantile(d[, "FSC-A"], c(0.1, 1)),
                           "SSC-A" = quantile(d[, "SSC-A"], c(0, 0.9))), filterId = "Cells")
  gs_pop_add(gs, g1, parent = "root", name = "Cells")
  g2 <- rectangleGate(list("CD3-FITC" = c(median(d[, "CD3-FITC"]), Inf)), filterId = "T")
  gs_pop_add(gs, g2, parent = "/Cells", name = "T")
  gs_pop_add(gs, g2, parent = "/Cells", name = "nonT", negated = TRUE)
  suppressMessages(recompute(gs))
  list(gs = gs, tree = extractGateTree(gs[[1]]))
}

test_that("preprocessFlowData runs QC, compensation, preprocessing and gating in that order", {
  ff <- read.FCS(PBMC, transformation = FALSE)
  pr <- preprocessFlowData(ff, list(markers = MARKERS, perform_qc = FALSE, n_events = 1000))
  expect_equal(pr$steps, c("qc", "compensation", "livedead", "transform", "gating", "sample", "scale"))
})

test_that("QC sees uncompensated events and compensation is applied to the QC'd events", {
  skip_if_not_installed("flowAI")
  path <- make_test_fcs(n_events = 8000, n_fluor = 3, with_spillover = FALSE)
  ff <- read.FCS(path, transformation = FALSE)
  m <- diag(3); dimnames(m) <- list(NULL, c("FL1-A", "FL2-A", "FL3-A")); m[1, 2] <- 0.2
  seen_by_qc <- NULL
  real_qc <- performQC
  local_mocked_qc <- function(flow_data, qc_settings = list()) {
    seen_by_qc <<- exprs(flow_data)
    real_qc(flow_data, modifyList(qc_settings, list(write_report = FALSE)))
  }
  assign("performQC", local_mocked_qc, envir = environment(preprocessFlowData))
  on.exit(assign("performQC", real_qc, envir = environment(preprocessFlowData)), add = TRUE)
  pr <- suppressWarnings(preprocessFlowData(ff, list(markers = c("FL1-A", "FL2-A"), perform_qc = TRUE,
                                    spillover_matrix = m, n_events = 500,
                                    qc_settings = list(max_anomalies = 1))))
  expect_equal(seen_by_qc, exprs(ff), check.attributes = FALSE)   # QC before compensation
  expect_true(pr$metrics$compensation$applied)
  expect_equal(nrow(pr$compensated_data), nrow(pr$qc_data))       # compensation of the QC'd events
  expect_false(isTRUE(all.equal(exprs(pr$compensated_data)[, "FL2-A"],
                                exprs(pr$qc_data)[, "FL2-A"])))
})

test_that("compensation uses the Compensation tab's matrix, else the file's $SPILL, else none", {
  ff <- read.FCS(PBMC, transformation = FALSE)
  expect_equal(resolveSpillover(ff, NULL)$source, "none")
  expect_equal(resolveSpillover(ff, spill3())$source, "compensation tab")

  path <- make_test_fcs(n_events = 500, n_fluor = 3, with_spillover = TRUE)
  ff2 <- read.FCS(path, transformation = FALSE)
  expect_equal(resolveSpillover(ff2, NULL)$source, "file ($SPILL)")
  tab <- diag(2); dimnames(tab) <- list(NULL, c("FL1-A", "FL2-A"))
  expect_equal(resolveSpillover(ff2, tab)$source, "compensation tab")
  # A tab matrix for other channels falls back to the file's matrix.
  expect_warning(r <- resolveSpillover(ff2, spill3()), "does not match")
  expect_equal(r$source, "file ($SPILL)")
})

test_that("the live/dead filter removes events above the threshold, before gating", {
  ff <- read.FCS(PBMC, transformation = FALSE)
  thr <- quantile(exprs(ff)[, "LD-BV510"], 0.8)
  ld <- applyLiveDeadFilter(ff, "LD-BV510", thr)
  expect_true(ld$metrics$applied)
  expect_true(all(exprs(ld$data)[, "LD-BV510"] <= thr))
  expect_equal(ld$metrics$removed, sum(exprs(ff)[, "LD-BV510"] > thr))
  expect_false(applyLiveDeadFilter(ff, "None", 1)$metrics$applied)
  # Data frames (CSV/TSV input) too, including data.table
  dt <- data.table::as.data.table(exprs(ff))
  expect_equal(nrow(applyLiveDeadFilter(dt, "LD-BV510", thr)$data), nrow(ld$data))

  pr <- preprocessFlowData(ff, list(markers = MARKERS, perform_qc = FALSE, n_events = 1e6,
                                    livedead = list(channel = "LD-BV510", threshold = thr)))
  expect_equal(nrow(pr$pregate_data), nrow(ld$data))
  expect_equal(nrow(pr$scaled_data), nrow(ld$data))
})

test_that("a replayed gate tree keeps exactly the gating tab's events", {
  ff <- read.FCS(PBMC, transformation = FALSE)
  g <- gated_tree(ff)
  expect_equal(g$tree$nodes$path, c("/Cells", "/Cells/T", "/Cells/nonT"))
  # The tree is plain R objects: it survives the trip to an async worker.
  tree <- unserialize(serialize(g$tree, NULL))
  for (pop in g$tree$nodes$path) {
    r <- applyGateTree(ff, tree, pop)
    expect_identical(r$indices, which(gh_pop_get_indices(g$gs[[1]], pop)), info = pop)
  }
  expect_equal(applyGateTree(ff, tree, "root")$metrics$final_count, nrow(ff))
  expect_error(applyGateTree(ff, tree, "/NotAGate"), "not in the Interactive Gating")
})

test_that("only the chosen population is sampled and scaled for analysis", {
  ff <- read.FCS(PBMC, transformation = FALSE)
  g <- gated_tree(ff)
  n_t <- gh_pop_get_count(g$gs[[1]], "/Cells/T")
  pr <- preprocessFlowData(ff, list(markers = MARKERS, perform_qc = FALSE, n_events = 1e6,
                                    gate_tree = g$tree, population = "/Cells/T"))
  expect_equal(pr$metrics$gating$final_count, n_t)
  expect_equal(nrow(pr$sampled_data), n_t)
  # The analysed events are the gated events, transformed.
  t_idx <- which(gh_pop_get_indices(g$gs[[1]], "/Cells/T"))
  expected <- transformData(ff[t_idx, ], MARKERS, TRUE, 5)
  expect_equal(unname(pr$sampled_data[order(pr$sampled_indices), ]), unname(expected))
  # Scaling is computed on the gated population.
  expect_equal(unname(colMeans(pr$scaled_data)), rep(0, length(MARKERS)), tolerance = 1e-8)

  pr_small <- preprocessFlowData(ff, list(markers = MARKERS, perform_qc = FALSE, n_events = 500,
                                          gate_tree = g$tree, population = "/Cells/T"))
  expect_equal(nrow(pr_small$scaled_data), 500)
})

test_that("compensation, live/dead and gate all reach the clustered events", {
  ff <- read.FCS(PBMC, transformation = FALSE)
  g <- gated_tree(ff)
  thr <- quantile(exprs(ff)[, "LD-BV510"], 0.9)
  pr <- preprocessFlowData(ff, list(markers = MARKERS, perform_qc = FALSE, n_events = 1e6,
                                    spillover_matrix = spill3(),
                                    livedead = list(channel = "LD-BV510", threshold = thr),
                                    gate_tree = g$tree, population = "/Cells"))
  expect_equal(pr$metrics$compensation$source, "compensation tab")
  # Expected by hand: compensate, filter, then gate (gate replayed on the
  # compensated, live events, as the gating tab sees them).
  comp <- compensate(ff, compensation(spill3()))
  live <- comp[exprs(comp)[, "LD-BV510"] <= thr, ]
  gated <- applyGateTree(live, g$tree, "/Cells")$data
  expect_equal(nrow(pr$scaled_data), nrow(gated))
  expect_equal(unname(pr$sampled_data[order(pr$sampled_indices), ]),
               unname(transformData(gated, MARKERS, TRUE, 5)))
})

test_that("'Cluster all N events' reapplies compensation, live/dead and the gate", {
  skip_if_not_installed("FNN")
  ff <- read.FCS(PBMC, transformation = FALSE)
  path <- tempfile(fileext = ".fcs")
  write.FCS(ff, path)
  g <- gated_tree(ff)
  thr <- quantile(exprs(ff)[, "LD-BV510"], 0.9)
  steps <- list(spillover_matrix = spill3(), livedead = list(channel = "LD-BV510", threshold = thr),
                gate_tree = g$tree, population = "/Cells/T")
  pr <- preprocessFlowData(ff, c(list(markers = MARKERS, perform_qc = FALSE, n_events = 3000), steps))
  clusters <- kmeans(pr$scaled_data, 4)$cluster
  out_csv <- tempfile(fileext = ".csv")
  res <- labelAllEventsInFile(path, MARKERS, TRUE, 5, pr$scaled_data, clusters, out_csv,
                              chunk_size = 3000, spillover_matrix = steps$spillover_matrix,
                              livedead = steps$livedead, gate_tree = steps$gate_tree,
                              population = steps$population)
  n_in_population <- pr$metrics$gating$final_count
  expect_equal(res$n_events, nrow(ff))
  expect_equal(res$n_labelled, n_in_population)
  expect_equal(sum(res$counts), n_in_population)
  labels <- utils::read.csv(out_csv)
  expect_equal(sum(!is.na(labels$cluster)), n_in_population)
  # The analysed events themselves get their own cluster back.
  comp <- compensate(ff, compensation(spill3()))
  live_rows <- which(exprs(comp)[, "LD-BV510"] <= thr)
  t_rows <- live_rows[applyGateTree(comp[live_rows, ], g$tree, "/Cells/T")$indices]
  expect_true(all(!is.na(labels$cluster[t_rows])))
  expect_true(all(is.na(labels$cluster[-t_rows])))
})

test_that("the QC summary counts events removed by live/dead and by the gate", {
  tab <- buildQCSummaryTable(
    qc_metrics = list(initial_count = 1000, final_count = 950, removed_count = 50),
    qc_status = "Pass",
    livedead = list(applied = TRUE, removed = 100),
    gating = list(applied = TRUE, population = "/Cells/T", initial_count = 850, final_count = 400))
  expect_equal(tab$Metric[4], "Removed: outside gate /Cells/T")
  expect_equal(tab$Events[4], "450")
  expect_equal(tab$Events[5], "400")
})
