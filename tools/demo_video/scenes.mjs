// Storyboard as data: one entry per scene of the spec (Section 4).
// `card: true` scenes are made in post-production (post.mjs), not in the browser.
// Captions are HTML; <b> renders highlighted.
import path from 'node:path';
import fs from 'node:fs';

const NS = 'raw_data';
const CL = 'raw_data-clustering';

async function clusterScene(d, { method, params, caption, tabs = ['Cluster Visualization'], busy, timeout }) {
  await d.scrollTo(`#${CL}-clusterMethod-selectized`);
  await d.caption(caption);
  await d.selectize(`${CL}-clusterMethod`, method);
  await d.waitVisible(`#${CL}-methodSpecificParametersUI .method-controls`);
  for (const [id, v] of params) await d.setNumber(`${CL}-${id}`, v);
  // Colour the plot by cluster; population labels stay in the Identified Populations tab.
  await d.check(`${CL}-showPopulationLabels`, false);
  await d.read(2500);
  await d.click(`#${CL}-runClustering`);
  await d.waitNote(`Cell clustering complete with ${method}`, { busy: busy ?? `Running ${method}`, timeout: timeout ?? 600000 });
  await d.scrollTo(`#${NS}-clusterAnalysisUI`);
  for (const t of tabs) {
    await d.tab(t, `#${NS}-clusterAnalysisUI`);
    if (t === 'Cluster Visualization') {
      await d.waitPlot(`${NS}-clusterPlot`);
      await d.read(800);
      d.files[`cluster_${method}`] = await d.shot(`cluster_${method}`, `#${NS}-clusterPlot`);
      await d.hover(`#${NS}-clusterPlot .nsewdrag`, 1500);
    } else if (t === 'Cluster Profiles') {
      await d.waitPlot(`${NS}-clusterHeatmap`);
    } else if (t === 'Cluster Statistics') {
      await d.waitVisible(`#${NS}-clusterStats tbody tr`);
    } else if (t === 'Identified Populations') {
      await d.waitVisible(`#${NS}-populationTable tbody tr`);
    } else if (t === 'Bonsai Tree') {
      await d.waitPlot(`${NS}-bonsaiTreePlot`);
      await d.scrollTo(`#${NS}-bonsaiTreePlot`);
      await d.read(1000);
      d.files.bonsai_tree = await d.shot('bonsai_tree', `#${NS}-bonsaiTreePlot`);
    }
    await d.read(2500);
  }
}

export const scenes = [
  { n: 0, id: 'title', title: 'Title', card: true },

  { n: 1, id: 'overview', title: 'The app at a glance', async run(d) {
    await d.caption('The tabs along the top follow the order of a typical analysis');
    for (const t of ['Data Upload & QC', 'Compensation', 'Interactive Gating', 'Analysis', 'Results & Export', 'Settings'])
      await d.hover(d.page.locator('.navbar-nav > li > a').filter({ hasText: t }).first(), 1100);
    await d.read(2500);
  } },

  { n: 2, id: 'load', title: 'Upload your data', async run(d) {
    await d.caption('Start in <b>Data Upload & QC</b>: click <b>Browse</b> and pick an FCS, CSV or TSV file');
    await d.hover('.alert-info:has-text("Tested limits")', 2500);
    await d.upload(`${NS}-fcsFile`, [d.paths.pbmc]);
    await d.waitVisible(`#${NS}-selectedMarkers-selectized`, { busy: 'Reading the file' });
    await d.caption('The app reads the marker names from your file');
    await d.read(2000);
    await d.caption('Click the marker box to <b>add the markers</b> you want to analyse');
    for (const m of ['CD45RA', 'CCR7']) await d.selectize(`${NS}-selectedMarkers`, m, { typeFilter: true });
    const n = await d.page.evaluate(id => document.getElementById(id).selectize.items.length, `${NS}-selectedMarkers`);
    if (n !== 7) throw new Error(`expected 7 markers selected, got ${n}`);
    await d.read(2500);
  } },

  { n: 3, id: 'transform', title: 'Check the settings', async run(d) {
    await d.caption('Keep the <b>arcsinh transform</b> on (cofactor 5) and choose how many events to analyse');
    await d.hover(`#${NS}-transform`, 1200);
    await d.hover(`#${NS}-cofactor`, 1200);
    await d.hover(`#${NS}-nEvents`, 1500);
    await d.read(2500);
  } },

  { n: 4, id: 'dimred_setup', title: 'Pick the plots', async run(d) {
    await d.scrollTo(`#${NS}-methods`);
    await d.caption('Tick the 2D maps you want: <b>t-SNE, UMAP, PCA</b> or <b>MDS</b>');
    await d.checkGroup(`${NS}-methods`, 'PCA', true);
    await d.waitVisible(`#${NS}-pca_components`);
    await d.read(3500);
  } },

  { n: 5, id: 'qc_setup', title: 'Turn on quality control', async run(d) {
    await d.scrollTo(`#${NS}-performQC`);
    await d.caption('Leave <b>Perform QC</b> ticked: the app finds and removes bad events for you');
    await d.hover(`#${NS}-performQC`, 1500);
    await d.hover(`#${NS}-maxAnomalies`, 1500);
    await d.read(4000);
  } },

  { n: 6, id: 'run', title: 'Run the analysis', async run(d) {
    await d.scrollTo(`#${NS}-run`);
    await d.caption('Click <b>Run Analysis</b> and wait for the "Analysis complete" message');
    await d.click(`#${NS}-run`);
    await d.waitNote('Analysis complete.', { busy: 'Running QC and the 2D maps' });
    await d.read(1500);
  } },

  { n: 7, id: 'qc_results', title: 'Read the QC results', async run(d) {
    await d.page.evaluate(() => window.scrollTo({ top: 0, behavior: 'smooth' }));
    await d.waitFor('QC banner updated', t => d.page.waitForFunction(
      id => { const b = document.getElementById(id); return b && b.innerText.trim() && !/not run yet/i.test(b.innerText); },
      `${NS}-qcStatusBanner`, { timeout: Math.min(t, 90000) }));
    await d.waitVisible(`#${NS}-qcSummaryTable tbody tr`);
    await d.caption('Scroll up to the <b>QC Summary</b>: how many events were kept and how many removed');
    await d.hover(`#${NS}-qcStatusBanner`, 2500);
    await d.hover(`#${NS}-qcSummaryTable tbody tr`, 3500);
    await d.caption('A green <b>Pass</b> means the check found few problems in your file');
    await d.read(3500);
    await d.caption('Click <b>Download QC Report</b> for the full details');
    await d.hover(`#${NS}-downloadQCReport`, 3000);
  } },

  { n: 8, id: 'embeddings', title: 'Explore the 2D maps', async run(d) {
    await d.caption('Switch between the <b>t-SNE, UMAP</b> and <b>PCA</b> tabs. Hover, zoom or save any plot');
    for (const [t, id] of [['t-SNE', 'tsnePlot'], ['UMAP', 'umapPlot'], ['PCA', 'pcaPlot']]) {
      await d.tab(t);
      await d.waitPlot(`${NS}-${id}`);
      await d.hover(`#${NS}-${id} .nsewdrag`, 2500);
    }
  } },

  { n: 9, id: 'kmeans', title: 'Cluster with K-means', async run(d) {
    await clusterScene(d, {
      method: 'K-means', params: [['numClusters', 8]],
      caption: 'Scroll to <b>Clustering</b>, choose <b>K-means</b>, set the number of clusters, click <b>Run Clustering</b>',
      tabs: ['Cluster Visualization'] });
    await d.caption('Each colour is one cluster. The tabs below show more about each one');
    for (const [t, sel] of [['Cluster Profiles', `${NS}-clusterHeatmap`], ['Cluster Statistics', `#${NS}-clusterStats tbody tr`],
                            ['Identified Populations', `#${NS}-populationTable tbody tr`]]) {
      await d.tab(t, `#${NS}-clusterAnalysisUI`);
      if (sel.startsWith('#')) await d.waitVisible(sel); else await d.waitPlot(sel);
      await d.caption({ 'Cluster Profiles': '<b>Cluster Profiles</b>: marker levels in each cluster',
                        'Cluster Statistics': '<b>Cluster Statistics</b>: size and share of each cluster',
                        'Identified Populations': '<b>Identified Populations</b>: the app names each cluster from its markers' }[t]);
      await d.read(3000);
    }
  } },

  { n: 10, id: 'dbscan', title: 'Try DBSCAN', run: d => clusterScene(d, {
    method: 'DBSCAN', params: [['dbscanEps', 0.3], ['dbscanMinPts', 10]],
    caption: 'Try another method: <b>DBSCAN</b> groups dense areas and marks scattered cells as noise' }) },

  { n: 11, id: 'flowsom', title: 'Try FlowSOM', run: d => clusterScene(d, {
    method: 'FlowSOM', params: [['som_xdim', 6], ['som_ydim', 6], ['som_clusters', 12]],
    caption: '<b>FlowSOM</b>: a standard choice for cytometry. Set the grid size and the number of clusters',
    tabs: ['Cluster Visualization'] }) },

  { n: 12, id: 'phenograph', title: 'Try PhenoGraph', run: d => clusterScene(d, {
    method: 'Phenograph', params: [['phenoK', 30]],
    caption: '<b>PhenoGraph</b>: links each cell to its 30 closest neighbours and finds communities' }) },

  { n: 13, id: 'bonsai', title: 'Try Bonsai', async run(d) {
    await clusterScene(d, {
      method: 'Bonsai', params: [['bonsaiClusters', 8], ['bonsaiCells', 5000]],
      caption: '<b>Bonsai</b> builds a family tree of the cells, then cuts it into clusters. Set the number of cells to use',
      busy: 'Bonsai: building the tree on 5,000 cells',
      timeout: 2.5 * 3600 * 1000,
      tabs: ['Cluster Visualization', 'Bonsai Tree'] });
    await d.caption('In the <b>Bonsai Tree</b> tab, each dot is one cell, coloured by its cluster');
    await d.read(4000);
  } },

  { n: 14, id: 'compare', title: 'Five methods compared', card: true },

  { n: 15, id: 'populations', title: 'Name and merge clusters', async run(d) {
    await d.scrollTo(`#${NS}-clusterAnalysisUI`);
    await d.tab('Identified Populations', `#${NS}-clusterAnalysisUI`);
    await d.waitVisible(`#${NS}-populationTable tbody tr`);
    await d.caption('Check the population names and their <b>confidence</b> scores');
    await d.hover(`#${NS}-populationTable tbody tr`, 3500);
    await d.caption('Two clusters are the same cell type? Click <b>Merge Similar Clusters</b>, tick them and name the result');
    await d.click(`#${CL}-showMergeModal`);
    await d.waitVisible('.modal-dialog');
    const boxes = d.page.locator('.modal-dialog input[type=checkbox]');
    for (let i = 0; i < Math.min(2, await boxes.count()); i++) await d.hover(boxes.nth(i).locator('xpath=..'), 800);
    await d.hover(`#${NS}-mergedClusterName`, 1500);
    await d.read(1500);
    await d.click(d.page.locator('.modal-footer button').filter({ hasText: 'Cancel' }));
    await d.page.locator('.modal-dialog').waitFor({ state: 'hidden', timeout: 10000 });
    await d.read(1000);
  } },

  { n: 16, id: 'heatmaps', title: 'See where each marker is', async run(d) {
    await d.tab('Marker Heatmaps');   // the embedding tabset; PCA is the open tab after scene 8
    await d.caption('Open <b>Marker Heatmaps</b> and pick a marker to see where it is high on the map');
    await d.selectize(`${NS}-heatmapMarker`, 'CD19', { typeFilter: true });
    await d.waitPlot(`${NS}-markerHeatmapPlotStatic`);
    await d.read(3000);
    await d.caption('Click <b>Fast Grid View</b> to see every marker at once');
    await d.click(`#${NS}-generateAllHeatmapsFast`);
    await d.waitFor('fast grid rendered', t => d.page.waitForFunction(
      id => document.querySelectorAll(`#${id} img`).length >= 7, `${NS}-ultraFastGrid`, { timeout: t }));
    // Grid: 2 panels per row, 500 px each. Start at its top and step down a row at a time.
    await d.page.evaluate(id => document.getElementById(id).scrollIntoView({ block: 'start', behavior: 'smooth' }), `${NS}-ultraFastGrid`);
    await d.read(3000);
    for (let i = 0; i < 2; i++) {
      await d.page.evaluate(() => window.scrollBy({ top: 520, behavior: 'smooth' }));
      await d.read(2500);
    }
  } },

  { n: 17, id: 'compensation', title: 'Compensate for spillover', async run(d) {
    const C = 'compensation';
    const ctrl = { 'FITC-A': 'SingleStain_CD3_FITC.fcs', 'PE-A': 'SingleStain_CD4_PE.fcs',
                   'APC-A': 'SingleStain_CD8_APC.fcs', 'BV421-A': 'SingleStain_CD19_BV421.fcs' };
    const files = ['Unstained.fcs', ...Object.values(ctrl), 'Sample_stained.fcs'].map(f => path.join(d.paths.comp, f));
    await d.navTab('Compensation');
    await d.caption('In <b>Compensation</b>, upload your unstained control, single-stain controls and samples together');
    await d.upload(`${C}-fcs_files`, files);
    await d.waitVisible(`button[data-id="${C}-unstained_file"]`, { busy: 'Reading 6 FCS files' });
    await d.read(1500);
    await d.caption('Choose which file is the <b>unstained control</b>');
    await d.picker(`${C}-unstained_file`, 'Unstained.fcs');
    await d.caption('For each colour channel, choose its <b>single-stain control</b>');
    for (const [ch, f] of Object.entries(ctrl)) await d.selectize(`${C}-control_${ch}`, f);
    await d.scrollTo(`#${C}-validate_assignment`);
    await d.caption('Click <b>Validate File Assignment</b>');
    await d.read(1500);
    await d.click(`#${C}-validate_assignment`);
    await d.waitNote('Successfully assigned');
    await d.read(2000);
    await d.tab('🧮 Compensation');
    await d.caption('Go to the <b>Compensation</b> sub-tab and click <b>Compute Spillover Matrix</b>');
    await d.click(`#${C}-compute_matrix`);
    await d.waitNote('Spillover matrix computed successfully', { busy: 'Computing spillover matrix' });
    await d.waitVisible(`#${C}-matrix_editor tbody tr`);
    const m = await d.page.locator(`#${C}-matrix_editor tbody`).innerText();
    d.note(`matrix: ${m.replace(/\s+/g, ' ')}`);
    await d.caption('The matrix shows how much each colour leaks into the others. Tick <b>Enable editing</b> to adjust it');
    await d.hover(`#${C}-matrix_editor tbody tr`, 3500);
    await d.hover(`#${C}-enable_editing`, 1500);
    await d.tab('📊 Quality Control');
    await d.caption('In <b>Quality Control</b>, click <b>Run QC Analysis</b> to compare before and after');
    await d.click(`#${C}-run_qc`);
    await d.waitNote('QC analysis completed', { busy: 'Running compensation QC' });
    await d.waitPlot(`${C}-before_after_plots`);
    await d.scrollTo(`#${C}-before_after_plots`);
    await d.read(3500);
    await d.tab('💾 Export');
    await d.caption('In <b>Export</b>, download the compensated files, the matrix, or save the whole session');
    // The app compensates automatically once the matrix exists; use the button only if it has not.
    const ready = await d.page.waitForFunction(id => /ready/.test(document.getElementById(id)?.innerText || ''),
      `${C}-compensation_file_status`, { timeout: 20000 }).then(() => true, () => false);
    if (!ready) {
      await d.click(`#${C}-generate_compensated`);
      await d.waitNote('Successfully generated', { busy: 'Compensating the stained sample' });
    }
    await d.hover(`#${C}-compensation_file_status`, 2000);
    await d.hover(`#${C}-download_compensated_fcs`, 1500);
    await d.hover(`#${C}-download_matrix_csv`, 1200);
    await d.hover(`#${C}-save_session`, 1500);
  } },

  { n: 18, id: 'gating', title: 'Draw a gate', async run(d) {
    const G = 'gating';
    await d.navTab('Interactive Gating');
    await d.caption('<b>Interactive Gating</b> uses the file you loaded in the first tab');
    await d.waitPlot(`${G}-static_plot`, { busy: 'Preparing the gating plot' });
    await d.caption('Choose the two channels to plot: here <b>FSC-A</b> against <b>SSC-A</b>');
    await d.select(`${G}-x_channel`, 'FSC-A');
    await d.select(`${G}-y_channel`, 'SSC-A');
    await d.waitIdle();
    await d.waitPlot(`${G}-static_plot`);
    await d.read(1500);
    await d.caption('Pick a gate shape (<b>Polygon</b>), type a population name, then click <b>Start Gating</b>');
    await d.hover(`#${G}-gate_type-selectized`, 1200);
    await d.setText(`${G}-population_name`, 'Lymphocytes');
    await d.click(`#${G}-start_gating`);
    await d.waitNote('Gating mode activated');
    await d.caption('Click on the plot around the cells you want. Here: the <b>lymphocytes</b>');
    // Data coordinates of the polygon, mapped to screen pixels with the plot's own coordmap.
    const poly = [[1050, 250], [2500, 200], [2650, 800], [2100, 1050], [1150, 950]];
    const pts = await d.page.evaluate(([id, poly]) => {
      const el = document.getElementById(id); const img = el.querySelector('img');
      // Shiny keeps each output's last value; a renderPlot value carries its coordmap.
      const vals = window.Shiny?.shinyapp?.$values; const v = vals?.get ? vals.get(id) : vals?.[id];
      const cm = v?.coordmap;
      if (!cm || !cm.panels) return { err: 'no coordmap', keys: Object.keys(v || {}) };
      const p = cm.panels[0], r = p.range, dm = p.domain;
      // range is in image pixels (pixel ratio included); scale to on-screen CSS pixels.
      const sx = img.clientWidth / img.naturalWidth, sy = img.clientHeight / img.naturalHeight;
      const b = img.getBoundingClientRect();
      return { domain: dm, pts: poly.map(([x, y]) => [
        b.left + sx * (r.left + (x - dm.left) / (dm.right - dm.left) * (r.right - r.left)),
        b.top + sy * (r.top + (dm.top - y) / (dm.top - dm.bottom) * (r.bottom - r.top))]) };
    }, [`${G}-static_plot`, poly]);
    d.note(`gating coordmap: ${JSON.stringify(pts)}`);
    if (!pts.pts) throw new Error(`no coordmap for the gating plot: ${JSON.stringify(pts)}`);
    for (const [x, y] of pts.pts) {
      await d.moveTo(x, y);
      await d.page.waitForTimeout(250);
      await d.page.mouse.down(); await d.page.mouse.up();
      await d.read(900);
    }
    await d.waitNote('Ready to save gate');
    await d.caption('Click <b>Save Gate</b>');
    await d.click(`#${G}-save_gate`);
    await d.waitNote('saved successfully', { busy: 'Applying the gate' });
    await d.caption('The new population appears in the <b>Gating Hierarchy</b> with its cell count and percentage');
    await d.scrollTo(`#${G}-hierarchy_tree`);
    await d.read(2500);
    await d.waitVisible(`#${G}-population_table tbody tr`);
    await d.hover(`#${G}-population_table tbody tr`, 2500);
    await d.caption('Export your gates, or save them as a <b>template</b> to reuse on the next sample');
    await d.hover(`#${G}-export_gates`, 1500);
    // The "Gating Templates" box starts collapsed: open it with its own +/- button.
    const tbox = d.page.locator('.box').filter({ has: d.page.locator(`#${G}-save_template`) }).first();
    await d.click(tbox.locator('[data-widget="collapse"]').first(), { pauseAfter: 800 });
    await d.hover(`#${G}-save_template`, 2500);
  } },

  { n: 19, id: 'batch', title: 'Compare several samples', async run(d) {
    const B = 'batch_analysis';
    await d.navTab('Analysis');
    await d.caption('To compare samples, open <b>Analysis</b>. First set <b>Group Samples By</b> to <b>Filename Pattern</b>');
    // Pattern grouping is applied as files are added, so set it first.
    await d.select(`${B}-groupingVariable`, 'Filename Pattern');
    await d.waitVisible(`#${B}-patternControl`);
    await d.hover(`#${B}-patternControl`, 1200);
    await d.hover(`#${B}-patternTreated`, 1200);
    const files = ['PBMC_control_rep1.fcs', 'PBMC_control_rep2.fcs', 'PBMC_treated_rep1.fcs', 'PBMC_treated_rep2.fcs']
      .map(f => path.join(d.paths.batch, f));
    await d.caption('Upload all your sample files at once');
    await d.upload(`${B}-batchFile`, files);
    await d.waitNote('Added 4 sample');
    await d.waitVisible(`#${B}-batchSampleTable tbody tr`);
    await d.caption('Files with "control" or "treated" in the name are grouped for you');
    await d.hover(`#${B}-batchSampleTable tbody tr`, 3000);
    await d.waitVisible(`#${B}-batchSelectedMarkers-selectized`);
    await d.caption('Set the number of events per sample, then click <b>Run Batch Analysis</b>');
    await d.setNumber(`${B}-batchEvents`, 3000);
    await d.scrollTo(`#${B}-runBatchAnalysis`);
    await d.click(`#${B}-runBatchAnalysis`);
    await d.waitNote('Batch analysis complete for', { busy: 'Analysing 4 samples', timeout: 1800000 });
    await d.tab('Sample Visualization');
    await d.caption('<b>Sample Visualization</b>: look at one sample at a time');
    await d.waitPlot(`${B}-sampleDimensionalityPlot`);
    await d.read(2500);
    await d.tab('Control vs Treated Comparison');
    await d.caption('<b>Control vs Treated</b>: one control and one treated sample side by side');
    await d.waitPlot(`${B}-controlSamplePlot`);
    await d.waitPlot(`${B}-treatedSamplePlot`);
    await d.read(4000);
    await d.tab('Cluster Comparison Analysis');
    await d.caption('<b>Cluster Comparison</b>: which clusters match between the groups, and which markers define them');
    await d.waitPlot(`${B}-clusterMappingHeatmap`);
    await d.scrollTo(`#${B}-clusterMappingHeatmap`);
    await d.read(3500);
  } },

  { n: 20, id: 'export', title: 'Download your results', async run(d) {
    await d.navTab('Data Upload & QC');
    await d.scrollTo(`#${NS}-downloadClusterTable`);
    await d.caption('Back in <b>Data Upload & QC</b>: <b>Download Cluster Data</b> saves a table of your clusters');
    d.files.cluster_csv = await d.download(`#${NS}-downloadClusterTable`, 'cluster_results.csv');
    await d.read(2000);
    await d.caption('<b>Download Processed Data</b> saves every cell with its cluster and population');
    d.files.processed_csv = await d.download(`#${NS}-downloadProcessedData`, 'processed_data.csv');
    await d.read(2500);
    for (const f of [d.files.cluster_csv, d.files.processed_csv]) {
      const head = fs.readFileSync(f, 'utf8').split('\n', 1)[0];
      if (!/Cluster/.test(head)) throw new Error(`${path.basename(f)} has no Cluster column: ${head}`);
      d.note(`${path.basename(f)}: ${head.slice(0, 160)}`);
    }
    await d.navTab('Results & Export');
    await d.caption('In <b>Results & Export</b>, upload that file to get statistics for each population');
    await d.upload('processed_data-cleanedFile', [d.files.processed_csv]);
    await d.waitVisible('#processed_data-preview tbody tr', { busy: 'Reading the CSV' });
    await d.read(2500);
    await d.caption('Choose <b>Summary Statistics</b> and click <b>Run Analysis</b>');
    await d.select('processed_data-analysis_type', 'Summary Statistics');
    await d.picker('processed_data-selected_markers', ['CD4-PE', 'CD8-APC', 'CD19-BV421']);
    await d.waitVisible('#processed_data-selected_treatment-selectized');   // group column; Population is picked by default
    const group = await d.page.evaluate(() => document.getElementById('processed_data-selected_treatment').value);
    if (group !== 'Population') await d.selectize('processed_data-selected_treatment', 'Population');
    await d.click('#processed_data-run_cleaned');
    await d.waitNote('Analysis complete', { busy: 'Summary statistics' });
    await d.tab('Summary Statistics');
    await d.waitVisible('#processed_data-summary_table tbody tr');
    await d.caption('You get the mean, spread and range of each marker in each population');
    await d.hover('#processed_data-summary_table tbody tr', 3000);
  } },

  { n: 21, id: 'settings', title: 'Adjust the plots', async run(d) {
    await d.navTab('Settings');
    // D1: stay on the plot settings, below the methods table.
    await d.scrollTo('#settings-global_font_size');
    await d.caption('In <b>Settings</b>, change plot size, font and point size, then click <b>Apply Settings to All Plots</b>');
    await d.hover('#settings-global_plot_width', 1000);
    await d.hover('#settings-global_font_size', 1000);
    await d.hover('#settings-global_point_size', 1000);
    await d.click('#settings-apply_plot_settings');
    await d.read(3000);
  } },

  { n: 22, id: 'end', title: 'End card', card: true },
];
