# R packages CytoGateR needs, by where they come from.
# Used by install_packages.R (installs what is missing), global.R (stops with a
# clear message if anything is missing) and tests/testthat/test-dependencies.R
# (fails if the code uses a package that is not listed here).

cytogater_packages <- list(
  cran = c(
    # Shiny and the interface
    "shiny", "shinydashboard", "shinyjs", "shinycssloaders", "shinythemes",
    "shinyWidgets", "DT", "htmltools",
    # Background jobs (clustering, dimensionality reduction, Bonsai)
    "future", "promises",
    # Data handling and files
    "data.table", "dplyr", "tidyr", "tibble", "reshape2", "readr", "openxlsx",
    "jsonlite", "rmarkdown",
    # Plots
    "ggplot2", "plotly", "gridExtra", "ggpointdensity", "scattermore", "scales",
    "viridis", "RColorBrewer",
    # Dimensionality reduction, clustering, nearest neighbours
    "Rtsne", "uwot", "cluster", "dbscan", "igraph", "FNN", "MASS"
  ),
  bioc = c(
    "flowCore", "flowWorkspace", "flowStats", "flowAI", "flowDensity",
    "flowClust", "openCyto", "ggcyto", "flowMatch", "FlowSOM"
  ),
  github = c(Rphenograph = "JinmiaoChenLab/Rphenograph"),
  # Only needed to run the tests (callr and ps run and measure the large-file
  # steps in a separate R process; later runs pending promises)
  test = c("testthat", "callr", "ps", "later")
)

# Names of the packages the app needs to run (not the test-only ones).
cytogater_required <- function() {
  with(cytogater_packages, c(cran, bioc, names(github)))
}

# Required packages that are not installed.
cytogater_missing <- function(pkgs = cytogater_required()) {
  pkgs[!nzchar(vapply(pkgs, function(p) system.file(package = p), character(1)))]
}
