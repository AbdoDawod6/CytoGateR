# Preprocessing utility functions for Flow Cytometry Analysis

# Spillover compensation functions
computeSpilloverMatrix <- function(control_files, marker_assignments, unstained_file_path, unstained_file_name) {
  # control_files: named list of file paths
  # marker_assignments: named vector mapping file names to marker names
  # unstained_file_path: path to unstained control file
  # unstained_file_name: name of unstained control file
  
  tryCatch({
    # Load control files
    control_flowframes <- list()
    
    for (file_name in names(control_files)) {
      file_path <- control_files[[file_name]]
      if (file_name %in% names(marker_assignments)) {
        marker_name <- marker_assignments[[file_name]]
        control_flowframes[[marker_name]] <- read.FCS(file_path, transformation = FALSE)
      }
    }
    
    # Load unstained control
    unstained_flowframe <- read.FCS(unstained_file_path, transformation = FALSE)
    control_flowframes[["unstained"]] <- unstained_flowframe
    
    # Create flowSet from control files
    if (length(control_flowframes) < 3) {  # At least 2 stains + 1 unstained
      stop("At least 2 single-stain controls plus 1 unstained control are required for spillover computation")
    }
    
    # Convert to flowSet
    control_set <- flowSet(control_flowframes)
    
    # Compute spillover matrix using flowStats
    spillover_matrix <- spillover(control_set, 
                                unstained = "unstained",  # Use the unstained control
                                patt = ".*",              # Pattern to match all markers
                                method = "median") 
    
    return(list(
      spillover_matrix = spillover_matrix,
      control_files = names(control_flowframes),
      success = TRUE,
      message = paste("Spillover matrix computed successfully using", length(control_flowframes) - 1, "single-stain controls and 1 unstained control")
    ))
    
  }, error = function(e) {
    return(list(
      spillover_matrix = NULL,
      success = FALSE,
      message = paste("Error computing spillover matrix:", e$message)
    ))
  })
}

# Function to apply compensation to flow data
applyCompensation <- function(flow_data, spillover_matrix) {
  if (is.null(spillover_matrix)) {
    return(list(
      data = flow_data,
      compensated = FALSE,
      message = "No spillover matrix provided"
    ))
  }
  
  tryCatch({
    # Create compensation object
    comp_obj <- compensation(spillover_matrix)
    
    # Apply compensation
    compensated_data <- compensate(flow_data, comp_obj)
    
    return(list(
      data = compensated_data,
      compensated = TRUE,
      message = "Compensation applied successfully"
    ))
    
  }, error = function(e) {
    return(list(
      data = flow_data,
      compensated = FALSE,
      message = paste("Error applying compensation:", e$message)
    ))
  })
}

# Function to validate spillover matrix
validateSpilloverMatrix <- function(spillover_matrix, flow_data_channels) {
  if (is.null(spillover_matrix)) {
    return(list(valid = FALSE, message = "No spillover matrix provided"))
  }
  
  # Check if matrix is square
  if (nrow(spillover_matrix) != ncol(spillover_matrix)) {
    return(list(valid = FALSE, message = "Spillover matrix must be square"))
  }
  
  # Check if diagonal elements are close to 1
  diag_elements <- diag(spillover_matrix)
  if (any(abs(diag_elements - 1) > 0.1)) {
    return(list(valid = FALSE, message = "Diagonal elements should be close to 1"))
  }
  
  # Check if channel names match
  matrix_channels <- colnames(spillover_matrix)
  matching_channels <- intersect(matrix_channels, flow_data_channels)
  
  if (length(matching_channels) < 2) {
    return(list(valid = FALSE, message = "Not enough matching channels between matrix and data"))
  }
  
  return(list(
    valid = TRUE, 
    message = paste("Matrix valid for", length(matching_channels), "channels"),
    matching_channels = matching_channels
  ))
}

# Data loading function. fread() gets the path as file=: its first argument also
# accepts things that are not files.
loadFlowData <- function(file_path, file_name) {
  ext <- tools::file_ext(file_name)
  
  # Load data based on file extension
  data <- switch(ext,
                 "fcs" = read.FCS(file_path, transformation = FALSE),
                 "csv" = fread(file = file_path),
                 "tsv" = fread(file = file_path, sep = "\t"),
                 stop("Unsupported file format")
  )
  
  return(list(
    data = data,
    file_name = file_name,
    ext = ext
  ))
}

# Quality control function
# MOVED: performQC() now lives in R/utils/qc_utils.R.
# It was relocated as part of Framework §2.2 so that QC status, per-sample
# metrics and the flowAI anomaly report share one contract, and so that the
# silent fallbacks required by §6.4 could be removed in one place.

# Gating function to remove debris and dead cells
performGating <- function(flow_data, gates = list()) {
  # Default gates
  default_gates <- list(
    debris_gate = c("FSC-A", "SSC-A"),
    live_dead_gate = NULL,
    live_dead_threshold = 1000
  )
  
  # Merge with user-provided gates
  gates <- modifyList(default_gates, gates)
  
  # Apply gating only for FCS files
  if (inherits(flow_data, "flowFrame")) {
    # Track cell counts
    initial_count <- nrow(flow_data)
    gated_data <- flow_data
    
    # Apply debris gate if parameters exist
    if (!is.null(gates$debris_gate) && 
        all(gates$debris_gate %in% colnames(flow_data@exprs))) {
      
      # Create a debris gate using flowDensity
      tryCatch({
        # Get FSC and SSC parameters
        fsc_param <- gates$debris_gate[1]
        ssc_param <- gates$debris_gate[2]
        
        # Create proper gate structure for debris
        gate_ranges <- list(
          c(100, Inf),  # FSC range
          c(50, Inf)    # SSC range
        )
        names(gate_ranges) <- c(fsc_param, ssc_param)
        
        debris_gate <- rectangleGate(
          gate_ranges,
          filterId = "Debris"
        )
        
        # Apply gate
        gated_data <- Subset(gated_data, debris_gate)
      }, error = function(e) {
        warning("Debris gating failed: ", e$message)
      })
    }
    
    # Apply live/dead gate if parameter exists
    if (!is.null(gates$live_dead_gate) && 
        gates$live_dead_gate %in% colnames(flow_data@exprs)) {
      
      tryCatch({
        # Create a threshold gate for live cells (lower viability dye)
        # Create gate with proper syntax 
        gate_ranges <- list(c(-Inf, gates$live_dead_threshold))  # Threshold value, adjust as needed
        names(gate_ranges) <- gates$live_dead_gate
        
        live_gate <- rectangleGate(
          gate_ranges,
          filterId = "Live"
        )
        
        # Apply gate
        gated_data <- Subset(gated_data, live_gate)
      }, error = function(e) {
        warning("Live/dead gating failed: ", e$message)
      })
    }
    
    # Calculate gating results
    final_count <- nrow(gated_data)
    removed_pct <- 1 - (final_count / initial_count)
    
    return(list(
      data = gated_data,
      metrics = list(
        initial_count = initial_count,
        final_count = final_count,
        removed_pct = removed_pct
      )
    ))
  } else {
    # For non-FCS data, return as is
    return(list(
      data = flow_data, 
      metrics = list(
        initial_count = nrow(flow_data),
        final_count = nrow(flow_data),
        removed_pct = 0,
        message = "Gating not applicable for non-FCS files"
      )
    ))
  }
}

# Transform data function
transformData <- function(flow_data, markers, transform = TRUE, cofactor = 5) {
  # Extract expression data
  if (inherits(flow_data, "flowFrame")) {
    exprs_data <- exprs(flow_data)[, markers, drop = FALSE]
  } else {
    # CSV/TSV input arrives as a data.table (fread), which does not take
    # data.frame-style [, cols, drop] column selection.
    missing <- setdiff(markers, colnames(flow_data))
    if (length(missing)) stop("Markers not found in the data: ", paste(missing, collapse = ", "))
    exprs_data <- as.matrix(as.data.frame(flow_data)[, markers, drop = FALSE])
  }
  
  # Apply transformation if requested
  if (transform) {
    transformed_data <- apply(exprs_data, 2, asinhTransform, cofactor = cofactor)
  } else {
    transformed_data <- exprs_data
  }
  
  return(transformed_data)
}

# Down-sampling function
sampleCells <- function(data, n_events, seed = 123) {
  set.seed(seed)
  n_rows <- nrow(data)
  
  if (n_rows <= n_events) {
    return(list(
      data = data,
      indices = 1:n_rows
    ))
  }
  
  # Sample indices
  sampled_indices <- sample(n_rows, n_events)
  sampled_data <- data[sampled_indices, ]
  
  return(list(
    data = sampled_data,
    indices = sampled_indices
  ))
}

# Arcsinh transformation function
asinhTransform <- function(x, cofactor = 5) {
  asinh(x / cofactor)
}

# Main preprocessing pipeline: steps 01-04 of CytoGateR's architecture, in
# order, then the analysis input (step 05 runs on $scaled_data):
#   01 QC (flowAI)            on the events as read from the file
#   02 Compensation           Compensation tab's matrix, else the file's $SPILL
#   03 Preprocessing          live/dead event filter, arcsinh transformation
#   04 Gating                 keep the chosen population of the gate tree
#   -> sample n_events of the gated events and scale them for analysis
# Cross-sample normalisation (batch) runs on the sampled events before scaling;
# see batch_analysis_module.R.
#' @param preprocessing_params list:
#'   markers             channels to analyse (required)
#'   perform_qc, qc_settings
#'   perform_compensation TRUE: apply resolveSpillover(); FALSE: never
#'   spillover_matrix    the Compensation tab's matrix (NULL: none built)
#'   livedead            list(channel, threshold); NULL or channel "None": off
#'   gate_tree, population  from extractGateTree(); NULL/"root": all events
#'   transform, cofactor, n_events, scale_data, seed
preprocessFlowData <- function(input_data, preprocessing_params = list()) {
  default_params <- list(
    markers = NULL,  # Must be provided
    transform = TRUE,
    cofactor = 5,
    n_events = 5000,
    perform_qc = TRUE,
    perform_gating = TRUE,   # step 04; with no gate tree every event is kept
    perform_compensation = TRUE,
    spillover_matrix = NULL,
    livedead = NULL,
    gate_tree = NULL,
    population = NULL,
    scale_data = TRUE,
    qc_settings = list(),
    seed = 123
  )
  params <- modifyList(default_params, preprocessing_params)
  if (is.null(params$markers)) {
    stop("Markers must be provided for preprocessing")
  }

  results <- list(raw_data = input_data, metrics = list(),
                  steps = character(0))  # the steps in the order they ran

  # ---- 01 Quality control ----------------------------------------------------
  if (params$perform_qc) {
    qc_result <- performQC(input_data, params$qc_settings)
    # §6.4 No Silent Fallbacks: if QC could not be applied, stop the pipeline
    # (the promise rejection handler shows the error in the UI).
    if (identical(qc_result$status, QC_STATUS$ERROR) || is.null(qc_result$data)) {
      stop(qcError(qc_result$error %||% "Quality control failed for this sample.",
                   qc_result$metrics))
    }
    results$qc_data <- qc_result$data
    results$metrics$qc <- qc_result$metrics
    results$metrics$qc$status <- qc_result$status
    qc_result <- NULL
  } else {
    results$qc_data <- input_data
  }
  results$steps <- c(results$steps, "qc")

  # ---- 02 Spillover compensation ---------------------------------------------
  spill <- if (isTRUE(params$perform_compensation)) {
    resolveSpillover(results$qc_data, params$spillover_matrix)
  } else {
    list(matrix = NULL, source = "none", message = "Compensation turned off")
  }
  if (!is.null(spill$matrix)) {
    comp <- applyCompensation(results$qc_data, spill$matrix)
    if (!isTRUE(comp$compensated)) {
      stop("Compensation failed: ", comp$message %||% "unknown error")
    }
    results$compensated_data <- comp$data
    comp <- NULL
  } else {
    results$compensated_data <- results$qc_data
  }
  results$compensation_matrix <- spill$matrix
  results$metrics$compensation <- list(applied = !is.null(spill$matrix), source = spill$source,
                                       message = spill$message)
  results$steps <- c(results$steps, "compensation")

  # ---- 03 Preprocessing: event filtering and transformation ------------------
  ld <- applyLiveDeadFilter(results$compensated_data, params$livedead$channel,
                            params$livedead$threshold)
  results$pregate_data <- ld$data       # what the Interactive Gating tab gates
  results$metrics$livedead <- ld$metrics
  ld <- NULL
  transformed_all <- transformData(results$pregate_data, params$markers,
                                   params$transform, params$cofactor)
  results$steps <- c(results$steps, "livedead", "transform")

  # ---- 04 Gating ---------------------------------------------------------------
  gate <- if (isTRUE(params$perform_gating)) {
    applyGateTree(results$pregate_data, params$gate_tree, params$population)
  } else {
    applyGateTree(results$pregate_data, NULL, NULL)
  }
  results$gated_data <- gate$data
  results$metrics$gating <- gate$metrics
  # Population labels are scored against all live events, gated or not
  # (identify_cell_populations(reference = )), so a cluster gets the same
  # label whichever gate or how many clusters; in the units of $scaled_data.
  results$population_reference <- populationReference(transformed_all)
  results$transformed_data <- transformed_all[gate$indices, , drop = FALSE]
  transformed_all <- NULL
  gate <- NULL
  results$steps <- c(results$steps, "gating")

  # ---- Analysis input: sample, then scale --------------------------------------
  sampled_result <- sampleCells(results$transformed_data, params$n_events, params$seed)
  results$sampled_data <- sampled_result$data
  results$sampled_indices <- sampled_result$indices
  sampled_result <- NULL
  results$transformed_data <- NULL  # large; the sample is what is analysed
  results$scaled_data <- if (params$scale_data) scale(results$sampled_data) else results$sampled_data
  results$population_reference <- scaleReference(results$population_reference, results$scaled_data)
  results$steps <- c(results$steps, "sample", if (params$scale_data) "scale")

  gc(verbose = FALSE)
  results
}


# Function to apply preprocessing to both control and treated samples for comparison
preprocessComparisonData <- function(control_data, treated_data, preprocessing_params = list()) {
  # Preprocess each dataset
  control_results <- preprocessFlowData(control_data, preprocessing_params)
  treated_results <- preprocessFlowData(treated_data, preprocessing_params)
  
  # Combine the results
  comparison_results <- list(
    control = control_results,
    treated = treated_results,
    metrics = list(
      control = control_results$metrics,
      treated = treated_results$metrics
    )
  )
  
  return(comparison_results)
}