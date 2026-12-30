---
layout: default
title: Testing
nav_order: 11
---

<link rel="stylesheet" href="custom.css">

# Testing

Run all commands from the project root.

## Everyday tests (a few minutes)

```
Rscript -e "source('renv/activate.R'); testthat::test_dir('tests/testthat')"
```

Run it from RStudio, PowerShell or cmd. Under Git Bash, R's home folder is
`C:/Users/<you>` rather than `Documents`, so it does not read the
`.Renviron` that holds the Bonsai settings and the Bonsai end-to-end test skips.

Install what the tests need with `Rscript install_packages.R --tests`.
`test-dependencies.R` fails if the code uses a package that `dependencies.R` does
not list, or if `dependencies.R` lists one the code no longer uses.

If Windows Smart App Control is on, it can block R's compiled files (for
example `Rlapack.dll`, `testthat.dll`): R then stops with "An Application
Control policy has blocked this file". Neither the app nor the tests can run
until those files are allowed; run the suite on another machine or in Linux.

`tests/testthat/helper-app.R` loads the app exactly as `app.R` does (`global.R`:
every package, every file in `R/utils` and `R/modules`), once per R process, so
every test file sees the same code whether it runs alone or in the suite. It
switches futures to the sequential plan so async work runs in the test process.

`test-module-wiring.R` runs every tab's server (`shiny::testServer`) with the
inputs a user sets, from upload to result, and checks what each tab hands to
the next:

| Tab | Checked |
|---|---|
| Data Upload & QC | 01-05 step order; QC; live/dead; CSV input; t-SNE, UMAP, PCA, MDS; K-means, DBSCAN, FlowSOM, Phenograph; same result on every run; cluster merge and reset; "Cluster all N events" |
| Compensation | matrix computed from single-stain controls matches the known spill; uploaded matrix; cell edits land on the edited cell; reset; the matrix reaches the other tabs |
| Interactive Gating | gates drawn on the Data Upload run (brush and clicks); new files compensated with the tab's matrix; every gate type (rectangle, polygon, ellipse, interval, threshold, boundary, quadrant) replays in the analysis with the GatingSet's exact counts |
| Analysis (batch) | QC, compensation, gate tree on every sample; gaussNorm with t-SNE, UMAP, PCA; clustering per sample |
| Results & Export | loads the Data Upload tab's processed-data export; every analysis and plot type |
| Settings | applied plot settings reach the other tabs |

`test-security.R` checks that uploaded files and typed names stay data: they never choose what the server
reads and never reach the page as HTML (see [Security](security.html)).

Includes `test-fcs-formats.R`. CytoGateR reads files over 500,000 events, and
every event for "Cluster all N events", with its own fast block reader
(`readFCSEventBlock()`) instead of flowCore. These tests write each list-mode
layout instruments use and check that the block reader gives exactly what
`flowCore::read.FCS()` gives (the app's reader for smaller files):

| Layout | Tested |
|---|---|
| 32-bit float (`$DATATYPE F`), both byte orders | yes |
| 64-bit float (`D`), both byte orders | yes |
| 16- and 32-bit integers (`I`), both byte orders | yes |
| Integers using fewer bits than stored (`$PnR` 1024 in a 16-bit field) | yes, only the bits `$PnR` needs are kept |
| Values above `$PnR` | yes, capped at `$PnR`, as flowCore's default read does |
| Files over 99,999,999 bytes (data offset only in `$BEGINDATA`) | yes, simulated |
| Anything else (for example mixed bit widths) | falls back to flowCore |

## Large-file tests (about three hours)

```
Rscript tests/run-large-tests.R          # everything
Rscript tests/run-large-tests.R quick    # a few minutes: checks the setup
```

`tests/testthat/test-large-pipeline.R` generates FCS files of 1, 5 and 10 million
events with 10 channels and 1 and 5 million with 40 channels (about 1.6 GB in
`~/.cytogater/large-test-files`; set `CYTOGATER_LARGE_TEST_DIR` to move it; the
files are reused). Each file goes through the app's steps, each in its own R
process with a time limit:

1. load (`readFCSchunked()`: every n-th event, at most 500,000)
2. flowAI QC, arcsinh transform, scaling of 50,000 events (`preprocessFlowData()`)
3. FlowSOM
4. "Cluster all N events" (`labelAllEventsInFile()`): every event gets a cluster

Then every clustering and dimensionality-reduction method runs on 500,000 events
(the app's largest analysis) with the app's default settings, at 10 and 40
channels. Where a method does not finish 500,000 events in 30 minutes it runs
on fewer (`METHOD_EVENTS`): t-SNE on 100,000 (10 channels) and 50,000 (40),
Phenograph on 50,000 at 40 channels.

Keep the computer awake during the run (plugged in, sleep off): a laptop in
standby suspends the test processes, and the times it records are then wrong.

A step fails the test if it errors, is wrong (for example an event without a
cluster), takes longer than its limit or uses more than 8 GB. The limits are at
the top of the test file (`LIMITS`); "Cluster all N events" is allowed 1,500 s
per million events, because its time grows with the file and the marker count.
Each step's time and peak memory is appended to `tests/large-file-results.csv`,
so later versions can be compared.

The generated files have a Time channel running from 0 to 1000 at any size.
flowAI's flow-rate check is unstable on long, perfectly steady recordings (on
simulated steady flow it flagged 0-60% of events once the recording spanned
200-500 of its 0.1-second bins), so a longer Time axis would make these tests
fail because of flowAI, not CytoGateR. Whether this happens with real long
recordings is not known yet.

Run the large-file tests before each release and after changes to loading,
preprocessing or clustering.

### Results, 2026-12-02/03 (16 cores, 39 GB RAM)

Per file, 50,000 events analysed (seconds; peak memory of the R process,
packages included):

| File | Size | Load | QC + prep | FlowSOM | Cluster all N events | Peak memory |
|---|---|---|---|---|---|---|
| 1M events, 10 channels | 38 MB | 1.7 | 4.6 | 0.6 | 26 | 1.1 GB |
| 5M events, 10 channels | 191 MB | 3.9 | 4.3 | 0.6 | 140 | 1.1 GB |
| 10M events, 10 channels | 381 MB | 5.9 | 4.1 | 0.6 | 267 | 1.2 GB |
| 1M events, 40 channels | 153 MB | 3.3 | 9.8 | 1.9 | 1,022 | 2.6 GB |
| 5M events, 40 channels | 763 MB | 8.4 | 9.6 | 1.8 | 5,092 | 2.6 GB |

Each method with the app's defaults (seconds; peak memory):

| Method | 10 channels | 40 channels |
|---|---|---|
| K-means, 500,000 events | 17 (0.8 GB) | 40 (1.7 GB) |
| FlowSOM, 500,000 | 7 (0.8 GB) | 21 (1.9 GB) |
| PCA, 500,000 | 1 (0.7 GB) | 4 (1.4 GB) |
| MDS (5,000 of 500,000; old method, see below) | 102 (1.5 GB) | 109 (1.7 GB) |
| Bonsai, 500 cells of 500,000 | 119 (0.6 GB) | 113 (1.0 GB) |
| UMAP, 500,000 | 499 (1.8 GB) | 490 (2.3 GB) |
| Phenograph | 491 for 500,000 (4.8 GB) | 395 for 50,000 (0.8 GB); 200,000 did not finish in 30 min |
| DBSCAN, 500,000 | 28 (0.7 GB; 1,744 groups) | 22 (1.3 GB; 1 group) |
| t-SNE | 908 for 100,000 (0.7 GB) | 516 for 50,000 (0.8 GB); 100,000 did not finish in 30 min |

MDS was replaced on 2026-12-28 by an equivalent calculation that handles all 500,000 events in seconds
(times in the [performance benchmark](performance-benchmark.html)).

What this shows:

- Loading, QC, preprocessing and FlowSOM do not depend on the file size
  (the app analyses a sample) and stay under 10 s and 3 GB.
- "Cluster all N events" grows with events and markers: about 27 s per million
  events at 7 markers and 1,000 s at 37. At 37 markers it was 6 times slower
  before the app switched from FNN's kd-tree to brute-force search above 12
  markers (`nearestRow()`).
- t-SNE and Phenograph cannot run on the app's largest analysis in reasonable
  time, and much less with many markers. Phenograph's own nearest-neighbour
  search (a kd-tree) slows down with many markers the same way.
- DBSCAN's default eps (0.5) puts every event into one group at 37 markers.
