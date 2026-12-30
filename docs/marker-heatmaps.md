---
layout: default
title: Marker Heatmaps
nav_order: 1
parent: Data Upload & QC
---

<link rel="stylesheet" href="custom.css">

# Marker Heatmaps
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

The Data Upload & QC tab has two different heatmaps:

| | Marker Heatmaps | Cluster Profiles |
|---|---|---|
| Shows | One marker's level on the 2D map, event by event | Mean level of every marker in every cluster |
| Where | "Dimensionality Reduction Visualizations" box | "Cluster Analysis Results" box |
| Needs | A run with t-SNE, UMAP, PCA or MDS | A clustering run |

## Marker Heatmaps

1. Click **Run Analysis** with at least one dimensionality reduction method.
2. Open the **Marker Heatmaps** tab.
3. Choose:
   - **Marker** and **dimensionality method**
   - **Visualization Method**: Scatter Plot, Hexagonal Binning (with the number of bins), Density
     Contours or Filled Contours
   - **Color Palette**: Plasma, Viridis, Magma or Inferno
   - **Legend Style**: Qualitative (for example Low/Medium/High) or Numerical (actual values)

**Rename Markers** gives channels readable names (FL1-A to CD3). The names can be exported and
imported as CSV.

**Fast Grid View** draws every marker at once. **Download All Plots as PNG** then gives a ZIP with one
300 dpi PNG per marker and a combined image.

## Cluster Profiles

1. Turn on clustering in the sidebar and run any of the five methods.
2. Open the **Cluster Profiles** tab.

Rows are clusters, with the population name when population identification is on. Columns are
markers.

- **Navy**: below the average of the analysed events
- **White**: about average
- **Red**: above average

Values are the scaled marker values used for clustering, averaged over each cluster. "Low" means low
compared with the other events in this sample, not necessarily negative. Merged clusters are shown
as one row.

To save the heatmap, right-click it and save the image.

## Reading the patterns

| Pattern | Usually |
|---|---|
| CD3+ CD4+ CD8- | Helper T cells |
| CD3+ CD4- CD8+ | Cytotoxic T cells |
| CD3- CD19+ or CD20+ | B cells |
| CD3- CD56+ | NK cells |
| CD14+ CD16- | Classical monocytes |

- Do not name a cell type from one marker alone.
- Means of small clusters are unreliable. Check the event count in **Cluster Statistics**.
- Check important populations by manual gating.

## Troubleshooting

| Problem | What to do |
|---|---|
| Nothing in Marker Heatmaps | Click **Run Analysis** first, with a method selected |
| No Cluster Profiles tab | Turn on clustering in the sidebar |
| All rows look alike | Use more clusters or another method, and check the transformation |
