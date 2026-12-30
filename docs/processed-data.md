---
layout: default
title: Results & Export
nav_order: 8
---

<link rel="stylesheet" href="custom.css">

# Results & Export
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## Overview

The **Results & Export** tab explores data that has already been processed, for example the
`processed_data_*.csv` file from the Data Upload & QC tab, or any table with one row per event (or
per sample), numeric marker columns and a **text column for the treatment group**.

It reads **.csv, .tsv and .xlsx** files up to 500 MB. It does not read `.fcs` files: open those in
Data Upload & QC first.

## Step 1: Upload and choose what to compare

1. **Upload CSV/TSV/Excel File**.
2. **Select Analysis Type**:
   - **Marker Comparison**: box plots of each marker, by treatment
   - **Treatment Comparison**: every value as a point, by treatment, coloured by marker
   - **Fold Change**: each group's mean divided by the mean of the first group in alphabetical order
   - **Summary Statistics**: mean of each marker by treatment, with standard deviation bars
3. **Select Markers**: every numeric column except the coordinates and labels that CytoGateR adds
   (t-SNE, UMAP, PCA, MDS, Cluster).
4. **Select Treatment Column**: every text column in the file.

A `processed_data` export has a text column (Population) only if clusters were given population
names. Otherwise add a treatment column to the file first.

## Step 2: Dimensionality reduction

Choose one method:

| Method | Parameters | Starts at |
|---|---|---|
| t-SNE | Perplexity (2-50) | 5 |
| UMAP | n_neighbors (2-100), min_dist (0-1) | 5, 0.1 |
| PCA | Number of components (2-10) | 2 |
| MDS | None (Euclidean distances) | |

The starting perplexity and n_neighbors are low because this tab is often used with small tables.
For thousands of events, raise them (30 and 15 are the defaults in Data Upload & QC). The plot
always shows the first two dimensions.

## Step 3: Clusters and plot size

- **Number of Clusters (k-means)**: starts at 3. This is a new k-means clustering of the selected
  markers. It does not use the clusters in your file.
- **Plot Width / Plot Height**: 300-1200 px.

Click **Run Analysis**. Rows with a missing marker value are left out of the dimensionality
reduction. Above 50,000 rows a message warns that it may take several minutes.

## What you get

| Tab | Content |
|---|---|
| Data Preview | The first 10 rows of the file |
| Structure Detection | Column names and types |
| Statistical Analysis | The plot for the chosen analysis type |
| Dimensionality Reduction | The 2D map, coloured by treatment. Hover over a point to see its cluster |
| Summary Statistics | Mean, SD, median, minimum and maximum per treatment and marker |

Fold change is only meaningful for values that are above zero. Do not use it on scaled or
arcsinh-transformed values that can be negative.

**No significance tests.** CytoGateR does not calculate p-values. Export the data and test it in R,
GraphPad Prism or similar, using one value per biological sample, not per cell.

The plots can be saved with the camera icon (PNG).

## Reading the results

- Distances between separate groups on a t-SNE or UMAP map are not meaningful.
- The same data and settings give the same map each time: the random seed is fixed.
- Compare samples only if they were stained and acquired in the same way, or normalised.

## Troubleshooting

| Problem | What to check |
|---|---|
| "Unsupported file format" | The extension must be lower-case `.csv`, `.tsv` or `.xlsx` |
| No treatment column to choose | The file needs a text column. Numbers used as group names (1, 2) are read as markers |
| A marker is missing | Its column holds text, for example `<LOD` or a unit |
| "Not enough data" | At least 3 complete rows are needed |
| Slow | Use fewer rows, or PCA or UMAP instead of t-SNE |
