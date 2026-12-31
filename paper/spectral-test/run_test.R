# CytoGateR on public 35-colour spectral files (mouse tumour and spleen), a
# stand-in for OMIP-105 while FlowRepository is down. From the project root:
#
#   Rscript paper/spectral-test/run_test.R DATA_DIR     # about 6 minutes, 16 GB RAM
#
# Data (CC BY 4.0): Hansen A., Jensen L.S., Lanng K., Jensen J.B. (2026), figshare,
# https://doi.org/10.6084/m9.figshare.28748966.v3
# DATA_DIR holds the four files under the names below (README.md has the links
# and checksums). Results go to paper/spectral-test/.
#
# Quality control is off in the main run: it flags more than the app's 10% limit in
# every file (see README.md). The population percentages are repeated on the events
# it keeps.
suppressMessages({library(flowCore); library(flowWorkspace); library(flowAI); library(parallel)
                  library(Rphenograph); library(igraph)})
args <- commandArgs(TRUE); data_dir <- normalizePath(args[1]); out <- file.path("paper", "spectral-test")
for (f in c("helpers", "spectral_utils", "hd_loading", "qc_utils", "pipeline_utils", "preprocessing", "advanced_gating_helpers",
            "clustering", "bonsai_utils")) source(file.path("R", "utils", paste0(f, ".R")))

md5 <- c(`4T1_Spleen` = "f91ef358803b54448ab82ec3a9232b47", `4T1_Tumor` = "b1dd3ffeb6704ad754dfe7a90c2a18eb",
         E0771_Spleen = "9e287b894703e0ec3ac0b86e0be90a51", E0771_Tumor = "276ec4e380ee4ab2d10094c2ef56ff8f")
files <- setNames(file.path(data_dir, paste0(names(md5), ".fcs")), names(md5))
if (!identical(unname(tools::md5sum(files)), unname(md5))) stop("Files in ", data_dir, " are missing or differ from figshare version 3")

# ---- Settings (raw values; thresholds sit at density minima) -----------------------
COFACTOR <- 1000; N_EVENTS <- 20000
LIVE_MAX <- c(`4T1_Spleen` = 2376, `4T1_Tumor` = 4022, E0771_Spleen = 759, E0771_Tumor = 3268)
CD45_MIN <- c(`4T1_Spleen` = 1175, `4T1_Tumor` = 4022, E0771_Spleen = 1175, E0771_Tumor = 3627)
ly6c <- function(ch) grep("720\\]-A$", ch, value = TRUE)   # StarBright Yellow 720 has two spellings
panel_for <- function(ch) c(CD3 = "[RB744]-A", CD4 = "[RB705]-A", CD8 = "[RB613]-A", CD19 = "BUV805-A", CD11b = "SparkYG-593-A",
  Ly6G = "BUV563-A", Ly6C = ly6c(ch), `F4/80` = "BV785-A", CD11c = "SparkBlue-550-A", `MHC-II` = "AF700-A", NKp46 = "[RB670]-A",
  FoxP3 = "APC-A", CD25 = "SBB580-A")
# Manual gates, on arcsinh(value / 1000)
manual <- function(v) {
  tcell <- v[, "CD3"] > 2 & v[, "CD11b"] < 1.5; myeloid <- v[, "CD3"] <= 2 & v[, "CD11b"] > 2
  factor(ifelse(tcell & v[, "CD4"] > 2.5 & v[, "CD8"] < 2.2, "CD4 T cells", ifelse(tcell & v[, "CD8"] > 2.2 & v[, "CD4"] < 2.5, "CD8 T cells",
    ifelse(v[, "CD3"] < 1.5 & v[, "CD11b"] < 1.5 & v[, "CD19"] > .6, "B cells", ifelse(myeloid & v[, "Ly6G"] > 1.1, "Neutrophils",
    ifelse(myeloid, "Other myeloid", "Unassigned"))))), c("B cells", "CD4 T cells", "CD8 T cells", "Neutrophils", "Other myeloid", "Unassigned"))
}
ari <- function(a, b) { t <- table(a, b); p <- function(x) sum(x * (x - 1) / 2); s <- p(t); r <- p(rowSums(t)); k <- p(colSums(t)); e <- r * k / p(sum(t)); (s - e) / ((r + k) / 2 - e) }

# Each cluster takes its commonest manual population; F1 is then averaged over the
# populations that make up at least 1% of the gated cells, so rare ones count equally.
mean_f1 <- function(id, lab) {
  t <- table(id, droplevels(lab)); call <- colnames(t)[apply(t, 1, which.max)]; pred <- call[match(as.character(id), rownames(t))]
  keep <- names(which(prop.table(table(lab)) >= .01))
  mean(sapply(keep, function(k) 2 * sum(pred == k & lab == k) / (sum(pred == k) + sum(lab == k))))
}

# ---- One file, through the app's functions -----------------------------------------
run_file <- function(n) {
  x <- readFCSchunked(files[[n]])$ff; nm <- pData(parameters(x)); mk <- panel_for(colnames(x))
  app_qc <- performQC(x, list(write_report = FALSE))
  # The same QC with no limit on how much it may remove, and its flow-rate check alone
  qc_all <- performQC(x, list(write_report = FALSE, max_anomalies = 1))$data
  timed <- qcTimeUnits(x); sink("/dev/null")
  qc_rate <- nrow(flow_auto_qc(timed$data, remove_from = "FR", second_fractionFR = timed$bin_seconds, html_report = FALSE, mini_report = FALSE,
    fcs_QC = FALSE, fcs_highQ = FALSE, fcs_lowQ = FALSE, folder_results = tempdir())); sink()
  live <- list(channel = "Zombie-NIR-A", threshold = LIVE_MAX[[n]])
  # Gates as the Interactive Gating tab makes them (CD45 on its biexponential scale)
  p0 <- suppressWarnings(preprocessFlowData(x, list(markers = unname(mk), perform_qc = FALSE, livedead = live, cofactor = COFACTOR, n_events = 10)))
  gs <- applyGatingTransform(GatingSet(flowSet(p0$pregate_data)))
  gs_pop_add(gs, createPolygonGate(data.frame(x = c(0, 6e5, 6e5, 0), y = c(0, 3.3e5, 9e5, 9e5)), "FSC-A", "FSC-H", "Singlets"), parent = "root", name = "Singlets")
  gs_pop_add(gs, createThresholdGate(data.frame(x = flowjo_biexp_trans()$transform(CD45_MIN[[n]]), y = 0), "BUV737-A", "CD45+"), parent = "Singlets", name = "CD45+")
  recompute(gs); tree <- extractGateTree(gs); pop <- tree$nodes$path[tree$nodes$name == "CD45+"]
  prep <- function(ff) suppressWarnings(preprocessFlowData(ff, list(markers = unname(mk), perform_qc = FALSE, livedead = live, cofactor = COFACTOR,
    n_events = N_EVENTS, gate_tree = tree, population = pop)))
  p <- prep(x); v_of <- function(p) { v <- asinh(exprs(p$gated_data)[, mk] / COFACTOR); colnames(v) <- names(mk); v }
  v <- v_of(p); all_lab <- manual(v); qc_lab <- manual(v_of(prep(qc_all)))
  direct <- sum(with(as.data.frame(exprs(x)[, c("FSC-A", "FSC-H")]), `FSC-H` >= .55 * `FSC-A` & `FSC-A` <= 6e5) & exprs(x)[, "Zombie-NIR-A"] <= LIVE_MAX[[n]] & exprs(x)[, "BUV737-A"] > CD45_MIN[[n]])
  lab <- all_lab[p$sampled_indices]; sampled <- v[p$sampled_indices, ]
  settings <- list(FlowSOM = list(), `K-means` = list(num_clusters = 12), Phenograph = list(), DBSCAN = list(),
                   Bonsai = list(n_clusters = 12, n_cells = 500))
  cl <- lapply(names(settings), function(m) { t0 <- proc.time()[[3]]; r <- tryCatch(runClustering(p$scaled_data, m, settings[[m]]), error = identity)
    list(r = r, s = proc.time()[[3]] - t0) }); names(cl) <- names(settings)
  known <- lab != "Unassigned"
  methods <- do.call(rbind, lapply(names(cl), function(m) { r <- cl[[m]]$r
    if (inherits(r, "error") || is.null(r)) return(data.frame(file = n, method = m, clusters = NA, noise_pct = NA, mean_f1 = NA, ari = NA, purity = NA, seconds = round(cl[[m]]$s, 1), error = if (is.null(r)) "no result" else conditionMessage(r)))
    id <- r$cluster_ids; t <- table(id[known], droplevels(lab[known]))
    data.frame(file = n, method = m, clusters = length(unique(id)), noise_pct = if (m == "DBSCAN") round(100 * mean(dbscan::dbscan(scale(p$scaled_data), eps = .5, minPts = 5)$cluster == 0), 1) else 0, mean_f1 = round(mean_f1(id[known], lab[known]), 2), ari = round(ari(id[known], lab[known]), 2),
               purity = round(100 * sum(apply(t, 1, max)) / sum(t), 1), seconds = round(cl[[m]]$s, 1), error = "") }))
  # The app's own cell-type labels for the FlowSOM clusters
  som <- cl$FlowSOM$r; ids <- sort(unique(som$cluster_ids))
  auto <- identify_cell_populations(som$centers, colnames(som$centers), reference = p$population_reference, descriptions = markerDescriptions(x, colnames(som$centers)))
  tab <- table(factor(som$cluster_ids, ids), lab)
  labels <- data.frame(file = n, cluster = ids, cells = rowSums(tab), pct = round(100 * rowSums(tab) / sum(tab), 1), app_label = auto$Population[match(ids, auto$Cluster)],
    manual_label = colnames(tab)[apply(tab, 1, which.max)], manual_share = round(100 * apply(tab, 1, max) / rowSums(tab), 1), row.names = NULL)
  set.seed(123); um <- uwot::umap(p$scaled_data, n_neighbors = 15)
  sp <- detectSpectralFile(files[[n]]); cd4 <- all_lab == "CD4 T cells"
  pc <- function(l) round(100 * prop.table(table(l)), 1)
  list(row = data.frame(file = n, events_in_file = fcsEventCount(readFCSmetadata(files[[n]])), loaded = nrow(x), channels = ncol(x), flagged_spectral = sp$is_spectral,
         app_qc = if (is.null(app_qc$data)) app_qc$error else app_qc$status, qc_removed_pct = round(100 * (1 - nrow(qc_all) / nrow(x)), 1), qc_rate_pct = round(100 * (1 - qc_rate / nrow(x)), 1),
         live = nrow(p$pregate_data), cd45 = nrow(p$gated_data), cd45_check = direct, treg_pct_of_cd4 = round(100 * mean(v[cd4, "FoxP3"] > 1.3), 1)),
       pops = data.frame(file = n, population = levels(all_lab), cells = as.vector(table(all_lab)), pct = as.vector(pc(all_lab)), pct_after_qc = as.vector(pc(qc_lab))),
       methods = methods, labels = labels, um = data.frame(file = n, x = um[, 1], y = um[, 2], lab = lab))
}
R <- mclapply(setNames(names(files), names(files)), function(n) tryCatch(run_file(n), error = identity), mc.cores = 2, mc.preschedule = FALSE)
for (n in names(R)) if (inherits(R[[n]], "error") || !is.list(R[[n]])) stop(n, ": ", if (inherits(R[[n]], "error")) conditionMessage(R[[n]]) else "worker failed (out of memory?)")
bind <- function(k) do.call(rbind, unname(lapply(R, `[[`, k)))
options(width = 220)
for (k in c("row", "pops", "methods", "labels")) { d <- bind(k); print(d, row.names = FALSE); cat("\n")
  write.csv(d, file.path(out, paste0(c(row = "files", pops = "populations", methods = "clustering_methods", labels = "cluster_labels")[[k]], ".csv")), row.names = FALSE) }
stopifnot(bind("row")$cd45 == bind("row")$cd45_check)   # gate tree = the same gates applied directly
saveRDS(R, file.path(data_dir, "spectral_test.rds"))

source(file.path(out, "figure.R"))
