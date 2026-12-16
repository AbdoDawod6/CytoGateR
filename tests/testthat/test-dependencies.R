# tests/testthat/test-dependencies.R
# dependencies.R is the one list of packages CytoGateR needs (install_packages.R
# installs it, global.R checks it). These tests keep it in step with the code.

source(file.path(cytogater_root(), "dependencies.R"), local = TRUE)

base_pkgs <- c("base", "stats", "utils", "methods", "grDevices", "graphics",
               "tools", "parallel", "grid", "splines", "tcltk", "compiler")

# Packages named in library(), require(), requireNamespace() or pkg::fun in
# the given files, ignoring comments.
packages_used_in <- function(files) {
  code <- unlist(lapply(files, function(f) sub("#.*$", "", readLines(f, warn = FALSE))))
  code <- code[!grepl("character.only", code, fixed = TRUE)]  # library(p, character.only = TRUE)
  called <- regmatches(code, gregexpr("\\b([A-Za-z][A-Za-z0-9.]*)(?=:::?)", code, perl = TRUE))
  loaded <- regmatches(code, gregexpr(
    "(?<=library\\(|require\\(|requireNamespace\\()\\s*['\"]?[A-Za-z][A-Za-z0-9.]*",
    code, perl = TRUE))
  pkgs <- gsub("[\\s'\"]", "", c(unlist(called), unlist(loaded)), perl = TRUE)
  setdiff(unique(pkgs), c(base_pkgs, "character.only"))
}

root <- cytogater_root()
app_files <- c(file.path(root, c("app.R", "global.R")),
               list.files(file.path(root, "R"), pattern = "\\.R$", recursive = TRUE,
                          full.names = TRUE))
test_files <- list.files(file.path(root, "tests"), pattern = "\\.R$", recursive = TRUE,
                         full.names = TRUE)

test_that("every package the app uses is in dependencies.R", {
  used <- packages_used_in(app_files)
  unlisted <- setdiff(used, cytogater_required())
  expect(length(unlisted) == 0,
         paste("Add to dependencies.R:", paste(unlisted, collapse = ", ")))
})

test_that("every package the tests use is in dependencies.R", {
  listed <- c(cytogater_required(), cytogater_packages$test)
  unlisted <- setdiff(packages_used_in(test_files), listed)
  expect(length(unlisted) == 0,
         paste("Add to dependencies.R:", paste(unlisted, collapse = ", ")))
})

test_that("dependencies.R lists no package the app no longer uses", {
  unused <- setdiff(cytogater_required(), packages_used_in(app_files))
  expect(length(unused) == 0,
         paste("Remove from dependencies.R:", paste(unused, collapse = ", ")))
})

test_that("each package is listed once, and every listed package is installed", {
  all_listed <- c(cytogater_required(), cytogater_packages$test)
  expect_equal(anyDuplicated(all_listed), 0)
  expect_equal(cytogater_missing(all_listed), character(0))
})
