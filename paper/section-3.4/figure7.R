# Figure 7, drawn by run_analysis.R, or alone after it has run once, from the project root:
#   Rscript -e 'data_dir <- "DATA_DIR"; source("paper/section-3.4/figure7.R")'
suppressMessages({library(ggplot2); library(cowplot)})
if (!exists("out")) out <- file.path("paper", "section-3.4")
fd <- readRDS(file.path(data_dir, "figure7_data.rds")); list2env(fd$settings, environment()); a <- fd$A; pl <- fd$plot
ink <- "#191919"; ink2 <- "#666666"; blue <- "#257de0"; orange <- "#f47230"
blues <- c("#cce3fd", "#84b9f3", "#338ced", "#1b64be", "#0e3d7e")
th <- theme_classic(base_size = 7) + theme(text = element_text(colour = ink), axis.text = element_text(colour = ink2, size = 6.5),
  axis.line = element_line(linewidth = .3, colour = "#bbbbbb"), axis.ticks = element_line(linewidth = .3, colour = "#bbbbbb"),
  plot.title = element_text(size = 6.8, face = "plain"), plot.margin = margin(5, 6, 3, 5))
bx <- function(v) pmin(pmax(v, -300), 4200)
# a: gates
gate_plot <- function(d, x, y, xl, yl, title, layers, lim = NULL) { d <- data.frame(x = d[, x], y = d[, y]); if (is.null(lim)) d[] <- lapply(d, bx)
  ggplot(d, aes(x, y)) + geom_bin2d(bins = 110) + scale_fill_gradientn(colours = blues, transform = "log10", guide = "none") + layers +
    labs(x = xl, y = yl, title = title) + th + if (is.null(lim)) list(scale_x_continuous(labels = function(v) v / 1e3), scale_y_continuous(labels = function(v) v / 1e3), coord_cartesian(xlim = c(-300, 4200), ylim = c(-300, 4200))) else
      list(scale_x_continuous(labels = function(v) v / 1e3), scale_y_continuous(labels = function(v) v / 1e3), coord_cartesian(xlim = lim[1:2], ylim = lim[3:4])) }
k <- fd$counts[fd$counts$file == "1R059-68W-ENV", ]; pct <- function(n, d) sprintf("%.1f%%", 100 * n / d)
gl <- function(...) geom_path(..., colour = orange, linewidth = .6, inherit.aes = FALSE)
band <- data.frame(x = c(singlet_x, rev(singlet_x), singlet_x[1]), y = c(singlet_mid + 15e3, rev(singlet_mid) - 15e3, singlet_mid[1] + 15e3))
raw <- as.data.frame(pl$raw); names(raw) <- c("fsc", "ld"); raw$ld <- asinh(raw$ld / COFACTOR)
g1 <- ggplot(raw, aes(ld)) + geom_density(fill = blue, alpha = .1, colour = blue, linewidth = .5) + geom_vline(xintercept = asinh(LIVE_MAX / COFACTOR), colour = orange, linewidth = .6) +
  coord_cartesian(xlim = c(-3, 6)) + labs(x = "Viability dye (arcsinh)", y = "Density", title = paste("Viable:", pct(k$live, k$after_qc))) + th
g2 <- gate_plot(pl$live, "FSC-A", "FSC-H", "FSC-A (thousands)", "FSC-H (thousands)", paste("Singlets:", pct(k$singlets, k$live)), gl(data = band, aes(x, y)), c(2e4, 262e3, 8e4, 25e4))
g3 <- gate_plot(pl$live[pl$inside[, "Singlets"], ], "FSC-A", "SSC-A", "FSC-A (thousands)", "SSC-A (thousands)", paste("Lymphs:", pct(k$lymphocytes, k$singlets)), gl(data = rbind(lymph, lymph[1, ]), aes(x, y)), c(2e4, 262e3, 0, 2e5))
ly <- as.data.frame(pl$live[pl$inside[, "Lymphocytes"], ch[c("CD3")], drop = FALSE]); names(ly) <- "v"
g4 <- ggplot(ly, aes(bx(v))) + geom_density(fill = blue, alpha = .1, colour = blue, linewidth = .5) + geom_vline(xintercept = CD3_MIN, colour = orange, linewidth = .6) +
  scale_x_continuous(labels = function(v) v / 1e3) + labs(x = "CD3 (thousands)", y = "Density", title = paste("CD3+:", pct(k$CD3, k$lymphocytes))) + th
g5 <- gate_plot(pl$live[pl$inside[, "CD3+"], ], ch[["CD4"]], ch[["CD8"]], "CD4 (thousands)", "CD8 (thousands)",
  sprintf("CD4+: %s, CD8+: %s", pct(k$CD4, k$CD3), pct(k$CD8, k$CD3)), list(geom_vline(xintercept = CD4_MIN, colour = orange, linewidth = .6), geom_hline(yintercept = CD8_MIN, colour = orange, linewidth = .6)))
A <- plot_grid(g1, g2, g3, g4, g5, nrow = 1, rel_widths = c(1, 1, 1, 1, 1.15))
# b: clusters; the multifunctional cluster is highlighted
u <- data.frame(x = a$um[, 1], y = a$um[, 2], id = a$id); star <- as.integer(names(which.max(tapply(a$k >= 2, a$id, mean))))
lab <- aggregate(cbind(x, y) ~ id, u, median); uth <- th + theme(axis.text = element_blank(), axis.ticks = element_blank())
B <- ggplot(u, aes(x, y)) + geom_point(data = u[u$id != star, ], colour = "#c9c9c9", size = .1, stroke = 0) + geom_point(data = u[u$id == star, ], colour = orange, size = .5, stroke = 0) +
  geom_label(data = lab, aes(label = id), size = 2.3, colour = ink, fill = "white", linewidth = 0, label.padding = unit(1, "pt")) +
  labs(x = "UMAP 1", y = "UMAP 2", title = sprintf("     FlowSOM clusters of CD4+ T cells (cluster %d in orange)", star)) + uth
# c: markers on the UMAP
C <- plot_grid(plotlist = lapply(c("CD154", "IFN-γ", "TNF", "IL-2"), function(m) { d <- cbind(u, v = pmin(pmax(a$s[, m], 0), 5)); d <- d[order(d$v), ]
  ggplot(d, aes(x, y, colour = v)) + geom_point(size = .12, stroke = 0) + scale_colour_gradientn(colours = c("#e4e4e4", blues[-1]), limits = c(0, 5), name = "arcsinh") + labs(x = NULL, y = NULL, title = paste0("     ", m)) + uth +
    theme(legend.position = if (m == "IL-2") c(.62, .3) else "none", legend.key.size = unit(6, "pt"), legend.title = element_text(size = 6), legend.text = element_text(size = 6), legend.background = element_blank()) }), nrow = 2)
# d: cluster means
z <- a$z; h <- expand.grid(cluster = seq_len(nrow(z)), marker = factor(colnames(z), colnames(z))); h$z <- as.vector(z)
K <- nrow(z)
Dp <- ggplot(h, aes(marker, factor(cluster, rev(seq_len(K))), fill = pmin(pmax(z, -3), 3))) + geom_tile(colour = "white", linewidth = .5) +
  scale_fill_gradientn(colours = c("#1b64be", "#84b9f3", "#efefef", "#f2a09f", "#c52f30"), limits = c(-3, 3), breaks = c(-3, 0, 3), labels = c("≤ -3", "0", "≥ 3"), name = "Mean\nz-score") +
  scale_y_discrete(labels = function(i) sprintf("%s (%.1f%%)", i, 100 * as.vector(table(a$id))[as.integer(i)] / length(a$id))) +
  labs(x = NULL, y = "Cluster (share of cells)", title = "Mean marker level per cluster") + th + theme(axis.text.x = element_text(angle = 45, hjust = 1), axis.line = element_blank(), axis.ticks = element_blank(), legend.key.size = unit(9, "pt"), legend.title = element_text(size = 6.5), legend.text = element_text(size = 6.5))
# e: responses by participant
r <- fd$resp[fd$resp$lineage == "CD4" & !grepl("PMA|1R004", fd$resp$file), ]; r$who <- substr(r$file, 1, 5)
r$cond <- factor(sub(".*-", "", r$file), c("DMSO", "ENV", "GAG"), c("Unstimulated", "HIV-1 Env", "HIV-1 Gag"))
r$pct <- 100 * r$two_or_more / r$parent
Ep <- ggplot(r, aes(who, pct, fill = cond)) + geom_col(width = .7, position = position_dodge2(width = .8, preserve = "single", padding = .12)) +
  geom_text(aes(label = sprintf("%.2f", pct)), position = position_dodge2(width = .7, preserve = "single"), vjust = -.5, size = 2.2, colour = ink) +
  scale_fill_manual(values = c("#a8a8a8", orange, blue), name = NULL) + scale_y_continuous(expand = expansion(c(0, .12))) +
  labs(x = "Participant", y = "% of CD4+ T cells", title = "CD4+ T cells with two or more functional markers") + th + theme(legend.position = "top", legend.key.size = unit(7, "pt"), legend.key.spacing.x = unit(8, "pt"), legend.margin = margin(0, 0, 0, 0))
fig <- plot_grid(A, plot_grid(B, C, ncol = 2, rel_widths = c(1.05, 1), labels = c("b", "c"), label_size = 10),
  plot_grid(Dp, Ep, ncol = 2, rel_widths = c(1.25, 1), labels = c("d", "e"), label_size = 10), ncol = 1, rel_heights = c(.62, 1.25, 1), labels = c("a", "", ""), label_size = 10)
ggsave(file.path(out, "figure7.png"), fig, width = 190, height = 215, units = "mm", dpi = 400, bg = "white")
