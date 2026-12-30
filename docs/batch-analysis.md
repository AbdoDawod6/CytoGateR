---
layout: default
title: Analysis (Batch)
nav_order: 7
---

<link rel="stylesheet" href="custom.css">

# Analysis (Batch)
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## Overview

The **Analysis** tab runs several samples through the same steps with the same settings, then shows
control and treated samples side by side.

## Step 1: Add samples

1. Upload one or more **.fcs, .csv or .tsv** files. Each file is one sample.
2. Put each sample in a group, **Control**, **Treated** or **Unknown**:
   - **Manual Assignment**: use the menu next to each sample.
   - **Filename Pattern**: type text that appears in the control and treated file names (for example
     `ctrl` and `stim`) **before** uploading. Groups are set when files are added.
3. Remove single samples, or **clear** them all.

**Save Sample Config** downloads the sample names and groups as a CSV. To use it again, upload the same
files first, then choose the CSV under **Load Config**: it sets the group of every uploaded sample with
the same file name. It does not contain the files or the analysis settings.

<img width="1804" height="421" alt="Sample list with groups" src="https://github.com/user-attachments/assets/1f4b94b6-12b7-44b4-a3a9-41d3d654a0b2" />

## Step 2: Configure the analysis

Each sample goes through the same steps as in Data Upload & QC, in this order:

1. **01 Quality Control**: flowAI. A sample with more anomalies than the limit (default 10%) is not analysed.
2. **02 Compensation**: the Compensation tab's matrix, else each file's own `$SPILLOVER`.
3. **03 Preprocessing**: arcsinh transformation (cofactor: see
   [Data Upload & QC](raw-data.html#data-transformation)) and optional gaussNorm normalisation.
4. **04 Population to analyse**: the Interactive Gating tab's gate tree, replayed on every sample,
   and the number of events per sample (default 5,000).
5. **05 Dimensionality reduction and clustering** on the scaled events.

There is no separate live/dead control in batch. To remove dead cells, draw a live-cell gate in
Interactive Gating and pick it, or a gate below it, in box 04.

**gaussNorm** aligns every sample to a reference sample that you choose. It runs on each sample's
analysed population, after gating, so landmarks are found on the population being clustered.
**Save Normalisation Params** downloads what was applied.

### Dimensionality reduction

| Method | Parameters | Default |
|---|---|---|
| t-SNE | Perplexity (5-50), Barnes-Hut on/off, theta (0-1, higher is faster and less exact), iterations | 30, on, 0.5, 1000 |
| UMAP | n_neighbors (2-100) | 15 |
| PCA | Number of components (2-10) | 2 |
| MDS | None | |

### Clustering

| Method | Parameters | Default |
|---|---|---|
| K-means | Number of clusters | 8 |
| FlowSOM | SOM grid X and Y, training iterations, number of clusters | 6 x 6, 10, 12 |
| DBSCAN | Epsilon, MinPts | 0.5, 5 |
| Phenograph | k nearest neighbours | 30 |

Bonsai is available for one sample at a time, in Data Upload & QC (see [Bonsai](bonsai.html)).

**Samples are clustered separately.** Cluster 1 in one sample is not cluster 1 in another. Use the
population names or the Cluster Comparison Analysis tab to match them.

### Population names

With **population identification** on, each cluster is named from its mean marker levels:

- **High expression threshold** (default 0.5): above it a marker counts as positive
- **Low expression threshold** (default -0.5): below it a marker counts as negative
- **Minimum confidence** (default 30%): below it no name is given

The names are rule-based suggestions. Check them against manual gates.

Click **Run Analysis** when everything is set.

## Step 3: Look at the results

| Tab | Shows |
|---|---|
| Sample Overview | The files, groups and configuration |
| Sample Visualization | One sample: 2D map, clusters, heatmap, cluster statistics, and one marker by cluster |
| Control vs Treated Comparison | The 2D maps of a control and a treated sample, side by side |
| Cluster Comparison Analysis | How similar the clusters of two samples are, and the signature markers of each cluster |

<img width="1803" height="1055" alt="Batch results for one sample" src="https://github.com/user-attachments/assets/b61c3f4a-8605-4379-8a60-45fa593e1021" />


<img width="1814" height="1056" alt="Control and treated samples side by side" src="https://github.com/user-attachments/assets/eb97ec89-c027-4585-b7b3-193dfc7ddc50" />

Similar clusters can be **merged** and renamed.

## What batch analysis does not do

- **No significance tests** (t-test, ANOVA) and no p-values.
- **No download of every sample's results in one file.** To export the events of one sample with
  their clusters, analyse it in Data Upload & QC and use **Download Processed Data**.
- **No saved settings.** Note your settings, or take a screenshot, to repeat an analysis.

Plots can be saved one at a time: the camera icon on interactive plots, right-click on the others.

## Good practice

- Use the same panel, cofactor and number of events for every sample.
- Include control samples in every staining batch, and look for differences between batches before
  interpreting differences between groups.
- For statistics, use one value per biological sample, never pooled cells.

## Troubleshooting

| Problem | What to do |
|---|---|
| A sample fails | Open it alone in Data Upload & QC to see the message |
| No markers to choose | The list comes from the first sample. Check that file |
| Groups stay "Unknown" | Patterns must be typed before uploading. Set the groups by hand |
| Slow or out of memory | Fewer events per sample, fewer samples at a time, or UMAP instead of t-SNE |
| Samples look shifted against each other | Try gaussNorm, and check compensation |
