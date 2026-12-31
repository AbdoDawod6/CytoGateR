# Figure of the spectral test, drawn by run_test.R, or alone after it has run once, from the project root:
#   Rscript -e 'data_dir <- "DATA_DIR"; source("paper/spectral-test/figure.R")'
suppressMessages({library(ggplot2); library(cowplot)})
if (!exists("out")) out <- file.path("paper", "spectral-test")
R <- readRDS(file.path(data_dir, "spectral_test.rds")); bind <- function(k) do.call(rbind, unname(lapply(R, `[[`, k)))
ink <- "#191919"; ink2 <- "#666666"; title_of <- c(`4T1_Spleen` = "4T1 spleen", `4T1_Tumor` = "4T1 tumour", E0771_Spleen = "E0771 spleen", E0771_Tumor = "E0771 tumour")
cols <- c(`B cells` = "#257de0", `CD4 T cells` = "#f47230", `CD8 T cells` = "#1a9e77", Neutrophils = "#8a4fd0", `Other myeloid` = "#c9a000", Unassigned = "#c9c9c9")
th <- theme_classic(base_size = 7) + theme(text = element_text(colour = ink), axis.text = element_text(colour = ink2, size = 6.5), axis.line = element_line(linewidth = .3, colour = "#bbbbbb"),
  axis.ticks = element_line(linewidth = .3, colour = "#bbbbbb"), plot.title = element_text(size = 7.5), legend.key.size = unit(8, "pt"), legend.title = element_blank())
U <- plot_grid(plotlist = lapply(names(R), function(n) { u <- R[[n]]$um; set.seed(1); u <- u[sample(nrow(u)), ]; u <- u[order(u$lab != "Unassigned"), ]
  ggplot(u, aes(x, y, colour = lab)) + geom_point(size = .15, stroke = 0) + scale_colour_manual(values = cols, guide = "none") +
    labs(x = "UMAP 1", y = "UMAP 2", title = title_of[[n]]) + th + theme(axis.text = element_blank(), axis.ticks = element_blank()) }), nrow = 1)
pops <- bind("pops"); pops$population <- factor(pops$population, rev(names(cols))); pops$file <- factor(title_of[pops$file], rev(title_of))
P <- ggplot(pops, aes(pct, file, fill = population)) + geom_col(width = .65, colour = "white", linewidth = .4) + scale_fill_manual(values = cols, breaks = names(cols)) +
  geom_text(aes(label = ifelse(pct >= 6, sprintf("%.0f", pct), "")), position = position_stack(vjust = .5), size = 2.2, colour = ifelse(pops$population %in% c("Neutrophils", "CD8 T cells", "B cells"), "white", ink)) + scale_x_continuous(expand = c(0, 0)) +
  labs(x = "% of live CD45+ cells (manual gates)", y = NULL, title = "Cell populations (colours as in a)") + th + theme(legend.position = "bottom", plot.margin = margin(5, 14, 2, 8)) + guides(fill = guide_legend(nrow = 2))
me <- bind("methods"); me$file <- factor(title_of[me$file], title_of); me$method <- factor(me$method, rev(c("FlowSOM", "K-means", "Phenograph", "Bonsai", "DBSCAN")))
M <- ggplot(me, aes(file, method, fill = mean_f1)) + geom_tile(colour = "white", linewidth = .8) + geom_text(aes(label = sprintf("%.2f", mean_f1), colour = mean_f1 > .55), size = 2.3) +
  scale_colour_manual(values = c(`TRUE` = "white", `FALSE` = ink), guide = "none", na.value = ink) + scale_fill_gradientn(colours = c("#eef5fe", "#84b9f3", "#257de0", "#0e3d7e"), limits = c(0, 1), guide = "none") +
  labs(x = NULL, y = NULL, title = "Agreement with manual gates (mean F1)") + th + theme(axis.line = element_blank(), axis.ticks = element_blank())
ggsave(file.path(out, "figure.png"), plot_grid(U, plot_grid(P, M, ncol = 2, labels = c("b", "c"), label_size = 10), ncol = 1, rel_heights = c(1, 1.05), labels = c("a", ""), label_size = 10),
       width = 190, height = 115, units = "mm", dpi = 400, bg = "white")
