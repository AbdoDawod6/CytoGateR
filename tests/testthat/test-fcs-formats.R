# tests/testthat/test-fcs-formats.R
# CytoGateR reads files over 500,000 events, and every event for "Cluster all
# N events", with its own block reader (readFCSEventBlock(), R/utils/hd_loading.R)
# instead of flowCore. These tests write each list-mode layout instruments use
# (write_raw_fcs(), helper-fcs.R) and check that the block reader and the
# sampled loader give exactly what flowCore::read.FCS() gives, which is how the
# app reads files of up to 500,000 events.
#
# Run this file alone from the project root with:
#   testthat::test_file("tests/testthat/test-fcs-formats.R")
library(testthat)

.source_relative_to_root("R/utils/hd_loading.R")
if (!exists("%||%")) `%||%` <- function(a, b) if (is.null(a)) b else a

CHANNELS <- c("FSC-A", "SSC-A", "FL1-A", "FL2-A", "FL3-A")

# The app's reference read for files of up to 500,000 events.
flowcore_read <- function(path) {
  suppressWarnings(flowCore::exprs(flowCore::read.FCS(path, transformation = FALSE)))
}

write_layout <- function(n_events = 3000, max_value = 250000, ...) {
  path <- tempfile(fileext = ".fcs")
  write_raw_fcs(path, n_events, CHANNELS, synthetic_events(length(CHANNELS), max_value), ...)
  path
}

expect_reads_like_flowcore <- function(path, n_events = 3000, tolerance = 1.5e-8) {
  ref <- flowcore_read(path)
  expect_equal(dim(ref), c(n_events, length(CHANNELS)))

  layout <- fcsDataLayout(path)
  expect_false(is.null(layout))
  block <- readFCSEventBlock(path, 1, n_events, layout)
  expect_equal(block, ref, check.attributes = FALSE, tolerance = tolerance)
  expect_equal(unname(colnames(block)), CHANNELS)

  # A block from the middle, as labelAllEventsInFile() reads them.
  mid <- readFCSEventBlock(path, 1001, 1500, layout)
  expect_equal(mid, ref[1001:1500, ], check.attributes = FALSE, tolerance = tolerance)

  # Stride sampling of a "large" file (max_events below the event count).
  res <- readFCSchunked(path, max_events = 1000, block_events = 700)
  expect_true(res$subsampled)
  expect_equal(flowCore::exprs(res$ff), ref[seq(1, n_events, by = res$step), ],
               check.attributes = FALSE, tolerance = tolerance)
}

test_that("32-bit float data reads like flowCore, both byte orders", {
  skip_if_not_installed("flowCore")
  expect_reads_like_flowcore(write_layout(datatype = "F"))
  expect_reads_like_flowcore(write_layout(datatype = "F", byteord = "4,3,2,1"))
})

test_that("64-bit float data reads like flowCore, both byte orders", {
  skip_if_not_installed("flowCore")
  # flowCore::flowFrame() keeps about 8 significant digits of a double here;
  # a relative difference of 1e-7 is far below any instrument's precision.
  expect_reads_like_flowcore(write_layout(datatype = "D"), tolerance = 1e-7)
  expect_reads_like_flowcore(write_layout(datatype = "D", byteord = "4,3,2,1"), tolerance = 1e-7)
})

test_that("16- and 32-bit integer data reads like flowCore, both byte orders", {
  skip_if_not_installed("flowCore")
  for (ord in c("1,2,3,4", "4,3,2,1")) {
    expect_reads_like_flowcore(write_layout(datatype = "I", bits = 16, max_value = 65535, byteord = ord))
    expect_reads_like_flowcore(write_layout(datatype = "I", bits = 32, max_value = 1e6, byteord = ord))
  }
})

test_that("integer data keeps only the bits $PnR needs, as flowCore does", {
  skip_if_not_installed("flowCore")
  # Older instruments store 10-bit values in 16-bit fields ($PnR 1024); bits
  # above the 10th are not part of the value.
  path <- write_layout(datatype = "I", bits = 16, ranges = 1024, max_value = 5000)
  expect_reads_like_flowcore(path)
  expect_lte(max(readFCSEventBlock(path, 1, 3000)), 1024)
})

test_that("values above $PnR are capped at $PnR, as flowCore's default read does", {
  skip_if_not_installed("flowCore")
  # Float data that goes past the stated range (some instruments do this), so
  # files over and under 500,000 events give the same values.
  path <- write_layout(datatype = "F", ranges = 100000, max_value = 250000)
  # flowCore warns that it truncates; that is the behaviour being matched.
  suppressWarnings(expect_reads_like_flowcore(path))
  expect_equal(max(readFCSEventBlock(path, 1, 3000)), 100000)
  raw <- readFCSEventBlock(path, 1, 3000, truncate_max_range = FALSE)
  expect_gt(max(raw), 100000)
})

test_that("files over 99,999,999 bytes are found through $BEGINDATA", {
  skip_if_not_installed("flowCore")
  # Such files must write 0 as the data offset in the HEADER; simulated here
  # without writing 100 MB.
  path <- write_layout(datatype = "F", offsets_in_header = FALSE)
  header <- rawToChar(readBin(path, "raw", 58))
  expect_equal(as.numeric(trimws(substr(header, 27, 34))), 0)
  expect_reads_like_flowcore(path)
})

test_that("a layout the block reader does not handle falls back to flowCore", {
  skip_if_not_installed("flowCore")
  # fcsDataLayout() returns NULL for layouts it does not handle (for example
  # mixed bit widths); readFCSchunked() must then use flowCore for the read.
  path <- write_layout(datatype = "F")
  ref <- flowcore_read(path)
  real_layout <- fcsDataLayout
  assign("fcsDataLayout", function(datapath) NULL, envir = environment(readFCSchunked))
  on.exit(assign("fcsDataLayout", real_layout, envir = environment(readFCSchunked)), add = TRUE)
  res <- readFCSchunked(path, max_events = 1000)
  expect_true(res$subsampled)
  expect_equal(flowCore::exprs(res$ff), ref[seq(1, 3000, by = res$step), ], check.attributes = FALSE)
})

test_that("mixed integer bit widths are left to flowCore", {
  skip_if_not_installed("flowCore")
  path <- write_raw_fcs(tempfile(fileext = ".fcs"), 500, CHANNELS[1:4],
                        synthetic_events(4, 60000), datatype = "I", bits = c(16, 16, 32, 32))
  expect_null(fcsDataLayout(path))
})

test_that("event counts and channel names come from the file's keywords", {
  skip_if_not_installed("flowCore")
  path <- write_layout(n_events = 1234, datatype = "F")
  expect_equal(fcsEventCount(path), 1234)
  layout <- fcsDataLayout(path)
  expect_equal(layout$n_tot, 1234)
  expect_equal(layout$channels, CHANNELS)
})
