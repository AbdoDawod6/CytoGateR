---
layout: default
title: FAQ
nav_order: 10
---

<link rel="stylesheet" href="custom.css">

# FAQ
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## General

### Do I need to install anything?

Not for the public web app: open <https://cytogater.servicehosting.ca> in a browser. To run CytoGateR on
your own computer you need R and its packages, or Docker. See [Getting Started](getting-started.html).

### Can I use it offline?

Yes, if it is installed on your own computer. Internet is only needed to install it.

### Is my data private?

On your own computer, your files stay there. The public web app has **no login and is open to
everyone**, so upload only data that is already public. Uploaded files are deleted from the server when
you close the page.

### Which file formats are supported?

`.fcs`, `.csv` and `.tsv`. The Results & Export tab reads `.csv`, `.tsv` and `.xlsx`.

### How large can a file be?

500 MB per file. The analysis uses at most 500,000 events, sampled evenly. After clustering, "Cluster all N
events" in the Bonsai Tree tab labels every event of an FCS file, whichever clustering method was
used. Files of 10,000,000 events have been tested.

### Is it free?

The app is free to use for academic work. It does not have a software licence yet, so ask the Helmy
Lab before commercial use or redistribution. Bonsai is a separate program with a non-commercial licence
(CC-BY-NC-4.0).

### How do I cite it?

Name CytoGateR, the version and the Helmy Lab, and link to the
[GitHub repository](https://github.com/Helmy-Lab/CytoGateR). Ask the lab whether a paper is available.
If you used Bonsai, also cite
[de Groot et al., *Nature Biotechnology* 2026](https://www.nature.com/articles/s41587-026-03220-2).

## Data

### Can I use mass cytometry (CyTOF) data?

Yes, as FCS files. The default cofactor of 5 suits it. Turn compensation off unless you need it.

### Can I use spectral flow cytometry data?

Yes, if it was unmixed first in the instrument's software.

### How many markers can I use?

There is no fixed limit. Files with 40 channels have been tested. t-SNE and Phenograph become much
slower with many markers.

### How many events should I analyse?

The default is 5,000, for a quick look. Use 50,000 or more when you look for rare populations: at 5,000
events, a 0.1% population is only about 5 cells.

## Analysis

### t-SNE or UMAP?

UMAP is faster on large samples. t-SNE often shows small groups more clearly. In both, distances between
separate groups are not meaningful.

### Which clustering method should I use?

- **K-means**: you know roughly how many populations to expect
- **FlowSOM**: made for cytometry, fast on large samples
- **DBSCAN**: irregular shapes, and marks outliers. Sensitive to epsilon, especially with many markers
- **Phenograph**: finds the number of clusters itself, but slow on large samples
- **Bonsai**: also gives a tree of how the cells relate. Needs a [one-time setup](bonsai.html)

### Are results the same each time?

Yes, with the same file, settings and version. Random seeds are fixed.

### How are populations named?

Each cluster's mean marker levels are compared with the high and low thresholds, and rules turn the
pattern into a name with a confidence. These are suggestions. You cannot define your own rules yet, but
you can rename clusters when merging them.

### Gate first or cluster first?

Gate first to study one population in detail. Cluster everything first to look for unexpected ones.

### Can I use the same gates on several samples?

Yes. Gates drawn in Interactive Gating are applied to every sample in the Analysis tab. They last until you
close the page: saving gates as a template is not available yet.

### How do I handle batch effects?

Use the same protocol and a control sample in every batch. The Analysis tab can align samples to a
reference with gaussNorm.

### Does it calculate p-values?

No. It gives counts, percentages, means and fold changes. Export these and test them in R, GraphPad Prism or
similar, with one value per biological sample.

### Can I automate it?

Not through the app. It is made for interactive use.

## Export

### What can I download?

| From | What |
|---|---|
| Data Upload & QC | Processed data with clusters (CSV), cluster table (CSV), clusters for every event (CSV), marker heatmaps (ZIP of PNG), marker names (CSV), flowAI report (HTML) |
| Compensation | Compensated FCS files (ZIP), spillover matrix (CSV, XLSX) |
| Interactive Gating | Gated FCS files (ZIP), list of gates with counts (CSV), population statistics (CSV) |
| Analysis | Sample list with groups (CSV), normalisation parameters |

### Can I open my gates in FlowJo?

No. The gate export lists names and counts, not coordinates. Export the gated FCS files instead.

### Can I get PDF or SVG figures?

No. Interactive plots save as PNG with the camera icon, and marker heatmaps as 300 dpi PNG.

### What should I report in a paper?

CytoGateR's version, the cofactor, number of events, dimensionality reduction settings, clustering method and
settings, and the population thresholds. Note them during the analysis: the app does not save them.

## Problems

See [Troubleshooting](troubleshooting.html). To report a bug or ask for a feature, open an
[issue on GitHub](https://github.com/Helmy-Lab/CytoGateR/issues) with the browser, the steps, the message and
the file type and size. Do not attach patient data.
