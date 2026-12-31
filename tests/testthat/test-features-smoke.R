# tests/testthat/test-features-smoke.R
# L1 — function/stress tests. Each block is guarded so a missing function
# reports (SKIP/NOTE) rather than errors, per the Stress/Smoke Test Kit.
library(testthat); library(flowCore)

test_that("QC runs and summarises (§2.2)", {
  skip_if_not(exists("performQC"), "performQC not on branch")
  ff  <- read.FCS(make_test_fcs(n_events = 8000))
  qc  <- performQC(ff)
  expect_true(!is.null(qc))
  expect_true(qc$status %in% c("Pass", "Warn", "Skip", "Error"))
  if (exists("buildQCSummaryTable")) {
    tab <- buildQCSummaryTable(qc$metrics)
    expect_s3_class(tab, "data.frame")
  }
})

test_that("a sample is never given another sample's QC report", {
  dir <- tempfile("qc_reports_"); dir.create(dir); on.exit(unlink(dir, recursive = TRUE))
  file.create(file.path(dir, "anonymous_A.fcs_QC.html"))
  expect_equal(basename(locateQCReport(dir, "A.fcs")), "anonymous_A.fcs_QC.html")
  expect_null(locateQCReport(dir, "B.fcs"))
})

test_that("QC handles files whose time unit is long (Sony ID7000: $TIMESTEP = 1)", {
  set.seed(1); n <- 20000
  file_with <- function(time, step = "1") {
    ff <- flowFrame(cbind(`FSC-A` = rnorm(n, 5e4, 5e3), `FL1-A` = rnorm(n, 1e3, 100), Time = sort(time)))
    keyword(ff)[["$TIMESTEP"]] <- step; ff
  }
  quiet_qc <- function(ff, ...) performQC(ff, list(write_report = FALSE, ...))
  seconds  <- runif(n, 0, 200)   # seconds with decimals, as the ID7000 writes them

  # A steady recording passes, exactly as the same times in 0.01 s units do
  sony <- file_with(seconds); fine <- sony
  exprs(fine)[, "Time"] <- exprs(sony)[, "Time"] * 100; keyword(fine)[["$TIMESTEP"]] <- "0.01"
  qc <- quiet_qc(sony)
  expect_true(qc$status %in% c("Pass", "Warn"))
  expect_equal(nrow(qc$data), nrow(quiet_qc(fine)$data))
  # The kept events have the file's own times (flowCore stores single precision)
  kept <- exprs(qc$data)[, "Time"]; own <- c(-Inf, exprs(sony)[, "Time"], Inf)
  i <- findInterval(kept, own)
  expect_lt(max(pmin(kept - own[i], own[i + 1] - kept)), 1e-4)
  expect_equal(keyword(qc$data)[["$TIMESTEP"]], "1")

  # An interrupted recording is still stopped
  bad <- quiet_qc(file_with(c(runif(n * 0.7, 0, 100), runif(n * 0.3, 150, 160))))
  expect_equal(bad$status, "Error")
  expect_match(bad$error, "flagged")

  # Whole-second times use 1 s bins; ordinary files are left alone
  expect_equal(qcTimeUnits(file_with(floor(seconds)))$bin_seconds, 1)
  expect_no_match(paste(quiet_qc(file_with(floor(seconds)))$error), "timestep")
  for (step in c("0.01", "unknown")) {
    ff <- file_with(floor(seconds * 100), step)
    expect_identical(qcTimeUnits(ff), list(data = ff, scale = 1, bin_seconds = 0.1))
  }
})

test_that("gaussNorm aligns multiple samples to a reference (§2.3)", {
  skip_if_not(exists("applyGaussNorm"), "applyGaussNorm not on branch")
  markers <- c("FL1-A","FL2-A","FL3-A")
  mk <- function(seed) { set.seed(seed)
    matrix(pmax(0, rnorm(3000*3, 1000, 300)), ncol = 3, dimnames = list(NULL, markers)) }
  samples <- list(s1 = mk(1), s2 = mk(2), s3 = mk(3))
  out <- applyGaussNorm(samples, markers, reference_id = "s1")
  expect_true(!is.null(out$normalized))
  expect_true(!is.null(out$params))
})

test_that("all clustering methods run via the shared dispatcher (§2.5/§3.4)", {
  skip_if_not(exists("runClustering"), "runClustering not on branch")
  set.seed(1); md <- matrix(rnorm(1500*4), ncol = 4)
  for (m in c("K-means","DBSCAN","FlowSOM","Phenograph")) {
    res <- tryCatch(runClustering(md, m, list()), error = function(e) e)
    expect_false(inherits(res, "error"), info = paste("method:", m))
  }
})

test_that("spectral detection logic flags wide, un-compensated files (§2.4)", {
  spec <- make_spectral_frame(34)
  conv <- read.FCS(make_test_fcs(n_fluor = 6, with_spillover = TRUE))
  is_spectral <- function(ff) ncol(ff) > 30 &&
    !any(toupper(c("$SPILLOVER","$SPILL","SPILLOVER","SPILL")) %in% toupper(names(keyword(ff))))
  expect_true(is_spectral(spec))
  expect_false(is_spectral(conv))
  if (exists("isSpectralFlowFrame"))
    expect_true(isSpectralFlowFrame(spec)$is_spectral)
  else message("NOTE: isSpectralFlowFrame() not on branch — §2.4 may be uncommitted.")
})

# ---- STRESS CASES ----

test_that("STRESS: strided read caps events for a large file (§2.4 technique)", {
  big <- make_test_fcs(n_events = 600000, n_fluor = 6)
  n   <- as.integer(keyword(read.FCS(big, which.lines = 1), "$TOT")[[1]])
  expect_gt(n, 500000)
  if (exists("readFCSchunked")) {
    res <- readFCSchunked(big, max_events = 500000)
    expect_true(res$subsampled)
    expect_lte(res$n_loaded, 520000)
  } else {
    # read.FCS(which.lines=) seeks once per event: minutes for 300k lines.
    # Only used when the block reader is missing.
    step <- ceiling(n / 500000)
    sub  <- read.FCS(big, which.lines = seq(1, n, by = step))
    expect_lte(nrow(sub), 520000)
    message("NOTE: readFCSchunked() not on branch — technique works, helper undeployed.")
  }
})

test_that("STRESS: pipeline functions survive degenerate inputs", {
  skip_if_not(exists("runClustering"))
  tiny <- matrix(rnorm(30*3), ncol = 3)
  expect_error(runClustering(tiny, "FlowSOM", list()), NA)
  one  <- matrix(rnorm(500), ncol = 1)
  expect_error(prcomp(one, scale. = FALSE), NA)
})

test_that("STRESS: large-N clustering respects a guard / completes", {
  skip_if_not(exists("runClustering"))
  set.seed(1); big_md <- matrix(rnorm(60000*5), ncol = 5)
  res <- tryCatch(runClustering(big_md, "K-means", list()),
                  error = function(e) e)
  expect_false(inherits(res, "error"))
})
