---
layout: default
title: Getting Started
nav_order: 2
---

<link rel="stylesheet" href="custom.css">

# Getting Started
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## Watch the demo

A 7:41 video of the whole workflow, recorded in the app on 2026-12-11 with a simulated test file:

<video controls preload="none" width="100%" poster="media/cytogater_demo.jpg">
  <source src="media/cytogater_demo_720p.mp4" type="video/mp4">
  <a href="media/cytogater_demo_720p.mp4">Download the video (MP4, 7 MB)</a>
</video>

| Time | Topic | Time | Topic |
|---|---|---|---|
| 0:06 | The app at a glance | 3:58 | The five methods side by side |
| 0:17 | Upload your data | 4:07 | Name and merge clusters |
| 0:45 | Quality control | 4:45 | Compensate for spillover |
| 1:17 | Explore the 2D maps | 5:39 | Draw a gate |
| 1:33 | Cluster with K-means | 6:15 | Compare several samples |
| 3:19 | Bonsai | 6:53 | Download your results |

Two things differ from the video. The Bonsai tree now opens in a round view (**Tree view** switches to
the flat one shown). And saving gating templates and compensation sessions, which the video mentions,
does not work yet.

## Two ways to use CytoGateR

| | Public web app | Your own computer or server |
|---|---|---|
| Address | <https://cytogater.servicehosting.ca> | <http://localhost:3838> or the address R prints |
| Install | Nothing | R and its packages, or Docker |
| Data | Uploaded to a server open to everyone: **public data only** | Stays on your computer |
| Speed | Shared with other visitors | Your own computer's |

Use your own installation for patient, unpublished or other sensitive data. The web app is turned
off when not needed; it then shows a 503 error.

## System requirements

### To use the web app

- A current version of Chrome, Edge, Firefox or Safari, with JavaScript on.
- An internet connection, stable for large uploads (up to 500 MB per file).

The work is done on the server, so your own computer needs no special memory or graphics card.

### To run it yourself

| | Minimum | Recommended |
|---|---|---|
| Operating system | Windows 10/11, macOS or Linux, 64-bit | Windows 11 or Ubuntu 24.04 (the ones tested) |
| R | 4.4 | 4.6.2 (tested) |
| Memory | 8 GB, for the default 5,000 events and small panels | 16 GB or more; 32 GB for 500,000 events or 40 markers |
| CPU | 2 cores | 4 or more. Background jobs use 2 R workers by default |
| Disk | About 5 GB for R and its packages, plus your files | SSD |
| Internet | Only to install | |

Measured on 16 threads and 39 GB of memory: loading, quality control and FlowSOM on 50,000 events peaked
at 1.2 GB with 10 channels and 2.6 GB with 40. Phenograph on 500,000 events needed 4.8 GB. See
[Testing](testing.html).

**Other software**

| Software | Needed for |
|---|---|
| Rtools (Windows), Xcode command line tools (macOS), or a C++ compiler and `r-base-dev` (Linux) | Installing: Rphenograph is built from source |
| RStudio, Quarto or pandoc | The flowAI quality-control report. Everything else works without it |
| Python 3.11 or 3.12 with Bonsai's requirements | Bonsai only. On Windows, WSL with Ubuntu 24.04 is recommended ([setup](https://github.com/Helmy-Lab/CytoGateR/blob/main/BONSAI_USER_SETUP_INSTRUCTIONS.md)) |
| Docker, on x86-64 | Only to run CytoGateR as a container (about 4 GB) |

On Windows, Smart App Control can block R's compiled files. See [Testing](testing.html).

### File limits

| | Limit |
|---|---|
| Formats | `.fcs`, `.csv`, `.tsv`. The Results & Export tab reads `.csv`, `.tsv`, `.xlsx` |
| Upload | 500 MB per file |
| Events analysed | At most 500,000 per file, sampled evenly. "Cluster all N events" then labels every event |
| Largest file tested | 10,000,000 events with 10 channels (381 MB) |

## Install

```bash
git clone https://github.com/Helmy-Lab/CytoGateR.git
cd CytoGateR
Rscript install_packages.R
```

Then start it in R from the CytoGateR folder:

```r
shiny::runApp()
```

With Docker instead: `docker build -t cytogater .`, then
`docker run -p 127.0.0.1:3838:3838 cytogater`, and open <http://localhost:3838>. For a cloud server, see
[Running on an AWS VM](aws-vm.html).

## Your first analysis

1. **Upload** a file in **Data Upload & QC** and choose the markers.
2. **Check the numbered boxes** in the sidebar: quality control, compensation, preprocessing,
   population, dimensionality reduction. The defaults are fine for a first look.
   For conventional fluorescence data, change the transformation cofactor from 5 to about 150.
3. Click **Run Analysis**. Look at the quality-control table first, then the t-SNE and UMAP maps.
4. Turn on **clustering**, choose a method and click **Run Clustering**.
5. Check the clusters in **Cluster Profiles** and **Cluster Statistics**. Rename or merge them if needed.
6. **Download Processed Data** (one row per event) or **Download Cluster Data** (one row per cluster).

If the file is not compensated, use the **Compensation** tab first (see
[Spillover Compensation](compensation.html)).

### To cluster only one population

1. Run once with **All events**.
2. In **Interactive Gating**, use the data from Data Upload & QC and draw gates, for example cells, then
   live cells, then CD3+.
3. Back in Data Upload & QC, choose the gate in **04 Population to analyse** and run again.

## The tabs

| Tab | What it does |
|---|---|
| [Data Upload & QC](raw-data.html) | One sample: quality control, preprocessing, 2D maps, clustering, Bonsai tree |
| [Compensation](compensation.html) | Calculate, upload or edit a spillover matrix |
| [Interactive Gating](gating.html) | Draw gates. They are shared with the analysis tabs |
| [Analysis](batch-analysis.html) | Several samples with the same steps |
| [Results & Export](processed-data.html) | Plots and summary statistics from exported tables |
| [Settings](settings.html) | Plot size, fonts and colours |

## Nothing is saved for you

CytoGateR keeps your files, gates and results only while the page is open. Reloading or closing the page
deletes them. Download what you need before you leave, and note the settings you used.

## Tips

- Compensate multi-colour data before gating or clustering.
- Start with K-means or FlowSOM, then compare with another method.
- Check clusters against manual gates and known controls.
- Too many tight gates remove real cells. Start broad.
