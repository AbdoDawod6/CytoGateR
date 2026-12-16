# Installs the R packages CytoGateR needs (listed in dependencies.R).
# Run once from the CytoGateR folder:
#   Rscript install_packages.R          # the app's packages
#   Rscript install_packages.R --tests  # also the packages the tests need
# Packages that are already installed are left as they are.

source("dependencies.R")

with_tests <- "--tests" %in% commandArgs(trailingOnly = TRUE)
repos <- c(CRAN = "https://cloud.r-project.org")

missing_of <- cytogater_missing

cran <- missing_of(c(cytogater_packages$cran, if (with_tests) cytogater_packages$test))
if (length(cran)) {
  message("Installing from CRAN: ", paste(cran, collapse = ", "))
  install.packages(cran, repos = repos)
}

bioc <- missing_of(cytogater_packages$bioc)
if (length(bioc)) {
  if (!requireNamespace("BiocManager", quietly = TRUE)) install.packages("BiocManager", repos = repos)
  message("Installing from Bioconductor: ", paste(bioc, collapse = ", "))
  BiocManager::install(bioc, update = FALSE, ask = FALSE)
}

github <- cytogater_packages$github[missing_of(names(cytogater_packages$github))]
if (length(github)) {
  if (!requireNamespace("remotes", quietly = TRUE)) install.packages("remotes", repos = repos)
  message("Installing from GitHub: ", paste(github, collapse = ", "))
  for (repo in github) remotes::install_github(repo, upgrade = "never")
}

still_missing <- cytogater_missing(c(cytogater_required(), if (with_tests) cytogater_packages$test))
if (length(still_missing)) {
  stop("These packages did not install: ", paste(still_missing, collapse = ", "),
       ". See the messages above.", call. = FALSE)
}
message("All CytoGateR packages are installed.")
