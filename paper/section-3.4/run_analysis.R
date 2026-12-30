# Section 3.4 of the CytoGateR paper: functional T-cell responses in a public
# HIV-vaccine dataset, analysed with CytoGateR's own functions. From the project root:
#
#   Rscript paper/section-3.4/run_analysis.R DATA_DIR      # about 3 minutes, 2 CPUs, 16 GB RAM
#
# Data (CC BY 4.0): Liu X. et al., Zenodo, https://doi.org/10.5281/zenodo.22994607
# DATA_DIR holds the unzipped "Figure 1.zip", "Figure 6.zip" and "Table 9.zip"
# (compensation matrix). Results go to paper/section-3.4/.
#
# Steps, in the app's order: flowAI QC (limit 15%), compensation (the depositors'
# matrix, as if loaded in the Compensation tab), viability filter, arcsinh
# (cofactor 150), gating, then UMAP and FlowSOM. Gates were placed at the density
# minima of the pooled files and are the same for every file.
suppressMessages({library(flowCore); library(flowWorkspace); library(flowAI); library(parallel)
                  library(ggplot2); library(cowplot)})
args <- commandArgs(TRUE)
data_dir <- normalizePath(args[1]); out <- file.path("paper", "section-3.4")
cache <- file.path(tempdir(), "s34"); dir.create(cache)
for (f in c("qc_utils", "preprocessing", "pipeline_utils", "advanced_gating_helpers", "clustering"))
  source(file.path("R", "utils", paste0(f, ".R")))

# ---- Settings ----------------------------------------------------------------
QC_LIMIT <- 0.15; COFACTOR <- 150
LIVE_MAX <- 501                         # viability dye, compensated value
CD3_MIN <- 1772; CD4_MIN <- 1609; CD8_MIN <- 1143  # flowJo biexponential scale, as in the gating tab
singlet_x <- seq(50e3, 210e3, 10e3)     # FSC-A; the band is FSC-H = mid +/- 15,000
singlet_mid <- c(111631, 115195, 117838, 120393, 121208, 123638, 125540, 127219, 127667, 128190,
                 128774, 129158, 130783, 134879, 135372, 135539, 137704)
lymph <- data.frame(x = c(55, 190, 205, 190, 95, 55) * 1e3, y = c(15, 25, 60, 95, 95, 55) * 1e3)
ch <- c(CD3 = "BUV805-A", CD4 = "BV786-A", CD8 = "APC-Cy7-A", Viability = "BV510-A")
functions <- c(CD154 = "BUV737-A", `IFN-γ` = "PE-CF594-A", TNF = "BB515-A", `IL-2` = "BV605-A")
panel <- c(functions, `IL-21` = "BV421-A", CD69 = "PE-Cy7-A", CD137 = "BB700-A", OX40 = "PE w/561-A",
           CD45RA = "APC-A", CD95 = "BB790-A")   # clustering and UMAP markers

# ---- Input -------------------------------------------------------------------
files <- list.files(data_dir, "1R0.*\\.fcs$", recursive = TRUE, full.names = TRUE)
files <- files[!duplicated(basename(files))]
names(files) <- sub("Specimen_001_(.*)\\.fcs", "\\1", basename(files)); files <- files[order(names(files))]
expected <- c("1R004-56W-DMSO", "1R004-56W-PMA", "1R045-68W-PMA", "1R059-68W-DMSO", "1R059-68W-ENV", "1R064-56W-DMSO",
              "1R064-56W-ENV", "1R064-56W-GAG", "1R064-56W-PMA", "1R069-56W-DMSO", "1R069-56W-ENV")
if (!identical(names(files), expected)) stop("Expected 11 files; missing from ", data_dir, ": ", paste(setdiff(expected, names(files)), collapse = ", "))
readFlowJoMatrix <- function(path) {
  attr_of <- function(l, a) sub(paste0(".*", a, '="([^"]*)".*'), "\\1", l)
  lines <- readLines(path); from <- NULL; m <- list()
  for (l in lines) {
    if (grepl("<transforms:spillover ", l)) from <- attr_of(l, "data-type:parameter")
    if (grepl("<transforms:coefficient", l)) m[[from]][attr_of(l, "data-type:parameter")] <- as.numeric(attr_of(l, "transforms:value"))
  }
  m <- do.call(rbind, m); dimnames(m) <- lapply(dimnames(m), sub, pattern = "PE w_561", replacement = "PE w/561"); m
}
comp <- readFlowJoMatrix(list.files(data_dir, "\\.mtx$", recursive = TRUE, full.names = TRUE)[1])
readSample <- function(f) read.FCS(f, transformation = FALSE, truncate_max_range = FALSE)
app_settings <- function(markers, ...) modifyList(list(markers = unname(markers),
  qc_settings = list(max_anomalies = QC_LIMIT, write_report = FALSE), spillover_matrix = comp,
  livedead = list(channel = ch[["Viability"]], threshold = LIVE_MAX), cofactor = COFACTOR), list(...))

# ---- QC, compensation, viability, gates ----------------------------------------
gateSample <- function(n) {
  x <- readSample(files[[n]])
  p <- tryCatch(suppressWarnings(preprocessFlowData(x, app_settings(ch, n_events = 10))), error = identity)
  if (inherits(p, "error")) return(list(row = data.frame(file = n, acquired = nrow(x), note = conditionMessage(p))))
  gs <- applyGatingTransform(GatingSet(flowSet(p$pregate_data)))
  add <- function(g, parent, name) gs_pop_add(gs, g, parent = parent, name = name)
  add(createPolygonGate(data.frame(x = c(singlet_x, rev(singlet_x)), y = c(singlet_mid + 15e3, rev(singlet_mid) - 15e3)),
                        "FSC-A", "FSC-H", "Singlets"), "root", "Singlets")
  add(createPolygonGate(lymph, "FSC-A", "SSC-A", "Lymphocytes"), "Singlets", "Lymphocytes")
  add(createThresholdGate(data.frame(x = CD3_MIN, y = 0), ch[["CD3"]], "CD3+"), "Lymphocytes", "CD3+")
  add(createRectangleGate(data.frame(x = c(CD4_MIN, 1e5), y = c(-1e9, CD8_MIN)), ch[["CD4"]], ch[["CD8"]], "CD4+"), "CD3+", "CD4+")
  add(createRectangleGate(data.frame(x = c(-1e9, CD4_MIN), y = c(CD8_MIN, 1e5)), ch[["CD4"]], ch[["CD8"]], "CD8+"), "CD3+", "CD8+")
  recompute(gs)
  inside <- sapply(c("Singlets", "Lymphocytes", "CD3+", "CD4+", "CD8+"), function(g) gh_pop_get_indices(gs[[1]], g))
  e <- exprs(gs_pop_get_data(gs)[[1]]); n_of <- colSums(inside)
  tree <- extractGateTree(gs); saveRDS(tree, file.path(cache, paste0(n, "_tree.rds")))
  set.seed(1); s <- sample(nrow(e), min(nrow(e), 40000))
  list(row = data.frame(file = n, acquired = nrow(x), after_qc = p$metrics$qc$final_count, live = nrow(e), t(unname(n_of))) |>
         setNames(c("file", "acquired", "after_qc", "live", "singlets", "lymphocytes", "CD3", "CD4", "CD8")),
       CD4 = e[inside[, "CD4+"], functions], CD8 = e[inside[, "CD8+"], functions],
       plot = if (n == "1R059-68W-ENV") list(live = e[s, ], inside = inside[s, ],
         raw = exprs(applyCompensation(x, comp)$data)[sample(nrow(x), 40000), c("FSC-A", ch[["Viability"]])]))
}
G <- mclapply(setNames(names(files), names(files)), gateSample, mc.cores = 2, mc.preschedule = FALSE)
# A worker that runs out of memory returns NULL; never carry on without a sample.
missing <- names(files)[!vapply(G, function(g) is.list(g) && is.data.frame(g$row), logical(1))]
if (length(missing)) stop("No result for: ", paste(missing, collapse = ", "), " (worker failed; out of memory?)")
excluded <- Filter(function(g) !is.null(g$row$note), G); for (g in excluded) cat("EXCLUDED:", g$row$file, "-", g$row$note, "\n")
G <- Filter(function(g) is.null(g$row$note), G)
counts <- do.call(rbind, lapply(G, `[[`, "row"))
counts$CD4_pct_of_CD3 <- round(100 * counts$CD4 / counts$CD3, 1); counts$CD8_pct_of_CD3 <- round(100 * counts$CD8 / counts$CD3, 1)
write.csv(counts, file.path(out, "gate_counts.csv"), row.names = FALSE); options(width = 200); print(counts, row.names = FALSE)

# ---- Functional markers ----------------------------------------------------------
# Positive = above the 99.9th percentile of the unstimulated (DMSO) samples,
# pooled with equal weight, separately for CD4+ and CD8+ cells.
dmso <- grep("DMSO", names(G), value = TRUE)
cut <- sapply(c("CD4", "CD8"), function(l) sapply(functions, function(k) quantile(unlist(lapply(dmso, function(n) {
  set.seed(1); v <- G[[n]][[l]][, k]; sample(v, min(length(v), 8000)) })), .999, names = FALSE)))
cat("\nPositivity gates\n"); print(round(cut))
n_functions <- function(b, l) rowSums(sweep(b, 2, cut[, l], ">"))
resp <- do.call(rbind, lapply(names(G), function(n) do.call(rbind, lapply(c("CD4", "CD8"), function(l) {
  b <- G[[n]][[l]]; k <- n_functions(b, l); pos <- colSums(sweep(b, 2, cut[, l], ">")); names(pos) <- names(functions)
  data.frame(file = n, lineage = l, parent = nrow(b), t(pos), two_or_more = sum(k >= 2), all_four = sum(k == 4),
             two_or_more_pct = round(100 * mean(k >= 2), 3), check.names = FALSE) }))))
write.csv(resp, file.path(out, "functional_responses.csv"), row.names = FALSE); print(resp, row.names = FALSE)

# ---- UMAP and FlowSOM of one gated population, as in the Data Upload & QC tab -------
analyse <- function(job) {
  n <- job[[1]]; l <- job[[2]]; tree <- readRDS(file.path(cache, paste0(n, "_tree.rds")))
  p <- suppressWarnings(preprocessFlowData(readSample(files[[n]]), app_settings(panel, n_events = 50000, gate_tree = tree,
         population = tree$nodes$path[tree$nodes$name == paste0(l, "+")])))
  stopifnot(p$metrics$gating$final_count == nrow(G[[n]][[l]]))
  k <- n_functions(G[[n]][[l]][p$sampled_indices, ], l)
  sets <- lapply(c(123, 1:4), function(s) runClustering(p$scaled_data, "FlowSOM", list(xdim = 6, ydim = 6, n_metaclusters = 12, seed = s)))
  best <- sapply(sets, function(r) { t <- tapply(k >= 2, r$cluster_ids, mean); i <- names(which.max(t))
    c(cells = sum(r$cluster_ids == i), multifunctional = sum(k >= 2 & r$cluster_ids == i)) })
  id <- sets[[1]]$cluster_ids; s <- p$sampled_data; colnames(s) <- names(panel); z <- sets[[1]]$centers; colnames(z) <- names(panel)
  set.seed(123); um <- if (length(job) > 2) uwot::umap(p$scaled_data, n_neighbors = 15) else NULL
  tab <- data.frame(file = n, lineage = l, cluster = sort(unique(id)), cells = as.vector(table(id)),
    pct = round(100 * as.vector(table(id)) / length(id), 2), two_or_more = as.vector(tapply(k >= 2, id, sum)),
    round(apply(s, 2, function(v) tapply(v, id, median)), 2), check.names = FALSE)
  list(tab = tab, um = um, id = id, s = s, z = z, k = k, best = best)
}
jobs <- list(list("1R059-68W-ENV", "CD4", TRUE), list("1R059-68W-DMSO", "CD4"), list("1R069-56W-ENV", "CD4"), list("1R059-68W-ENV", "CD8"))
A <- mclapply(jobs, function(j) tryCatch(analyse(j), error = identity), mc.cores = 2, mc.preschedule = FALSE)
for (r in A) { if (inherits(r, "error")) stop(r); if (!is.list(r)) stop("A clustering job failed (out of memory?)") }
write.csv(do.call(rbind, lapply(A, `[[`, "tab")), file.path(out, "clusters.csv"), row.names = FALSE)
for (i in seq_along(A)) { cat("\n", jobs[[i]][[1]], jobs[[i]][[2]], "| sampled", length(A[[i]]$id), "| with >=2 functions", sum(A[[i]]$k >= 2),
  "| most multifunctional cluster (seeds 123, 1-4):\n"); print(A[[i]]$best) }

saveRDS(list(plot = G[["1R059-68W-ENV"]]$plot, A = A[[1]], resp = resp, counts = counts,
             settings = mget(c("ch", "lymph", "singlet_x", "singlet_mid", "LIVE_MAX", "CD3_MIN", "CD4_MIN", "CD8_MIN", "COFACTOR"))), file.path(data_dir, "figure7_data.rds"))
source(file.path(out, "figure7.R"))
