---
layout: default
title: Home
nav_order: 1
description: "CytoGateR - A Comprehensive Flow Cytometry Analysis Platform"
permalink: /
---

<link rel="stylesheet" href="custom.css">

# CytoGateR Documentation
{: .fs-9 }

**A Comprehensive Flow Cytometry Analysis Platform**
{: .fs-6 .fw-300 }

[Get Started](#getting-started){: .btn .btn-primary .fs-5 .mb-4 .mb-md-0 .mr-2 }
[View on GitHub](https://github.com/Helmy-Lab/CytoGateR){: .btn .fs-5 .mb-4 .mb-md-0 }

---

## Quick Navigation

<div class="code-example" markdown="1">
### 🚀 [Getting Started]({{ '/getting-started.html' | relative_url }})
Set up CytoGateR and learn the basics

### ⚙️ [Settings]({{ '/settings.html' | relative_url }})
Configure global plot preferences

### 🔧 [Spillover Compensation]({{ '/compensation.html' | relative_url }})
Remove fluorophore spillover

### 🎯 [Interactive Gating]({{ '/gating.html' | relative_url }})
Define cell populations

### 📊 [Data Upload & QC]({{ '/raw-data.html' | relative_url }})
Upload, check and analyse one sample

### ⚡ [Analysis (Batch)]({{ '/batch-analysis.html' | relative_url }})
Process multiple samples simultaneously

### 📈 [Results & Export]({{ '/processed-data.html' | relative_url }})
Statistics and plots from exported results

### 🌳 [Bonsai]({{ '/bonsai.html' | relative_url }})
Tree of individual cells, and clusters cut from it
</div>

## Key Features

- **📊 Comprehensive Analysis Pipeline**: From spillover compensation to advanced clustering
- **🔧 Interactive Gating**: Intuitive hierarchical gating with real-time statistics
- **📈 Advanced Visualization**: Multiple plot types optimized for flow cytometry data
- **⚡ Batch Processing**: Analyze dozens of samples simultaneously with standardized parameters
- **🎨 Customizable Plots**: Publication-ready figures with extensive customization options
- **💾 Template System**: Save and reuse analysis workflows for consistent results

## Typical Workflow

1. **Quality control**: flowAI removes anomalies from the raw events
2. **Compensation**: the Compensation tab's matrix, or the file's own $SPILL matrix
3. **Preprocessing**: optional live/dead filter, then transformation
4. **Population**: optionally, a gate from the Interactive Gating tab
5. **Analysis**: scaling, dimensionality reduction and clustering (K-means, DBSCAN, FlowSOM, Phenograph or Bonsai)
6. **Export**: results, statistics and figures

Every tab runs these steps in this order.
