# Spectral flow cytometry test: 35-colour mouse tumour and spleen

Four public, already unmixed 35-colour spectral files run through CytoGateR on 2026-12-30. They stand in
for OMIP-105, whose data sit on FlowRepository, which could not be reached that day.

## Data source (cite this)

> Hansen A, Jensen LS, Lanng K, Jensen JB (2026). *35-color full spectrum flowcytometry panel for
> immunophenotyping of murine cancer models.* figshare. Dataset. Version 3, published 2026-04-23.
> <https://doi.org/10.6084/m9.figshare.28748966.v3>. Accessed 2026-12-30. Licence: CC BY 4.0.

- **Licence:** DataCite, the DOI registry, records [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) for
  this version; the licence field in figshare's own record is blank. Confirm with the authors before publishing.
- **Samples:** one fully stained tumour and one spleen each from the 4T1 and E0771 mouse cancer models.
- **Instrument (from the authors' description):** Sony ID7000, autofluorescence extraction and WLSM unmixing in
  ID7000 Acquisition and Analysis Software 2.0.2.
- **No paper describing this dataset was found**, so the dataset itself is the reference. Version 1 is a different
  37-colour release with an MC38 tumour; it was not used.
- **What we changed (CC BY asks for this):** files renamed, large files subsampled on loading. Values were not altered.

| Name here | Original name on figshare | figshare file ID | MB | MD5 |
|---|---|---|---|---|
| `4T1_Spleen.fcs` | `4T1 Spleen_Full stain.fcs` | [63967953](https://ndownloader.figshare.com/files/63967953) | 53.4 | `f91ef358803b54448ab82ec3a9232b47` |
| `4T1_Tumor.fcs` | `4T1 Tumor_Full stain.fcs` | [63967956](https://ndownloader.figshare.com/files/63967956) | 168.2 | `b1dd3ffeb6704ad754dfe7a90c2a18eb` |
| `E0771_Spleen.fcs` | `E0771 Spleen_Full stain unmixed.fcs-kopi` | [59895968](https://ndownloader.figshare.com/files/59895968) | 158.7 | `9e287b894703e0ec3ac0b86e0be90a51` |
| `E0771_Tumor.fcs` | `E0771 Tumor_ Full stain unmixed.fcs-kopi` | [59895971](https://ndownloader.figshare.com/files/59895971) | 171.0 | `276ec4e380ee4ab2d10094c2ef56ff8f` |

The checksums match figshare's, and `run_test.R` stops if they do not. The app rejects the `.fcs-kopi` ending until
the file is renamed. The data files are not in this repository.

**Suggested text for the paper** (not added to the manuscript): "Spectral data were 35-colour, unmixed FCS files from
4T1 and E0771 mouse tumours and spleens acquired on a Sony ID7000 (Hansen et al., 2026; figshare, version 3,
doi:10.6084/m9.figshare.28748966.v3; CC BY 4.0)."

## Results

![UMAPs, population percentages and agreement of each clustering method with manual gates](figure.png)

**a** UMAP of 20,000 live CD45+ cells per file. **b** Manual gates. **c** Agreement of the app's clusters with those gates.

| | 4T1 spleen | 4T1 tumour | E0771 spleen | E0771 tumour |
|---|---|---|---|---|
| Events in file | 296,743 | 955,852 | 922,883 | 1,017,688 |
| Events loaded | 296,743 | 477,926 | 461,442 | 339,230 |
| Live, single, CD45+ | 236,572 | 154,510 | 368,473 | 118,529 |
| B cells | 18.7% | 0.6% | 54.2% | 0.7% |
| CD4 T cells | 17.0% | 5.5% | 13.6% | 4.8% |
| CD8 T cells | 6.4% | 0.7% | 9.5% | 0.9% |
| Neutrophils | 27.7% | 32.1% | 2.8% | 3.8% |
| Other myeloid | 9.7% | 52.6% | 5.8% | 81.6% |
| Unassigned | 20.5% | 8.6% | 14.3% | 8.2% |
| FoxP3+ share of CD4 T cells | 15.9% | 48.1% | 10.5% | 68.7% |

**Works**
- All four files load, are recognised as spectral, and are correctly left uncompensated.
- The app's gate tree gives exactly the same cell counts as the same gates applied directly.
- FlowSOM, K-means and Phenograph agree well with the manual gates (mean F1 0.91-0.99), and so does Bonsai (0.91-0.97)
  except on the E0771 tumour (0.72).
- In the running app (4T1 spleen only): upload, live/dead filter, UMAP and FlowSOM worked, and the live/dead count matched
  the script. The fixes below were checked there too, except the tumour labels.
- The high neutrophil share in the 4T1 spleen fits the known leukemoid reaction in that model (duPre' and Hunter, 2007).

**Fixed**
- Quality control stopped with an error on all four files ("The argument second_fractionFR must be greater or equal to timestep").
  These files give time in seconds with decimals (`$TIMESTEP` = 1), and flowAI took that to mean whole seconds. `performQC()` now
  passes such times in 0.01 s units, so flowAI uses its normal 0.1 s bins. Files with finer units are handled as before.
- Tumour myeloid cells were labelled "B cells" in 4 of 12 FlowSOM clusters in each tumour. The rule was MHC-II high and CD3 low, a
  stand-in for panels without CD19 that was also used when CD19 was measured. It is now used only without CD19, and clusters positive
  for CD11b are never called B cells. All eight clusters are now "Unknown" and the main B cell cluster of each file that has one is still
  found. One small mixed cluster (E0771 spleen, 102 cells, 57% B cells) also became "Unknown".
- CD8 T cell clusters were labelled "Total T cells" in both spleens. The CD8 rule only looked for low CD4, a stand-in for panels without
  CD8. When CD8 is measured it now decides. One small cluster in each tumour (263 and 437 cells) also reads "CD8+ T cells" but is mixed:
  41% and 43% CD8 T cells by the manual gates, most of the rest unassigned. A label describes a cluster's average, not every cell.
- The QC summary table kept the old "Error" rows when a file was rerun with QC off. It now shows the latest run every time.
- After a failed QC the flowAI anomaly report could not be downloaded, although the message says to review it. It can be now, and the
  table shows how many events were flagged.

**Problems found in CytoGateR, not fixed**
1. **All four files are over the 10% quality control limit**, so with default settings they are still not analysed, now with a message
   giving the percentage: 25.7%, 27.4%, 29.0% and 24.7% (table order). Either raise "Max Anomalies" (30 lets all four through) or
   untick "Perform Quality Control".
2. **Bins of 1 s would be misleading.** On simulated steady recordings with whole-second times, flowAI's flow-rate check flagged
   27-53% of events at 200 s and 14-17% at 600 s, against 3-9% with 0.1 s bins. Files that really record only whole seconds still get 1 s
   bins, so treat their percentages with caution.
3. **No neutrophil, macrophage or dendritic cell labels exist**, so all myeloid clusters are "Unknown".
4. **DBSCAN's default settings fail here:** it treats 99.6-100% of cells as noise, and the app shows the noise as a normal cluster.

## How to read these numbers

- There is one sample per tissue, so differences between tissues or models are descriptive only.
- Quality control was off. On the events flowAI keeps, percentages move by at most 2.5 points, except in the E0771 spleen:
  B cells 54.2% to 59.5%, other myeloid 5.8% to 2.7%, neutrophils 2.8% to 1.0%.
- Live/dead and CD45 thresholds were set per file at density minima; the lineage thresholds are shared. They are ours, not the dataset
  authors', and no fluorescence-minus-one controls were available. CD19 is dim in the 4T1 spleen, so B cells there are
  probably undercounted and sit partly in "Unassigned".
- Clustering used 13 lineage markers. F1 leaves out unassigned cells and populations under 1%, and names each cluster after its
  commonest manual population, which favours methods with more clusters. The adjusted Rand index, in `clustering_methods.csv`,
  is lower because 12 or more clusters split 5 populations.
- Bonsai built its tree on 500 cells per file, so rare populations have few cells in it.

## Run it again

Download the four files, rename them as in the table, and from the project root run (about 6 minutes):

```
Rscript paper/spectral-test/run_test.R DATA_DIR
```

It writes `files.csv`, `populations.csv`, `clustering_methods.csv`, `cluster_labels.csv` and `figure.png`. Bonsai needs its
[setup](../../BONSAI_USER_SETUP_INSTRUCTIONS.md). Versions used: R 4.6.2, flowCore 2.26.0, flowWorkspace 4.26.0,
flowAI 1.44.0, FlowSOM 2.22.0, Rphenograph 0.99.1, uwot 0.2.5, dbscan 1.3.0.

## Other references

Details checked against Crossref on 2026-12-30.

- **OMIP-105**, the dataset this stands in for: DeNiro G, Que K, Fujimoto T, et al. (2024). OMIP-105: A 30-color full-spectrum flow
  cytometry panel to characterize the immune cell landscape in spleen and tumor within a syngeneic MC-38 murine colon carcinoma
  model. *Cytometry Part A* 105(9):659-665. <https://doi.org/10.1002/cyto.a.24886>. Data: FlowRepository FR-FCM-Z7MP.
- **OMIP-104:** Lambooij JM, Tak T, Zaldumbide A, Guigas B (2024). OMIP-104: A 30-color spectral flow cytometry panel for comprehensive
  analysis of immune cell composition and macrophage subsets in mouse metabolic organs. *Cytometry Part A* 105(7):493-500.
  <https://doi.org/10.1002/cyto.a.24845>. Data: FlowRepository FR-FCM-Z72W.
- **4T1 leukemoid reaction:** duPre' SA, Hunter KW (2007). Murine mammary carcinoma 4T1 induces a leukemoid reaction with splenomegaly:
  association with tumor-derived growth factors. *Experimental and Molecular Pathology* 82(1):12-24.
  <https://doi.org/10.1016/j.yexmp.2006.06.007>
- **flowAI:** Monaco G, Chen H, Poidinger M, et al. (2016). *Bioinformatics* 32(16):2473-2480. <https://doi.org/10.1093/bioinformatics/btw191>
- **FlowSOM:** Van Gassen S, Callebaut B, Van Helden MJ, et al. (2015). *Cytometry Part A* 87(7):636-645. <https://doi.org/10.1002/cyto.a.22625>
- **Phenograph:** Levine JH, Simonds EF, Bendall SC, et al. (2015). *Cell* 162(1):184-197. <https://doi.org/10.1016/j.cell.2015.05.047>
- **Bonsai:** de Groot DH, Morillo Leonardo SX, Pachkov M, van Nimwegen E (2026). *Nature Biotechnology*. <https://doi.org/10.1038/s41587-026-03220-2>
- **UMAP:** McInnes L, Healy J, Saul N, Großberger L (2018). *Journal of Open Source Software* 3(29):861. <https://doi.org/10.21105/joss.00861>
