# tests/testthat/test-security.R
# Files and text that come from a visitor's browser must stay data: they never
# choose what the server reads, and never reach the page as HTML.
library(testthat)
library(shiny)

test_that("loadFlowData() treats its path as a file name only", {
  marker <- tempfile("ran_")
  for (name in c("x.csv", "x.tsv")) {
    expect_error(suppressWarnings(loadFlowData(paste("echo ran >", marker), name)))
    expect_false(file.exists(marker), info = name)
    expect_error(suppressWarnings(loadFlowData("a,b\n1,2\n", name)), info = name)
  }
  csv <- tempfile("two words ", fileext = ".csv")   # spaces in a real path still work
  write.csv(data.frame(a = 1:3, b = 4:6), csv, row.names = FALSE)
  expect_equal(nrow(loadFlowData(csv, "two words.csv")$data), 3)
})

test_that("no fread() call takes an unnamed input", {
  files <- list.files(file.path(cytogater_root(), "R"), "\\.R$", recursive = TRUE, full.names = TRUE)
  code <- unlist(lapply(files, function(f) sub("#.*", "", readLines(f, warn = FALSE))))
  calls <- grep("\\bfread\\(", code, value = TRUE)
  expect_gt(length(calls), 0)
  expect_equal(calls[!grepl("fread\\(file = ", calls)], character(0))
})

test_that("applySampleGroups() sets groups by file name and nothing else", {
  samples <- list(
    sample_1 = list(id = "sample_1", name = "a.fcs", path = "/up/a", group = "Unknown"),
    sample_2 = list(id = "sample_2", name = "b.fcs", path = "/up/b", group = "Control"),
    sample_3 = list(id = "sample_3", name = "a.fcs", path = "/up/c", group = "Unknown"))
  config <- data.frame(name = c("a.fcs", "zzz.fcs", "a.fcs"), path = "/etc/passwd",
                       group = c("Control", "Control", "Treated"))
  out <- applySampleGroups(samples, config)
  expect_equal(out$n_matched, 2)
  expect_equal(unname(sapply(out$samples, `[[`, "group")), c("Control", "Control", "Treated"))
  expect_equal(unname(sapply(out$samples, `[[`, "path")), c("/up/a", "/up/b", "/up/c"))

  odd <- applySampleGroups(samples[2], data.frame(name = "b.fcs", group = "<b>x</b>"))
  expect_equal(odd$samples$sample_2$group, "Unknown")
  expect_equal(applySampleGroups(list(), config)$n_matched, 0)
})

test_that("Analysis: a loaded configuration cannot add samples or paths", {
  dir <- tempfile("cfg"); dir.create(dir)
  sample <- file.path(dir, "donor.csv")
  write.csv(data.frame(a = 1:5, b = 1:5), sample, row.names = FALSE)
  config <- file.path(dir, "config.csv")
  write.csv(data.frame(id = "sample_1", name = c("donor.csv", "other.csv"),
                       path = "/etc/passwd", group = "Treated"), config, row.names = FALSE)
  testServer(batchAnalysisModuleServer, args = list(app_state = make_app_state()), {
    session$setInputs(uploadSampleConfig = file_input(config))
    expect_length(batchSamples(), 0)          # nothing uploaded, nothing added

    session$setInputs(batchFile = file_input(sample))
    before <- batchSamples()$sample_1$path
    session$setInputs(group_sample_1 = "Unknown")   # the group menu, as the browser sends it
    session$setInputs(uploadSampleConfig = file_input(config))
    expect_length(batchSamples(), 1)
    expect_equal(batchSamples()$sample_1$group, "Treated")
    expect_equal(batchSamples()$sample_1$path, before)
    session$setInputs(group_sample_1 = "Control")   # the menu still works afterwards
    expect_equal(batchSamples()$sample_1$group, "Control")

    saved <- read.csv(output$downloadSampleConfig)
    expect_equal(names(saved), c("id", "name", "group"))   # no server paths
    expect_equal(applySampleGroups(batchSamples(), saved)$n_matched, 1)
  })
})

EVIL <- "<img src=x onerror=alert(1)>"

test_that("QC summary escapes gate names but keeps its status badges", {
  tbl <- buildQCSummaryTable(
    qc_metrics = list(initial_count = 10, removed_count = 0, final_count = 10), qc_status = "Pass",
    gating = list(applied = TRUE, population = EVIL, initial_count = 10, final_count = 5))
  shown <- qcSummaryDatatable(tbl)$x$data
  expect_false(any(grepl("<img", unlist(shown), fixed = TRUE)))
  expect_true(any(grepl("&lt;img", shown$Metric, fixed = TRUE)))
  expect_true(any(grepl("<span", shown$Status, fixed = TRUE)))
})

test_that("Gating hierarchy shows population names as text", {
  testServer(gatingModuleServer,
             args = list(app_state = make_app_state(),
                         raw_data_results = list(processed_data = function() NULL)), {
    session$setInputs(data_source = "new")
    session$setInputs(fcs_files = file_input(test_path("test_PBMC_10k_v2.fcs")))
    gs <- values$current_gs
    gate <- flowCore::rectangleGate(filterId = "g", list("CD3-FITC" = c(-Inf, Inf)))
    flowWorkspace::gs_pop_add(gs, gate, parent = "root", name = EVIL)
    flowWorkspace::recompute(gs)
    session$setInputs(sample_select = flowWorkspace::sampleNames(gs)[1])
    html <- as.character(output$hierarchy_tree$html)
    expect_match(html, "&lt;img", fixed = TRUE)
    expect_no_match(html, "<img", fixed = TRUE)
  })
})
