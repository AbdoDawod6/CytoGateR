---
layout: default
title: Settings
nav_order: 3
---

<link rel="stylesheet" href="custom.css">

# Settings
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## Global plot settings

The **Settings** tab sets how plots look in the other tabs. Move the controls, check the preview
on the right, then click **Apply Settings to All Plots**.

<img width="852" height="898" alt="Settings tab" src="https://github.com/user-attachments/assets/a76122e9-750e-4ce9-9c3d-df679f219a53" />

| Setting | Range | Starts at |
|---|---|---|
| Plot Width | 300-1200 px | 600 |
| Plot Height | 300-1200 px | 600 |
| Base Font Size | 8-36 | 18 |
| Point Size | 1-15 | 2 |
| Color Palette | eight palettes, below | Viridis |

The app uses its own defaults (800 x 600 px, font 16, point size 2, Viridis) until you click
**Apply Settings to All Plots** for the first time.

## Color palettes

| Palette | Type | Colorblind-friendly |
|---|---|---|
| Viridis, Plasma, Magma, Inferno | Sequential | Yes |
| Blues, Reds | Sequential | One hue, light to dark |
| Paired | Categorical | Not guaranteed |
| Brown-Blue-Green | Diverging | Not guaranteed |

Use a Viridis-family palette when the figure must be readable by everyone. Marker heatmaps have
their own palette menu in the Data Upload & QC tab.

## Settings are not saved

Settings last for the current session. Reloading the page or closing the browser resets them, and
there is no export or import, so note the values you used for a figure.

## Saving figures

- **Interactive plots**: use the camera icon that appears at the top right of the plot (PNG).
- **Other plots** (heatmaps, static gating plot): right-click and save the image.
- **All marker heatmaps at once**: **Fast Grid View**, then **Download All Plots as PNG** (a ZIP of
  300 dpi files).

There is no PDF or SVG export. For vector figures, download the processed data and plot it in
other software.

## Tips

- **Presentations**: larger font (20 or more) and larger points.
- **Many events**: smaller points (1-2), so that they do not cover each other.
- **One paper, one style**: use the same settings for every figure.
- **Slow browser**: make plots smaller, or analyse fewer events.
