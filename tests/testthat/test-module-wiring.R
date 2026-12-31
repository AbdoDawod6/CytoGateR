# tests/testthat/test-module-wiring.R
# L2 — every tab's server, run with the inputs a user would set (testServer, no
# browser). Async work runs in this process (helper-app.R), so each test goes
# from upload to result and checks it, along with what a tab hands to the next
# through app_state:
#   Compensation  -> app_state$spillover_matrix -> Data Upload, Gating, Analysis
#   Data Upload   -> processed_data (pre-gate events) -> Interactive Gating
#   Gating        -> app_state$gate_tree -> Data Upload, Analysis
#   Data Upload   -> processed_data CSV export -> Results & Export
#   Settings      -> app_state$plot_settings
#
# Run this file alone from the project root with:
#   testthat::test_file("tests/testthat/test-module-wiring.R")
library(testthat)
library(shiny)

PBMC    <- test_path("test_PBMC_10k_v2.fcs")
MARKERS <- c("CD3-FITC", "CD4-PE", "CD8-APC", "CD19-BV421")

# ---- Fixtures ----------------------------------------------------------------

# Inputs for one Data Upload run (QC off unless asked: flowAI is slow).
raw_run_inputs <- function(session, path = PBMC, population = "root", qc = FALSE,
                           methods = "PCA", n_events = 3000, livedead = "None",
                           threshold = NULL) {
  session$setInputs(fcsFile = file_input(path))
  session$setInputs(selectedMarkers = MARKERS, transform = TRUE, cofactor = 150,
                    nEvents = n_events, methods = methods, perplexity = 30,
                    use_barnes_hut = TRUE, tsne_theta = 0.5, tsne_max_iter = 300,
                    n_neighbors = 15, pca_components = 4, performQC = qc,
                    maxAnomalies = 10, applyCompensation = TRUE,
                    liveDeadMarkerSelect = livedead, liveDeadThresholdSlider = threshold,
                    analysisPopulation = population)
}

# A finished Data Upload run, for the tabs that start from it.
run_raw_analysis <- function(app_state, ...) {
  out <- NULL
  testServer(rawDataModuleServer, args = list(app_state = app_state), {
    raw_run_inputs(session, ...)
    session$setInputs(run = 1)
    run_promises(session)
    out <<- processedData()
  })
  out
}

cluster_inputs <- function(session, method = "K-means", k = 5) {
  session$setInputs(`clustering-clusterMethod` = method, `clustering-numClusters` = k,
                    `clustering-identifyPopulations` = TRUE,
                    `clustering-highExpressionThreshold` = 0.5,
                    `clustering-lowExpressionThreshold` = -0.5,
                    `clustering-minConfidenceThreshold` = 0.3,
                    `clustering-showClusteringOptions` = TRUE)
  session$setInputs(`clustering-runClustering` = 1)
  run_promises(session)
}

# Single-stain controls with a known spillover matrix: every event of the FLk
# control is bright in FLk and spills SPILL[k, j] of it into FLj.
SPILL <- matrix(c(1,    0.20, 0.05,
                  0.10, 1,    0.15,
                  0.02, 0.08, 1), 3, byrow = TRUE,
                dimnames = list(NULL, c("FL1-A", "FL2-A", "FL3-A")))
write_controls <- function(dir) {
  set.seed(7)
  n <- 3000
  one <- function(stained) {
    true <- matrix(0, n, 3)
    if (!is.null(stained)) true[, stained] <- rnorm(n, 20000, 2000)
    fl <- true %*% SPILL + matrix(rnorm(n * 3, 200, 20), n, 3)
    m <- cbind(`FSC-A` = rnorm(n, 50000, 5000), `SSC-A` = rnorm(n, 20000, 3000), fl)
    colnames(m)[3:5] <- colnames(SPILL)
    m
  }
  files <- c(unstained = "unstained.fcs", `FL1-A` = "FL1_single.fcs",
             `FL2-A` = "FL2_single.fcs", `FL3-A` = "FL3_single.fcs",
             sample = "sample.fcs")
  paths <- file.path(dir, files)
  names(paths) <- names(files)
  flowCore::write.FCS(flowCore::flowFrame(one(NULL)), paths[["unstained"]])
  for (k in 1:3) flowCore::write.FCS(flowCore::flowFrame(one(k)), paths[[k + 1]])
  mix <- rbind(one(1)[1:1000, ], one(2)[1:1000, ], one(3)[1:1000, ])
  flowCore::write.FCS(flowCore::flowFrame(mix), paths[["sample"]])
  paths
}

# Draw a gate in the Interactive Gating tab the way a user does: pick the
# parent and axes, show the plot, start gating, brush or click, save.
draw_gate <- function(session, input, output, name, type, x, y = NULL, parent = "root",
                      brush = NULL, clicks = NULL) {
  session$setInputs(parent_population = parent, x_channel = x, y_channel = y %||% "",
                    plot_mode = "static", plot_type = "scatter")
  output$static_plot                         # the plot stores the parent's events
  session$setInputs(population_name = name, gate_type = type)
  session$setInputs(start_gating = (input$start_gating %||% 0) + 1)
  if (!is.null(brush)) session$setInputs(plot_brush = brush)
  for (i in seq_len(NROW(clicks))) {
    session$setInputs(plot_click = list(x = clicks$x[i], y = clicks$y[i]))
  }
  session$setInputs(save_gate = (input$save_gate %||% 0) + 1)
}

pop_count <- function(gs, path) {
  flowWorkspace::gh_pop_get_count(gs[[1]], path)
}

# ---- Data Upload & QC ---------------------------------------------------------

test_that("Data Upload: a run goes QC -> compensation -> transform -> scale -> PCA", {
  res <- run_raw_analysis(make_app_state())
  expect_false(is.null(res))
  expect_equal(res$steps, c("qc", "compensation", "livedead", "transform",
                            "gating", "sample", "scale"))
  expect_equal(nrow(res$scaled_data), 3000)
  expect_equal(unname(round(colMeans(res$scaled_data), 8)), rep(0, 4))
  expect_equal(colnames(res$plot_data)[1:4], MARKERS)
  expect_true(all(c("pca1", "pca2") %in% colnames(res$plot_data)))
  expect_s4_class(res$pregate_data, "flowFrame")
  expect_identical(res$population, "root")
})

test_that("Data Upload: QC runs, and every dimensionality reduction method returns coordinates", {
  res <- run_raw_analysis(make_app_state(), qc = TRUE, n_events = 1500,
                          methods = c("t-SNE", "UMAP", "PCA", "MDS"))
  expect_false(is.null(res$metrics$qc))
  expect_true(res$metrics$qc$status %in% c("Pass", "Warn"))
  for (col in c("tsne1", "tsne2", "umap1", "umap2", "pca1", "pca2", "mds1", "mds2")) {
    expect_true(col %in% colnames(res$plot_data), info = col)
    expect_false(anyNA(res$plot_data[[col]]), info = col)
  }
  expect_equal(nrow(res$plot_data), 1500)
})

test_that("Data Upload: the QC table always describes the latest run", {
  testServer(rawDataModuleServer, args = list(app_state = make_app_state()), {
    table_now <- function() {
      st <- qcState()
      buildQCSummaryTable(st$metrics, st$status, st$livedead, gating = st$gating)
    }
    # QC fails (no event may be removed): the flagged events are counted, and
    # the report that explains them can be downloaded
    raw_run_inputs(session, qc = TRUE, livedead = "LD-BV510", threshold = 1000)
    session$setInputs(maxAnomalies = 0, run = 1)
    run_promises(session)
    failed <- table_now()
    expect_equal(failed$Status[c(2, 5)], c("Error", "Error"))
    expect_false(any(failed$Events[1:2] == EM_DASH))
    expect_equal(failed$Events[3:5], rep(EM_DASH, 3))
    report <- readLines(output$downloadQCReport, warn = FALSE)
    if (ensurePandoc()) {
      expect_false(any(grepl("No flowAI anomaly report", report)))
      expect_true(any(grepl("flowAI|Quality Control", report)))
    } else {
      expect_true(any(grepl("pandoc was not found", report)))
    }

    # QC off, same file: the error goes, and the other steps are counted
    session$setInputs(performQC = FALSE, run = 2)
    run_promises(session)
    tab <- table_now()
    kept <- nrow(processedData()$pregate_data)
    loaded <- processedData()$metrics$livedead$initial_count
    expect_equal(tab$Status, c(EM_DASH, "Skip", "Pass", "Skip", "OK"))
    expect_equal(tab$Events[c(1, 5)], format(c(loaded, kept), big.mark = ",", trim = TRUE))
    expect_equal(tab$Events[2], EM_DASH)

    # QC fails again: nothing left over from the run before
    session$setInputs(performQC = TRUE, run = 3)
    run_promises(session)
    expect_equal(table_now(), failed)
  })
})

test_that("Data Upload: live/dead filter removes events above the threshold", {
  res <- run_raw_analysis(make_app_state(), livedead = "LD-BV510", threshold = 1000)
  ld <- res$metrics$livedead
  expect_true(ld$applied)
  expect_equal(ld$final_count, sum(flowCore::exprs(res$pregate_data)[, "LD-BV510"] <= 1000))
  expect_true(all(flowCore::exprs(res$pregate_data)[, "LD-BV510"] <= 1000))
  expect_gt(ld$removed, 0)
})

test_that("Data Upload: CSV input runs the same pipeline", {
  csv <- tempfile(fileext = ".csv")
  ff <- flowCore::read.FCS(PBMC, transformation = FALSE)
  data.table::fwrite(as.data.frame(flowCore::exprs(ff)), csv)
  res <- run_raw_analysis(make_app_state(), path = csv)
  expect_equal(nrow(res$scaled_data), 3000)
  expect_equal(colnames(res$plot_data)[1:4], MARKERS)
})

test_that("Data Upload: every clustering method runs and identifies populations", {
  app_state <- make_app_state()
  testServer(rawDataModuleServer, args = list(app_state = app_state), {
    raw_run_inputs(session, n_events = 2000)
    session$setInputs(run = 1)
    run_promises(session)
    for (m in c("K-means", "DBSCAN", "FlowSOM", "Phenograph")) {
      session$setInputs(`clustering-dbscanEps` = 0.5, `clustering-dbscanMinPts` = 10,
                        `clustering-som_xdim` = 6, `clustering-som_ydim` = 6,
                        `clustering-som_clusters` = 5, `clustering-som_rlen` = 10,
                        `clustering-phenoK` = 30)
      cluster_inputs(session, method = m)
      cr <- clustering_results$clustering_results()
      expect_identical(cr$method, m)
      expect_length(cr$cluster_ids, 2000)
      expect_gte(length(unique(cr$cluster_ids)), 2)
      pops <- clustering_results$populations()
      expect_s3_class(pops, "data.frame")
      expect_true(all(c("Cluster", "Population") %in% colnames(pops)), info = m)
    }
  })
})

test_that("Data Upload: the same file and settings give the same result on every run", {
  ids <- list()
  for (run in 1:2) {
    app_state <- make_app_state()
    testServer(rawDataModuleServer, args = list(app_state = app_state), {
      raw_run_inputs(session, n_events = 1500, methods = c("t-SNE", "UMAP", "PCA"))
      session$setInputs(run = 1)
      run_promises(session)
      out <- list(plot = processedData()$plot_data)
      session$setInputs(`clustering-som_xdim` = 6, `clustering-som_ydim` = 6,
                        `clustering-som_clusters` = 5, `clustering-som_rlen` = 10,
                        `clustering-phenoK` = 30)
      for (m in c("K-means", "FlowSOM", "Phenograph")) {
        cluster_inputs(session, method = m)
        out[[m]] <- clustering_results$clustering_results()$cluster_ids
      }
      ids[[run]] <<- out
    })
  }
  expect_equal(ids[[1]]$plot, ids[[2]]$plot)
  for (m in c("K-means", "FlowSOM", "Phenograph")) {
    expect_identical(ids[[1]][[m]], ids[[2]][[m]], info = m)
  }
})

test_that("Data Upload: merging clusters and resetting works from the clustering panel", {
  app_state <- make_app_state()
  testServer(rawDataModuleServer, args = list(app_state = app_state), {
    raw_run_inputs(session, n_events = 2000)
    session$setInputs(run = 1)
    run_promises(session)
    cluster_inputs(session, k = 5)
    before <- clustering_results$clustering_results()$cluster_ids
    session$setInputs(`clustering-showMergeModal` = 1)
    session$setInputs(clustersToMerge = c("1", "2"), mergedClusterName = "T cells")
    session$setInputs(performMerge = 1)
    mh <- mergeHistory()
    expect_true(mh$active)
    expect_equal(length(unique(mh$current_clusters)), 4)
    expect_equal(sum(mh$current_clusters == mh$current_clusters[before == 1][1]),
                 sum(before %in% c(1, 2)))
    session$setInputs(`clustering-resetMerging` = 1)
    expect_false(mergeHistory()$active)
  })
})

test_that("Data Upload: 'Cluster all N events' labels every event in the file", {
  app_state <- make_app_state()
  testServer(rawDataModuleServer, args = list(app_state = app_state), {
    raw_run_inputs(session, n_events = 2000)
    session$setInputs(run = 1)
    run_promises(session)
    cluster_inputs(session, k = 4)
    session$setInputs(labelAllEvents = 1)
    run_promises(session)
    out <- allEventLabels()
    expect_false(is.null(out))
    expect_equal(out$n_events, 10000)
    expect_equal(out$n_labelled, 10000)
    lab <- data.table::fread(out$csv)
    expect_equal(nrow(lab), 10000)
    expect_setequal(unique(lab[[ncol(lab)]]), unique(clustering_results$clustering_results()$cluster_ids))
  })
})

# ---- Compensation ---------------------------------------------------------------

test_that("Compensation: a matrix computed from single-stain controls matches the spill and reaches app_state", {
  dir <- tempfile("controls"); dir.create(dir)
  paths <- write_controls(dir)
  app_state <- make_app_state()
  testServer(compensationModuleServer, args = list(app_state = app_state), {
    session$setInputs(fcs_files = file_input(unname(paths)))
    session$setInputs(unstained_file = "unstained.fcs",
                      `control_FL1-A` = "FL1_single.fcs",
                      `control_FL2-A` = "FL2_single.fcs",
                      `control_FL3-A` = "FL3_single.fcs",
                      experimental_files_selection = "sample.fcs")
    session$setInputs(validate_assignment = 1)
    expect_true(values$validated_assignment)
    session$setInputs(compute_matrix = 1)
    run_promises(session)
    m <- values$current_matrix
    expect_false(is.null(m))
    m <- m[colnames(SPILL), colnames(SPILL)]
    expect_equal(unname(m), unname(SPILL), tolerance = 0.02)
  })
  shared <- isolate(app_state$spillover_matrix)
  expect_false(is.null(shared))
  expect_equal(unname(shared[colnames(SPILL), colnames(SPILL)]), unname(SPILL), tolerance = 0.02)
})

test_that("Compensation: an uploaded matrix is shared, edits apply and reset restores it", {
  csv <- tempfile(fileext = ".csv")
  write.csv(`rownames<-`(SPILL, colnames(SPILL)), csv)
  app_state <- make_app_state()
  testServer(compensationModuleServer, args = list(app_state = app_state), {
    session$setInputs(matrix_upload = file_input(csv))
    expect_equal(unname(values$current_matrix), unname(SPILL))
    expect_match(output$computation_status, "Matrix uploaded", fixed = TRUE)
    expect_match(output$computation_status, "Fluorophores: FL1-A, FL2-A, FL3-A", fixed = TRUE)
    expect_match(output$computation_status, "Channels compensated: 3", fixed = TRUE)
    session$setInputs(enable_editing = TRUE)
    session$setInputs(matrix_editor_cell_edit = list(row = 1, col = 2, value = "0.3"))
    expect_equal(unname(values$current_matrix[1, 2]), 0.3)
    expect_equal(isolate(app_state$spillover_matrix)[1, 2], 0.3)
    session$setInputs(reset_matrix = 1)
    expect_equal(unname(values$current_matrix), unname(SPILL))
  })
  expect_equal(unname(isolate(app_state$spillover_matrix)), unname(SPILL))
})

test_that("Compensation -> Data Upload: the tab's matrix is the one the analysis applies", {
  m <- diag(3); dimnames(m) <- list(NULL, c("CD3-FITC", "CD4-PE", "CD8-APC"))
  m[1, 2] <- 0.15
  app_state <- make_app_state()
  app_state$spillover_matrix <- m
  res <- run_raw_analysis(app_state)
  expect_identical(res$metrics$compensation$source, "compensation tab")
  raw <- flowCore::exprs(flowCore::read.FCS(PBMC, transformation = FALSE))
  expected <- raw[, colnames(m)] %*% solve(m)
  expect_equal(unname(flowCore::exprs(res$pregate_data)[1:50, colnames(m)]),
               unname(expected[1:50, ]), tolerance = 1e-6)
})

# ---- Interactive Gating ------------------------------------------------------------

test_that("Gating -> Data Upload: gates drawn on the run's events decide what is clustered", {
  app_state <- make_app_state()
  res <- run_raw_analysis(app_state)
  # As in the app: the Gating tab opens on "existing" before the run finishes.
  processed <- reactiveVal(NULL)
  raw_results <- list(processed_data = processed)
  gated_counts <- NULL
  testServer(gatingModuleServer,
             args = list(app_state = app_state, raw_data_results = raw_results), {
    session$setInputs(data_source = "existing")
    processed(res)
    session$flushReact()
    expect_false(is.null(values$current_gs))
    session$setInputs(sample_select = flowWorkspace::sampleNames(values$current_gs))
    expect_equal(pop_count(values$current_gs, "root"), nrow(res$pregate_data))

    # Rectangle (brush) on scatter, then a polygon (clicks) inside it.
    draw_gate(session, input, output, "Cells", "rectangle", "FSC-A", "SSC-A",
              brush = list(xmin = 800, xmax = 3000, ymin = 100, ymax = 2000))
    expect_true("/Cells" %in% flowWorkspace::gs_get_pop_paths(values$current_gs))
    d <- values$full_population_data
    q <- function(ch, p) unname(quantile(d[[ch]], p))
    draw_gate(session, input, output, "CD3pos", "polygon", "CD3-FITC", "CD4-PE", parent = "/Cells",
              clicks = data.frame(x = c(q("CD3-FITC", .4), q("CD3-FITC", .99), q("CD3-FITC", .99), q("CD3-FITC", .4)),
                                  y = c(q("CD4-PE", .01), q("CD4-PE", .01), q("CD4-PE", .99), q("CD4-PE", .99))))
    expect_true("/Cells/CD3pos" %in% flowWorkspace::gs_get_pop_paths(values$current_gs))
    session$flushReact()
    gated_counts <<- c(cells = pop_count(values$current_gs, "/Cells"),
                       cd3 = pop_count(values$current_gs, "/Cells/CD3pos"))
  })
  tree <- isolate(app_state$gate_tree)
  expect_setequal(tree$nodes$path, c("/Cells", "/Cells/CD3pos"))
  expect_gt(gated_counts[["cd3"]], 0)
  expect_lt(gated_counts[["cd3"]], gated_counts[["cells"]])

  # The Data Upload picker lists the gates, and a run analyses only the gate.
  testServer(rawDataModuleServer, args = list(app_state = app_state), {
    raw_run_inputs(session, population = "/Cells/CD3pos", n_events = 100000)
    html <- as.character(output$populationSelectUI$html)
    expect_match(html, "/Cells/CD3pos", fixed = TRUE)
    session$setInputs(run = 1)
    run_promises(session)
    gated <- processedData()
    expect_equal(gated$metrics$gating$final_count, gated_counts[["cd3"]])
    expect_equal(nrow(gated$scaled_data), gated_counts[["cd3"]])
    expect_identical(gated$population, "/Cells/CD3pos")
  })
})

test_that("Gating: new files are compensated with the Compensation tab's matrix", {
  m <- diag(3); dimnames(m) <- list(NULL, c("CD3-FITC", "CD4-PE", "CD8-APC"))
  m[1, 2] <- 0.15
  app_state <- make_app_state()
  app_state$spillover_matrix <- m
  testServer(gatingModuleServer,
             args = list(app_state = app_state,
                         raw_data_results = list(processed_data = function() NULL)), {
    session$setInputs(data_source = "new")
    session$setInputs(fcs_files = file_input(PBMC))
    session$flushReact()
    gs <- values$current_gs
    expect_false(is.null(gs))
    expect_equal(unname(flowWorkspace::gh_get_compensations(gs[[1]])@spillover), unname(m))
  })
})

test_that("Gating: every gate type replays in the analysis exactly as the GatingSet counts it", {
  ff <- flowCore::read.FCS(PBMC, transformation = FALSE)
  gs <- applyGatingTransform(flowWorkspace::GatingSet(flowCore::flowSet(ff)))
  d <- as.data.frame(flowCore::exprs(flowWorkspace::gh_pop_get_data(gs[[1]])))
  q <- function(ch, p) unname(quantile(d[[ch]], p))
  x <- "CD3-FITC"; y <- "CD4-PE"
  box <- data.frame(x = c(q(x, .2), q(x, .8)), y = c(q(y, .2), q(y, .8)))
  tri <- data.frame(x = c(q(x, .1), q(x, .9), q(x, .5)), y = c(q(y, .1), q(y, .1), q(y, .9)))
  gates <- list(
    rect   = createRectangleGate(box, x, y, "rect"),
    poly   = createPolygonGate(tri, x, y, "poly"),
    ell    = createEllipseGate(tri, x, y, "ell"),
    intv   = createIntervalGate(box, x, "intv"),
    thr    = createThresholdGate(box[1, , drop = FALSE], x, "thr", direction = "above"),
    bnd    = createBoundaryGate(box[2, , drop = FALSE], x, "bnd")
  )
  for (nm in names(gates)) flowWorkspace::gs_pop_add(gs, gates[[nm]], parent = "root", name = nm)
  quads <- createQuadrantGates(data.frame(x = q(x, .5), y = q(y, .5)), x, y, "Q")
  for (nm in names(quads)) flowWorkspace::gs_pop_add(gs, quads[[nm]], parent = "root", name = nm)
  flowWorkspace::recompute(gs)
  tree <- extractGateTree(gs[[1]])
  for (path in tree$nodes$path) {
    expected <- flowWorkspace::gh_pop_get_indices(gs[[1]], path)
    got <- applyGateTree(ff, tree, path)
    expect_equal(sort(got$indices), which(expected), info = path)
    expect_gt(length(got$indices), 0)
  }
  expect_equal(length(tree$nodes$path), length(gates) + length(quads))
})

# ---- Analysis (batch) -----------------------------------------------------------------

batch_inputs <- function(session, paths, population = "root", normalize = FALSE,
                         qc = FALSE, method = "PCA", cluster_method = "K-means") {
  session$setInputs(batchFile = file_input(paths))
  session$setInputs(batchSelectedMarkers = MARKERS, batchTransform = TRUE, batchCofactor = 150,
                    batchEvents = 1500, batchPerformQC = qc, batchMaxAnomalies = 10,
                    batchApplyCompensation = TRUE, batchPopulation = population,
                    batchDimRedMethod = method, batchPerplexity = 30, batch_tsne_max_iter = 300,
                    batch_use_barnes_hut = TRUE, batchTsneTheta = 0.5, batchNeighbors = 15,
                    batchPcaComponents = 2, showBatchClustering = TRUE,
                    batchClusterMethod = cluster_method, batchNumClusters = 4,
                    batchDbscanEps = 0.5, batchDbscanMinPts = 10, batchSomXdim = 6,
                    batchSomYdim = 6, batchSomClusters = 4, batchSomRlen = 10, batchPhenoK = 30,
                    batchIdentifyPops = TRUE, batchHighExpressionThreshold = 0.5,
                    batchLowExpressionThreshold = -0.5, batchMinConfidenceThreshold = 30,
                    batchNormalize = normalize,
                    batchReferenceSample = if (normalize) "sample_1" else "",
                    batchNormMaxLms = 2)
}

two_samples <- function() {
  dir <- tempfile("batch"); dir.create(dir)
  p <- file.path(dir, c("donor_A.fcs", "donor_B.fcs"))
  file.copy(PBMC, p[1])
  ff <- flowCore::read.FCS(PBMC, transformation = FALSE)
  flowCore::exprs(ff) <- flowCore::exprs(ff)[rev(seq_len(nrow(ff))), ]   # different file, same cells
  flowCore::write.FCS(ff, p[2])
  p
}

test_that("Analysis: batch runs every sample through the same steps and clusters each", {
  paths <- two_samples()
  app_state <- make_app_state()
  testServer(batchAnalysisModuleServer, args = list(app_state = app_state), {
    batch_inputs(session, paths, qc = TRUE)
    expect_length(batchSamples(), 2)
    session$setInputs(runBatchAnalysis = 1)
    run_promises(session, timeout = 300)
    br <- batchResults()
    expect_length(br, 2)
    for (r in br) {
      expect_equal(r$preprocess_results$metrics$compensation$applied %||% FALSE,
                   isTRUE(r$preprocess_results$metrics$compensation$applied))
      expect_true(r$preprocess_results$metrics$qc$status %in% c("Pass", "Warn"))
      expect_equal(nrow(r$plot_data), 1500)
      expect_true(all(c("Cluster", "Population") %in% colnames(r$plot_data)), info = r$name)
      expect_equal(length(unique(r$plot_data$Cluster)), 4)
    }
  })
})

test_that("Analysis: batch with gaussNorm and each dimensionality reduction method", {
  paths <- two_samples()
  for (method in c("t-SNE", "UMAP", "PCA")) {
    app_state <- make_app_state()
    testServer(batchAnalysisModuleServer, args = list(app_state = app_state), {
      batch_inputs(session, paths, normalize = TRUE, method = method)
      session$setInputs(runBatchAnalysis = 1)
      run_promises(session, timeout = 300)
      br <- batchResults()
      expect_length(br, 2)
      expect_false(is.null(batchNormParams()), info = method)
      for (r in br) expect_true(isTRUE(r$normalized), info = method)
    })
  }
})

test_that("Gating -> Analysis: batch applies the gate tree to every sample", {
  paths <- two_samples()
  ff <- flowCore::read.FCS(PBMC, transformation = FALSE)
  gs <- applyGatingTransform(flowWorkspace::GatingSet(flowCore::flowSet(ff)))
  flowWorkspace::gs_pop_add(gs, flowCore::rectangleGate(`FSC-A` = c(800, 3000), `SSC-A` = c(100, 2000)),
                            parent = "root", name = "Cells")
  flowWorkspace::recompute(gs)
  n_cells <- pop_count(gs, "/Cells")
  app_state <- make_app_state()
  app_state$gate_tree <- extractGateTree(gs[[1]])
  testServer(batchAnalysisModuleServer, args = list(app_state = app_state), {
    batch_inputs(session, paths, population = "/Cells")
    session$setInputs(batchEvents = 100000)
    session$setInputs(runBatchAnalysis = 1)
    run_promises(session, timeout = 300)
    for (r in batchResults()) {
      expect_equal(r$preprocess_results$metrics$gating$final_count, n_cells, info = r$name)
      expect_equal(nrow(r$plot_data), n_cells, info = r$name)
    }
  })
})

# ---- Results & Export --------------------------------------------------------------

test_that("Data Upload -> Results & Export: the processed-data CSV export loads and analyses", {
  app_state <- make_app_state()
  csv <- NULL
  testServer(rawDataModuleServer, args = list(app_state = app_state), {
    raw_run_inputs(session, n_events = 2000)
    session$setInputs(run = 1)
    run_promises(session)
    cluster_inputs(session, k = 4)
    # The download is written to the session's temporary folder: keep a copy.
    csv <<- tempfile(fileext = ".csv")
    file.copy(output$downloadProcessedData, csv)
  })
  expect_true(file.exists(csv))
  exported <- read.csv(csv, check.names = FALSE)
  expect_true(all(c(MARKERS, "Cluster", "Population") %in% colnames(exported)))

  testServer(processedDataModuleServer, args = list(app_state = app_state), {
    session$setInputs(cleanedFile = file_input(csv, "processed_data.csv"))
    expect_true(all(MARKERS %in% markers_cleaned()))
    expect_false(any(c("pca1", "Cluster") %in% markers_cleaned()))
    for (method in c("PCA", "t-SNE", "UMAP", "MDS")) {
      session$setInputs(selected_markers = MARKERS, selected_treatment = "Population",
                        analysis_type = "Marker Comparison", dimred_method = method,
                        perplexity_cleaned = 30, neighbors = 15, min_dist = 0.1,
                        pca_components = 2, n_clusters = 4)
      session$setInputs(run_cleaned = (input$run_cleaned %||% 0) + 1)
      run_promises(session)
      ar <- analysis_results()
      expect_false(is.null(ar), info = method)
      expect_equal(ar$dimred_method, method)
      expect_equal(nrow(ar$dimred_data), 2000, info = method)
      expect_true(is.atomic(ar$dimred_data$Treatment), info = method)
      for (type in c("Marker Comparison", "Treatment Comparison", "Fold Change", "Summary Statistics")) {
        session$setInputs(analysis_type = type)
        expect_no_error(output$plot)
      }
    }
  })
})

# ---- Settings ----------------------------------------------------------------------

test_that("Settings: applied plot settings reach app_state", {
  app_state <- make_app_state()
  testServer(settingsModuleServer, args = list(app_state = app_state), {
    session$setInputs(global_plot_width = 900, global_plot_height = 700, global_font_size = 14,
                      global_point_size = 3, global_color_palette = "plasma")
    session$setInputs(apply_plot_settings = 1)
  })
  ps <- isolate(app_state$plot_settings)
  expect_equal(ps[c("width", "height", "font_size", "point_size", "color_palette")],
               list(width = 900, height = 700, font_size = 14, point_size = 3,
                    color_palette = "plasma"))
})
