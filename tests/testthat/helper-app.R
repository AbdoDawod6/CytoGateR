# tests/testthat/helper-app.R
# Loads CytoGateR the way app.R does (global.R: every package, every file in
# R/utils and R/modules), once per R process, so each test file sees the same
# app code whatever order the files run in, alone or in the full suite.
#
# Async work: global.R starts two background R workers. Tests switch to the
# sequential plan, so future_promise() runs in this process and testServer()
# can resolve it (see run_promises()).

cytogater_root <- function() {
  for (p in c(".", "..", file.path("..", ".."))) {
    if (file.exists(file.path(p, "global.R")) && dir.exists(file.path(p, "R", "modules"))) {
      return(normalizePath(p, winslash = "/"))
    }
  }
  stop("Could not find the CytoGateR root (global.R). ",
       "Run tests with the project root as the working directory.")
}

load_cytogater <- function() {
  if (isTRUE(getOption("cytogater.tests.loaded"))) return(invisible(TRUE))
  old <- setwd(cytogater_root())
  on.exit(setwd(old), add = TRUE)
  suppressPackageStartupMessages(suppressWarnings(
    source("global.R", local = globalenv())
  ))
  future::plan(future::sequential)
  options(cytogater.tests.loaded = TRUE)
  invisible(TRUE)
}

load_cytogater()

# Run pending promise callbacks (future_promise then()/catch()) until none are
# left or `timeout` seconds pass. Call inside testServer() after an action
# that starts async work, then session$flushReact() to update outputs.
run_promises <- function(session = NULL, timeout = 120) {
  t0 <- Sys.time()
  repeat {
    later::run_now(0.05)
    if (!is.null(session)) session$flushReact()
    if (later::loop_empty()) break
    if (as.numeric(difftime(Sys.time(), t0, units = "secs")) > timeout) {
      stop("Async work did not finish within ", timeout, " s")
    }
  }
  invisible(TRUE)
}

# Shared state the app's server creates before calling the modules.
make_app_state <- function() {
  shiny::reactiveValues(plot_settings = list(width = 800, height = 600, font_size = 16,
                                             point_size = 2, color_palette = "viridis"))
}

# A fileInput value as Shiny delivers it.
file_input <- function(paths, names = basename(paths)) {
  data.frame(name = names, size = file.size(paths), type = "",
             datapath = normalizePath(paths, winslash = "/"), stringsAsFactors = FALSE)
}
