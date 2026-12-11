# tests/testthat/helper-fcs.R
# Build a synthetic FCS with known properties for testing/stress.
make_test_fcs <- function(path = tempfile(fileext = ".fcs"),
                          n_events = 5000, n_fluor = 6,
                          with_spillover = TRUE, seed = 1) {
  set.seed(seed)
  n_col <- n_fluor + 2                                   # + FSC-A, SSC-A
  m <- matrix(pmax(0, rnorm(n_events * n_col, 1000, 300)),
              nrow = n_events, ncol = n_col)
  colnames(m) <- c("FSC-A", "SSC-A", sprintf("FL%d-A", seq_len(n_fluor)))
  ff <- flowCore::flowFrame(m)
  if (with_spillover) {                                  # conventional file: carries a spillover keyword
    sp <- diag(n_col); dimnames(sp) <- list(colnames(m), colnames(m))
    flowCore::keyword(ff)[["$SPILLOVER"]] <- sp
  }
  flowCore::write.FCS(ff, path)
  path
}

# An in-memory spectral-like frame (>30 channels, NO spillover keyword) —
# used to test detection logic without a disk round-trip.
make_spectral_frame <- function(n_channels = 34, n_events = 500, seed = 2) {
  set.seed(seed)
  m <- matrix(pmax(0, rnorm(n_events * n_channels, 500, 150)),
              nrow = n_events, ncol = n_channels)
  colnames(m) <- sprintf("V%d-A", seq_len(n_channels))
  flowCore::flowFrame(m)                                 # no $SPILLOVER keyword set
}

# Write an FCS 3.0 file byte by byte, in any list-mode layout instruments use,
# so readers can be checked against flowCore on each one.
#   events_fun(start, end): returns events start..end as a numeric matrix
#   datatype: "F" (32-bit float), "D" (64-bit float) or "I" (unsigned integer)
#   bits: bits per channel (one value, or one per channel for mixed widths)
#   byteord: "1,2,3,4" (little-endian) or "4,3,2,1" (big-endian)
#   ranges: $PnR per channel (default: 262144, or 2^bits for integers)
#   offsets_in_header: FALSE writes 0 for the data offsets in the HEADER, as
#     files over 99,999,999 bytes must, leaving only $BEGINDATA/$ENDDATA.
# Data is written in blocks, so files of millions of events need little memory.
write_raw_fcs <- function(path, n_events, channels, events_fun, datatype = "F",
                          bits = NULL, byteord = "1,2,3,4", ranges = NULL,
                          markers = NULL, offsets_in_header = TRUE,
                          block_events = 500000L, keywords = list()) {
  n_par <- length(channels)
  if (is.null(bits)) bits <- switch(datatype, F = 32L, D = 64L, I = 16L)
  bits <- rep_len(as.integer(bits), n_par)
  if (is.null(ranges)) ranges <- if (datatype == "I") 2^bits else rep(262144, n_par)
  ranges <- rep_len(ranges, n_par)
  endian <- if (startsWith(byteord, "4")) "big" else "little"
  bytes <- bits %/% 8L
  data_bytes <- as.numeric(n_events) * sum(bytes)

  kw <- c(list(`$BYTEORD` = byteord, `$DATATYPE` = datatype, `$MODE` = "L",
               `$NEXTDATA` = "0", `$PAR` = n_par, `$TOT` = n_events,
               `$BEGINANALYSIS` = "0", `$ENDANALYSIS` = "0",
               `$BEGINSTEXT` = "0", `$ENDSTEXT` = "0"), keywords)
  for (j in seq_len(n_par)) {
    kw[[paste0("$P", j, "N")]] <- channels[j]
    if (!is.null(markers) && nzchar(markers[j])) kw[[paste0("$P", j, "S")]] <- markers[j]
    kw[[paste0("$P", j, "B")]] <- bits[j]
    kw[[paste0("$P", j, "E")]] <- "0,0"
    kw[[paste0("$P", j, "R")]] <- format(ranges[j], scientific = FALSE)
  }
  # $BEGINDATA/$ENDDATA are zero-padded to a fixed width so the TEXT length,
  # and so the data offset, does not depend on their values.
  text_for <- function(begin, end) {
    fixed <- c(kw, list(`$BEGINDATA` = sprintf("%020.0f", begin),
                        `$ENDDATA` = sprintf("%020.0f", end)))
    paste0("|", paste0(names(fixed), "|", unlist(fixed), "|", collapse = ""))
  }
  text_len <- nchar(text_for(0, 0), type = "bytes")
  text_begin <- 58
  text_end <- text_begin + text_len - 1
  data_begin <- text_end + 1
  data_end <- data_begin + data_bytes - 1
  big <- !offsets_in_header || data_end > 99999999
  field <- function(x) formatC(x, width = 8, format = "d", big.mark = "")
  header <- paste0("FCS3.0    ", field(text_begin), field(text_end),
                   if (big) field(0) else field(data_begin),
                   if (big) field(0) else field(data_end), field(0), field(0))

  con <- file(path, "wb")
  on.exit(close(con))
  writeBin(charToRaw(header), con)
  writeBin(charToRaw(text_for(data_begin, data_end)), con)
  for (start in seq(1, n_events, by = block_events)) {
    end <- min(start + block_events - 1, n_events)
    m <- events_fun(start, end)
    # One raw row per byte of each channel, then read out event by event.
    per_channel <- lapply(seq_len(n_par), function(j) {
      v <- m[, j]
      raw_j <- if (datatype == "I") {
        writeBin(as.integer(round(v)), raw(), size = bytes[j], endian = endian)
      } else {
        writeBin(as.numeric(v), raw(), size = bytes[j], endian = endian)
      }
      matrix(raw_j, nrow = bytes[j])
    })
    writeBin(as.vector(do.call(rbind, per_channel)), con)
  }
  invisible(path)
}

# Cytometry-like events: a few populations on each channel, non-negative.
# Deterministic for a given (start, seed), so any block can be regenerated.
synthetic_events <- function(n_par, max_value = 250000, seed = 1) {
  force(n_par); force(max_value); force(seed)
  function(start, end) {
    set.seed(seed + start)
    n <- end - start + 1
    pop <- sample.int(4, n, replace = TRUE)
    centres <- matrix(seq(0.1, 0.8, length.out = 4 * n_par), 4) * max_value
    m <- centres[pop, , drop = FALSE] + rnorm(n * n_par, 0, max_value * 0.03)
    pmin(pmax(m, 0), max_value - 1)
  }
}
