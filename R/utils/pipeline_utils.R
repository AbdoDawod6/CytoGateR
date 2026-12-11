# R/utils/pipeline_utils.R
# The analysis steps that run before clustering, in the order of CytoGateR's
# architecture:
#   01 Data upload & QC (flowAI)            performQC()            qc_utils.R
#   02 Spillover compensation               resolveSpillover() + applyCompensation()
#   03 Preprocessing: event filtering        applyLiveDeadFilter()
#      (live/dead), transformation          transformData()        preprocessing.R
#      (normalisation: batch only)          applyGaussNorm()       normalization.R
#   04 Gating: population to analyse        applyGateTree()
#   05 Analysis (DR, clustering, Bonsai)    on the sampled, scaled events
# preprocessFlowData() runs 01-04 and prepares the analysis input; the
# helpers here are steps 02-04.

# Channel names of a flowFrame, matrix or data frame. Namespaced, because in an
# async worker flowCore may be loaded but not attached, and base colnames()
# then returns NULL for a flowFrame.
channelNames <- function(x) {
  if (inherits(x, "flowFrame")) flowCore::colnames(x) else colnames(x)
}

# ---- 02 Compensation ---------------------------------------------------------

# Which spillover matrix to apply: the one built or loaded in the Compensation
# tab, else the one the instrument stored in the FCS file ($SPILL, SPILL or
# $SPILLOVER), else none. Only matrices whose channels are all in the data are
# used.
#' @param flow_data a flowFrame (anything else: no compensation)
#' @param tab_matrix the Compensation tab's matrix, or NULL
#' @return list(matrix = <matrix or NULL>, source = "compensation tab" |
#'   "file ($SPILL)" | "none", message)
resolveSpillover <- function(flow_data, tab_matrix = NULL) {
  none <- function(msg) list(matrix = NULL, source = "none", message = msg)
  if (!inherits(flow_data, "flowFrame")) {
    return(none("Compensation applies to FCS files only"))
  }
  channels <- channelNames(flow_data)
  fits <- function(m) {
    !is.null(m) && is.matrix(m) && nrow(m) > 0 && all(colnames(m) %in% channels)
  }
  if (!is.null(tab_matrix)) {
    m <- as.matrix(tab_matrix)
    if (fits(m)) {
      return(list(matrix = m, source = "compensation tab",
                  message = sprintf("Compensated with the Compensation tab's matrix (%d channels)", ncol(m))))
    }
    warning("The Compensation tab's matrix does not match this file's channels; ",
            "using the file's own spillover matrix if it has one")
  }
  kw <- flowCore::keyword(flow_data)
  for (key in c("$SPILLOVER", "SPILL", "$SPILL", "SPILLOVER")) {
    m <- kw[[key]]
    if (fits(m)) {
      return(list(matrix = m, source = "file ($SPILL)",
                  message = sprintf("Compensated with the file's spillover matrix (%s, %d channels)",
                                    key, ncol(m))))
    }
  }
  none("No spillover matrix: neither the Compensation tab nor the file provides one")
}

# ---- 03 Preprocessing: live/dead event filter --------------------------------

# Keeps events at or below the threshold of a viability dye (dead cells take up
# more dye). Applied to compensated, untransformed values, as shown in the
# Data Upload tab's live/dead histogram.
#' @return list(data, metrics = list(applied, channel, threshold,
#'   initial_count, final_count, removed_pct, message))
applyLiveDeadFilter <- function(flow_data, channel = NULL, threshold = NULL) {
  n0 <- nrow(flow_data)
  skip <- function(msg) {
    list(data = flow_data, metrics = list(applied = FALSE, channel = channel, threshold = threshold,
                                          initial_count = n0, final_count = n0, removed = 0L, removed_pct = 0,
                                          message = msg))
  }
  if (is.null(channel) || !nzchar(channel) || identical(channel, "None") || is.null(threshold)) {
    return(skip("No live/dead marker selected"))
  }
  values <- if (inherits(flow_data, "flowFrame")) {
    if (!channel %in% channelNames(flow_data)) return(skip(paste("Live/dead marker", channel, "not in the data")))
    flowCore::exprs(flow_data)[, channel]
  } else {
    if (!channel %in% channelNames(flow_data)) return(skip(paste("Live/dead marker", channel, "not in the data")))
    flow_data[[channel]]
  }
  keep <- !is.na(values) & values <= threshold
  if (!any(keep)) {
    stop(sprintf("The live/dead filter (%s <= %s) removed every event; check the threshold.",
                 channel, format(threshold)))
  }
  kept <- if (data.table::is.data.table(flow_data)) flow_data[which(keep)] else
    flow_data[which(keep), , drop = FALSE]
  n1 <- sum(keep)
  list(data = kept,
       metrics = list(applied = TRUE, channel = channel, threshold = threshold,
                      initial_count = n0, final_count = n1, removed = n0 - n1, removed_pct = 1 - n1 / n0,
                      message = sprintf("Live/dead: kept %s of %s events (%s <= %s)",
                                        format(n1, big.mark = ","), format(n0, big.mark = ","),
                                        channel, format(threshold))))
}

# ---- 04 Gating -----------------------------------------------------------------

# The Interactive Gating tab draws gates on a GatingSet whose fluorescence
# channels carry flowJo's biexponential transform (scatter, Width and Height
# stay linear). Gates are in those coordinates, so the analysis must use the
# same transform to apply them. Both use this function.
gatingTransformChannels <- function(channels) {
  channels[!grepl("FSC|SSC|Width|Height", channels, ignore.case = TRUE)]
}

applyGatingTransform <- function(gs) {
  # Namespaced: in an async worker flowWorkspace may be loaded but not
  # attached, and plain colnames()/transform() then silently do nothing.
  fluor <- gatingTransformChannels(flowWorkspace::colnames(gs))
  if (length(fluor) == 0) return(gs)
  trans <- lapply(fluor, function(ch) flowWorkspace::flowjo_biexp_trans())
  names(trans) <- fluor
  flowWorkspace::transform(gs, flowWorkspace::transformerList(fluor, trans))
}

# The gate tree of a GatingHierarchy as plain R objects (flowCore gates), so it
# can be sent to an analysis worker and applied to other events or samples.
#' @param gh a GatingHierarchy (or a GatingSet: its first sample)
#' @return NULL when there are no gates, else list(nodes = data.frame(path,
#'   parent, name, negated) in parent-before-child order, gates = named list
#'   of gates by path)
extractGateTree <- function(gh) {
  if (is.null(gh)) return(NULL)
  if (methods::is(gh, "GatingSet")) gh <- gh[[1]]
  paths <- flowWorkspace::gh_get_pop_paths(gh, path = "full")
  paths <- setdiff(paths, "root")
  if (length(paths) == 0) return(NULL)
  gates <- list()
  nodes <- data.frame(path = character(), parent = character(), name = character(),
                      negated = logical(), stringsAsFactors = FALSE)
  for (p in paths) {
    gate <- flowWorkspace::gh_pop_get_gate(gh, p)
    if (methods::is(gate, "booleanFilter")) {
      stop("Boolean gates cannot be applied to the analysis yet (population ", p, ")")
    }
    gates[[p]] <- gate
    nodes[nrow(nodes) + 1, ] <- list(
      p, flowWorkspace::gh_pop_get_parent(gh, p, path = "full"), basename(p),
      isTRUE(flowWorkspace::gh_pop_is_negated(gh, p)))
  }
  list(nodes = nodes, gates = gates)
}

# Applies a gate tree (extractGateTree()) to events and keeps the chosen
# population: the same GatingSet, transform and gates as the Interactive Gating
# tab, rebuilt on these events.
#' @param flow_data flowFrame after QC, compensation and live/dead filtering
#' @param gate_tree from extractGateTree(), or NULL
#' @param population full path of the population to keep; NULL/"root" = all
#' @return list(data = flowFrame, indices = rows kept, metrics)
applyGateTree <- function(flow_data, gate_tree = NULL, population = NULL) {
  n0 <- nrow(flow_data)
  if (is.null(population) || population %in% c("", "root", "/")) {
    return(list(data = flow_data, indices = seq_len(n0),
                metrics = list(applied = FALSE, population = "All events", initial_count = n0,
                               final_count = n0, removed_pct = 0,
                               message = "No gate: all events analysed")))
  }
  if (!inherits(flow_data, "flowFrame")) stop("Gates can only be applied to FCS data")
  if (is.null(gate_tree) || !population %in% gate_tree$nodes$path) {
    stop("Population '", population, "' is not in the Interactive Gating tab's gate tree. ",
         "Choose a population that exists there, or 'All events'.")
  }
  # Only the gates on the way from root to the population are needed.
  needed <- character(0)
  p <- population
  while (!p %in% c("root", "")) {
    needed <- c(p, needed)
    p <- gate_tree$nodes$parent[gate_tree$nodes$path == p]
  }
  ff <- flow_data
  flowCore::identifier(ff) <- "analysis"
  gs <- flowWorkspace::GatingSet(flowCore::flowSet(ff))
  gs <- applyGatingTransform(gs)
  for (path in needed) {
    node <- gate_tree$nodes[gate_tree$nodes$path == path, ]
    flowWorkspace::gs_pop_add(gs, gate_tree$gates[[path]], parent = node$parent,
                              name = node$name, negated = node$negated)
  }
  flowWorkspace::recompute(gs)
  keep <- which(flowWorkspace::gh_pop_get_indices(gs[[1]], population))
  if (length(keep) == 0) {
    stop("The gate '", population, "' contains no events in this sample.")
  }
  list(data = flow_data[keep, ], indices = keep,
       metrics = list(applied = TRUE, population = population, initial_count = n0,
                      final_count = length(keep), removed_pct = 1 - length(keep) / n0,
                      message = sprintf("Gate %s: kept %s of %s events", population,
                                        format(length(keep), big.mark = ","),
                                        format(n0, big.mark = ","))))
}
