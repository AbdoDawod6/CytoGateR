---
layout: default
title: Performance Benchmark
nav_order: 12
---

<link rel="stylesheet" href="custom.css">

# Performance Benchmark

Run time of the four dimensionality-reduction methods in CytoGateR, and why they run in background
R processes (`future_promise()`) instead of blocking the session. Measured on 2026-12-28 with
CytoGateR v0.1.3 (commit `1feefe1`).

## Hardware and software

| Spec | Value |
|---|---|
| CPU | AMD Ryzen 7 5800H, 8 cores (16 threads) |
| RAM | 39 GB, of which 19 GB available to Linux |
| OS | Ubuntu 24.04 in WSL2 on Windows 11 |
| R | 4.6.2 |
| Packages | Rtsne 0.17, uwot 0.2.5 |
| `plan()` | `future::multisession(workers = 2)`, as in `global.R`; one job at a time |

## Method

For each event count N, a matrix of N x 10 values was drawn from a standard normal distribution and
scaled, to stand in for scaled marker intensities. Each method was called as in the Data Upload & QC
tab, with the app's default settings:

- **PCA**: `prcomp(x, center = TRUE, scale. = TRUE)`
- **MDS**: `classicalMDS(x)` (`R/utils/clustering.R`): classical MDS on Euclidean distances, computed
  as principal component scores, which are the same coordinates without a distance matrix
- **UMAP**: `uwot::umap(x, n_neighbors = 15)`
- **t-SNE**: `Rtsne::Rtsne(x, dims = 2, perplexity = 30, theta = 0.5, max_iter = 1000)` (Barnes-Hut)

Every size was run three times, each time on a new matrix (seeds 1-3). Times exclude reading the
file, QC, preprocessing and plotting. To repeat it (about 45 minutes):

```
Rscript tests/run-dimred-benchmark.R
```

All single runs are in `tests/dimred-benchmark-results.csv`.

## Results

Median of three runs, in seconds, with the range in brackets:

| Events (N) | Markers | PCA | MDS | UMAP | t-SNE |
|---|---|---|---|---|---|
| 5,000 | 10 | <0.1 | <0.1 | 3.4 (3.4-3.9) | 17.4 (17.2-17.4) |
| 20,000 | 10 | <0.1 | <0.1 | 6.2 (6.1-6.3) | 75.7 (72.4-78.0) |
| 50,000 | 10 | <0.1 | <0.1 | 16.3 (16.0-16.5) | 197.2 (194.0-205.9) |
| 100,000 | 10 | <0.1 | <0.1 | 33.3 (32.9-33.4) | 557.3 (540.6-561.0) |

## Interpretation

- PCA and MDS are effectively instantaneous at every size.
- UMAP is faster than t-SNE at every size: 5 times at 5,000 events, 17 times at 100,000.
- t-SNE passes the ~90-second limit after which a blocked Shiny session disconnects somewhere
  between 20,000 and 50,000 events. This is why these methods run in the background.
- The range covers one session. An earlier session on the same computer gave t-SNE times up to 27%
  longer (250 s at 50,000 events and 653 s at 100,000), so expect that much variation in daily use.

## Changes since the first version of this page

The first version (August 2026, another computer, one run per size) reported UMAP at 41.9-334.1 s and
MDS only at 5,000 events (135.9 s). MDS then used `cmdscale(dist(x))`, whose distance matrix needs
about 20 GB at 50,000 events. The Data Upload & QC and Batch Analysis tabs have used the faster method
since 2026-12-25, and the Processed Data tab since 2026-12-30.
