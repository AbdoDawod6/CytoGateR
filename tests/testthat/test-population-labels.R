# tests/testthat/test-population-labels.R
# identify_cell_populations() (R/utils/clustering.R) on populations with known
# identities: labels need every defining (positive) marker, never come from a
# marker the panel lacks, and stay the same after a gate when scored against
# all live events (populationReference() + scaleReference()).
#
# Run this file alone from the project root with:
#   testthat::test_file("tests/testthat/test-population-labels.R")
library(testthat)

MK <- c("CD3-FITC", "CD4-PE", "CD8-APC", "CD19-BV421")

# Four populations on an arcsinh-like scale: CD4 T, CD8 T, B, and a
# marker-negative population (no template fits it).
make_pops <- function(n = 400, seed = 7) {
  set.seed(seed)
  means <- rbind(
    "CD4 T" = c(3.5, 3.0, 0.2, 0.2),
    "CD8 T" = c(3.5, 0.2, 3.0, 0.2),
    "B"     = c(0.2, 0.2, 0.2, 3.0),
    "Neg"   = c(0.2, 0.2, 0.2, 0.2))
  x <- do.call(rbind, lapply(seq_len(nrow(means)), function(i)
    matrix(rnorm(n * 4, rep(means[i, ], each = n), 0.3), ncol = 4)))
  colnames(x) <- MK
  list(x = x, truth = rep(rownames(means), each = n))
}

# Centres of the true populations in the units of `scaled`.
centres_of <- function(scaled, truth) {
  t(sapply(unique(truth), function(p) colMeans(scaled[truth == p, , drop = FALSE])))
}

EXPECTED <- c("CD4 T" = "CD4+ T cells", "CD8 T" = "CD8+ T cells",
              "B" = "B cells (CD19+)", "Neg" = "Unknown")

test_that("known populations get the right labels", {
  d <- make_pops()
  s <- scale(d$x)
  ref <- scaleReference(populationReference(d$x), s)
  for (r in list(NULL, ref)) {
    pops <- identify_cell_populations(centres_of(s, d$truth), MK, reference = r)
    expect_equal(pops$Population, unname(EXPECTED[unique(d$truth)]))
  }
})

test_that("a template is not used when the panel lacks one of its positive markers", {
  d <- make_pops()
  s <- scale(d$x)
  pops <- identify_cell_populations(centres_of(s, d$truth), MK)
  # No CD14 or MHCII in this panel: the marker-negative population matched
  # "Monocytes" / "B cells" on their negative markers alone before.
  expect_false(any(pops$Population %in% c("Monocytes", "B cells")))
})

test_that("a population needs all of its positive markers", {
  d <- make_pops()
  s <- scale(d$x)
  pops <- identify_cell_populations(centres_of(s, d$truth), MK)
  # The B and negative populations are CD3-: no T-cell label at any confidence.
  expect_false(any(grepl("T cells", pops$Population[unique(d$truth) %in% c("B", "Neg")])))
})

test_that("T-cell labels survive a CD3+ gate when scored against all live events", {
  d <- make_pops()
  keep <- d$truth %in% c("CD4 T", "CD8 T")
  gated <- d$x[keep, ]
  s <- scale(gated)                       # the analysis scales the gated events
  centres <- centres_of(s, d$truth[keep])

  ref <- scaleReference(populationReference(d$x), s)
  pops <- identify_cell_populations(centres, MK, reference = ref)
  expect_equal(pops$Population, c("CD4+ T cells", "CD8+ T cells"))
  expect_equal(pops$Confidence, c(100, 100))

  # Scored only against each other, both CD3+ populations are near the mean
  # of CD3, so neither counts as CD3-positive.
  alone <- identify_cell_populations(centres, MK)
  expect_false(identical(alone$Population, pops$Population))
})

test_that("preprocessFlowData() gives the reference in the units of scaled_data", {
  skip_if_not_installed("flowCore")
  ff <- flowCore::read.FCS(test_path("test_PBMC_10k_v2.fcs"), transformation = FALSE,
                           truncate_max_range = FALSE)
  pp <- preprocessFlowData(ff, list(markers = MK, transform = TRUE, cofactor = 150,
                                    n_events = 2000, perform_qc = FALSE,
                                    perform_compensation = FALSE, scale_data = TRUE,
                                    seed = 1))
  ref <- pp$population_reference
  expect_named(ref$mean, MK)
  # No gate: the reference population is the analysed one, so on the scaled
  # data its mean is ~0 and its SD ~1 (the sample differs slightly).
  expect_true(all(abs(ref$mean) < 0.1))
  expect_true(all(abs(ref$sd - 1) < 0.1))
})

test_that("channel numbers never decide a label; the file's descriptions do", {
  # A panel where FL5-A is not CD3 and FL11-A is not MHCII (both were once
  # hard-coded): NK cells came out as "Total T cells".
  d <- make_pops()
  s <- scale(d$x)
  fl <- c("FL1-A", "FL2-A", "FL5-A", "FL11-A")
  colnames(s) <- fl
  centres <- centres_of(s, d$truth)
  with_desc <- identify_cell_populations(centres, fl, descriptions = c("CD3", "CD4", "CD8", "CD19"))
  expect_equal(setNames(with_desc$Population, rownames(centres)), EXPECTED[rownames(centres)])
  without <- identify_cell_populations(centres, fl, descriptions = rep("", 4))
  expect_true(all(without$Population == "Unknown"))
})

test_that("MHC-II+ myeloid cells are not called B cells", {
  # Tumour-like clusters, as z-scores: MHC-II+ macrophages, CD11b+ cells with
  # background CD19, B cells, and MHC-II+ CD11c+ dendritic cells.
  z <- rbind(macrophage = c(-0.5, -0.1, 1.5, 0.8, 0.2),
             dim_cd19   = c(-0.5,  1.1, 1.3, 0.8, 0.0),
             b_cell     = c(-0.5,  3.5, 1.0, -1.1, -0.6),
             dendritic  = c(-0.5, -0.2, 3.0, -0.2, 1.7))
  colnames(z) <- c("CD3", "CD19", "MHC-II", "CD11b", "CD11c")
  ref <- list(mean = setNames(rep(0, 5), colnames(z)), sd = setNames(rep(1, 5), colnames(z)))
  label <- function(markers) {
    identify_cell_populations(z[, markers], markers, reference = ref)$Population
  }

  # With CD19 measured it decides, and CD11b rules out the background signal
  expect_equal(label(colnames(z)), c("Unknown", "Unknown", "B cells (CD19+)", "Unknown"))
  # Without CD19, MHC-II stands in, except on cells with a myeloid marker
  expect_equal(label(c("CD3", "MHC-II", "CD11b", "CD11c")),
               c("Unknown", "Unknown", "B cells", "Unknown"))
  # Neither CD19 nor a myeloid marker: MHC-II alone still decides
  expect_equal(label(c("CD3", "MHC-II")), rep("B cells", 4))
})

test_that("CD8 decides the CD8+ T cell label when it is measured", {
  # z-scores; MHC-II low, which used to make "Total T cells" win
  z <- rbind(cd4 = c(1.8, 1.9, -0.4, -0.6), cd8 = c(1.7, -0.3, 2.5, -0.6),
             double_negative = c(1.8, -0.6, -0.4, -0.6))
  colnames(z) <- c("CD3", "CD4", "CD8", "MHC-II")
  ref <- list(mean = setNames(rep(0, 4), colnames(z)), sd = setNames(rep(1, 4), colnames(z)))
  label <- function(markers) {
    identify_cell_populations(z[, markers], markers, reference = ref)$Population
  }
  expect_equal(label(colnames(z)), c("CD4+ T cells", "CD8+ T cells", "Total T cells"))
  # Without CD8 in the panel, CD4-negative T cells still stand in for it
  expect_equal(label(c("CD3", "CD4"))[c(1, 3)], c("CD4+ T cells", "CD8+ T cells"))
})

test_that("canonicalMarker() reads marker names out of channel labels", {
  labels <- c("CD3 FITC FITC-A" = "CD3", "FL11-A - MHC II AF647 APC-A" = "MHCII",
              "FL7-A - BCl6 PE PE-A" = "BCL6", "FL12-A - Foxp3 A700 APC-A700-A" = "FOXP3",
              "CD45RA-PE-Cy7" = "CD45RA", "CCR7-APC-H7" = "CCR7", "CD8a" = "CD8",
              "CD11b : SparkYG-593 - Area" = "CD11B", "CD11c-PE" = "CD11C",
              "LD-BV510" = "LIVEDEAD", "Live Dead BV570" = "LIVEDEAD",
              "CD45" = "CD45", "CD38" = "CD38", "CD14/CD19 dump" = "CD14/CD19 DUMP",
              "FL5-A" = "FL5-A")
  for (l in names(labels)) expect_equal(canonicalMarker(l), labels[[l]], info = l)
})
