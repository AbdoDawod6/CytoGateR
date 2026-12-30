# Section 3.4: replacement text

OMIP-014 is not used: its files are only on FlowRepository (FR-FCM-ZZ2L), which could not be reached
on 2026-12-28, and the Internet Archive has the page but not the files. This is a real, open dataset
of the same kind (HIV-vaccine recipients, peptide-stimulated T cells).

## 3.4. Application to a public HIV-vaccine T-cell dataset

We used a public 24-colour dataset of PBMCs from HIV-vaccine recipients (Liu et al., Zenodo,
doi:10.5281/zenodo.22994607, CC BY 4.0) to examine how functional marker profiles varied within CD4+
and CD8+ T-cell populations. We processed 11 files from five participants. Quality control flagged 57%
of events in one file (1R045, PMA/ionomycin), which was excluded. The remaining 10 files came from four
participants and four conditions: unstimulated (n = 4), HIV-1 Env peptides (n = 3), HIV-1 Gag peptides
(n = 1) and PMA/ionomycin (n = 2). They contained 4,107,216 acquired events. After quality control,
compensation and removal of nonviable events, the gating sequence identified singlets, lymphocytes,
CD3+ T cells and their CD4+ and CD8+ subsets (Figure 7a; Table S1). The panel has no CD14, so monocytes
were excluded by scatter and by the CD3 gate. In unstimulated and peptide-stimulated files, CD4+ cells
were 36.0-65.4% and CD8+ cells 29.5-53.8% of CD3+ T cells.

We measured CD154, IFN-γ, TNF and IL-2. A cell was positive for a marker above the 99.9th percentile of
the unstimulated samples. In all three participants with both conditions, Env stimulation increased the
share of CD4+ T cells positive for two or more markers: 0.72% (732/101,243) against 0.02% (18/75,915)
unstimulated in 1R059, 0.61% (373/60,994) against 0.03% (18/58,756) in 1R069, and 0.08% (44/56,196)
against 0.02% (12/48,199) in 1R064 (Figure 7e). Gag stimulation, available for 1R064 only, gave 0.02%
(14/58,963). CD8+ responses to peptides were at most 0.10%.

For 1R059, the participant with the strongest Env response, we sampled 50,000 of the 101,243 CD4+ T cells and applied UMAP and
FlowSOM to ten markers. FlowSOM placed 329 cells (0.66%) in one cluster with high IFN-γ, TNF and IL-2,
low CD45RA and high CD95, consistent with memory cells (Figure 7b-d). Of these, 328 were positive for
two or more markers by manual gating, or 89% of the 370 such cells in the sample. The same settings gave
a matching cluster in 1R069 (271 cells, 261 of them multifunctional) and none in the unstimulated sample
of 1R059. Clustering and manual gating used the same markers, so this agreement is not an independent
validation. The comparison is descriptive: no statistical test was applied.

## Figure 7 legend

**Figure 7. Env-specific CD4+ T cells in a public HIV-vaccine dataset.** (a) Gating of participant 1R059
after HIV-1 Env stimulation; percentages are of the previous gate, and CD3, CD4 and CD8 are on a
biexponential scale. (b) UMAP of 50,000 CD4+ T cells with the FlowSOM clusters numbered. (c) The same UMAP
coloured by CD154, IFN-γ, TNF and IL-2. (d) Mean z-score of each marker per cluster. (e) CD4+ T cells
positive for two or more of CD154, IFN-γ, TNF and IL-2, by participant and condition. UMAP used 15
neighbours. FlowSOM used a 6 × 6 grid and 12 metaclusters. Both used CD154, IFN-γ, TNF, IL-2, IL-21, CD69,
CD137, OX40, CD45RA and CD95. Values were arcsinh-transformed (cofactor 150) and scaled; the seed was 123.

## Table S1. Events after each gate

CD4+ and CD8+ percentages are of CD3+ T cells.

| File | Acquired | After QC | Viable | Singlets | Lymphocytes | CD3+ | CD4+ (%) | CD8+ (%) |
|---|---|---|---|---|---|---|---|---|
| 1R004-56W-DMSO | 477,032 | 459,161 | 73,344 | 57,822 | 41,625 | 28,613 | 16,605 (58.0) | 9,008 (31.5) |
| 1R004-56W-PMA | 503,804 | 487,423 | 40,437 | 36,988 | 30,797 | 23,436 | 5,550 (23.7) | 7,046 (30.1) |
| 1R059-68W-DMSO | 255,462 | 224,930 | 197,694 | 179,528 | 160,650 | 116,111 | 75,915 (65.4) | 34,226 (29.5) |
| 1R059-68W-ENV | 316,752 | 289,642 | 246,202 | 231,533 | 212,204 | 155,788 | 101,243 (65.0) | 47,088 (30.2) |
| 1R064-56W-DMSO | 395,172 | 343,646 | 237,543 | 173,980 | 148,637 | 94,409 | 48,199 (51.1) | 39,667 (42.0) |
| 1R064-56W-ENV | 510,401 | 445,730 | 291,623 | 201,449 | 174,330 | 110,101 | 56,196 (51.0) | 46,100 (41.9) |
| 1R064-56W-GAG | 485,048 | 427,856 | 289,847 | 207,205 | 179,449 | 113,565 | 58,963 (51.9) | 46,725 (41.1) |
| 1R064-56W-PMA | 295,567 | 268,566 | 101,061 | 90,213 | 80,239 | 58,412 | 2,415 (4.1) | 21,177 (36.3) |
| 1R069-56W-DMSO | 442,113 | 388,534 | 286,117 | 221,248 | 193,510 | 162,988 | 58,756 (36.0) | 87,039 (53.4) |
| 1R069-56W-ENV | 425,865 | 379,661 | 274,452 | 224,722 | 199,351 | 168,055 | 60,994 (36.3) | 90,416 (53.8) |

- 1R045-68W-PMA (217,085 events) was excluded by quality control.
- PMA makes T cells take CD4 off their surface, so CD4+ percentages after PMA are too low.
- Only 16% of 1R004's unstimulated events and 8% of its PMA events were viable.

## Reproduce

`run_analysis.R` (about 3 minutes) calls CytoGateR's own functions on the raw files and writes
`gate_counts.csv`, `functional_responses.csv`, `clusters.csv` and `figure7.png`. Non-default settings:
QC limit 15% (default 10%), arcsinh cofactor 150 (default 5, which suits mass cytometry), 50,000 events,
and the depositors' compensation matrix instead of the one stored in the files.
