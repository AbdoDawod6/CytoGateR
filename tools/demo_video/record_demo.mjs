// Drives the running CytoGateR app (http://127.0.0.1:4848) through the storyboard
// in scenes.mjs and records it with Playwright (Microsoft Edge, 1920x1080).
//
//   node record_demo.mjs            full recording -> out/raw/*.webm + out/scene_log.json
//   node record_demo.mjs --dry      no video; screenshot per scene -> out/dry/
//   node record_demo.mjs --dry --until 9   stop after scene 9
//
// Waits are on anchors (notifications, rendered plots), never fixed sleeps for
// computation. Fixed pauses are only reading time for captions.
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { scenes } from './scenes.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '..', '..');
const OUT = path.join(HERE, 'out');
const args = process.argv.slice(2);
const DRY = args.includes('--dry');
const UNTIL = args.includes('--until') ? Number(args[args.indexOf('--until') + 1]) : Infinity;
// --skip 13,15  skip scenes (development only: the final recording runs every scene)
const SKIP = new Set(args.includes('--skip') ? String(args[args.indexOf('--skip') + 1]).split(',').map(Number) : []);
const URL = process.env.CYTOGATER_URL || 'http://127.0.0.1:4848';
const READ_SCALE = DRY ? 0.15 : 1;            // dry runs skip most reading time

const W = 1920, H = 1080;

class SceneError extends Error {}

class Driver {
  constructor(page, t0) {
    this.page = page; this.t0 = t0;
    this.x = W / 2; this.y = H / 2;
    this.log = []; this.scene = null;
    this.files = {};
  }
  now() { return Date.now() - this.t0; }

  // ---------------------------------------------------------------- overlay
  async caption(html) { await this.page.evaluate(h => window.__demo?.caption(h), html); }
  async chapter(text) { await this.page.evaluate(t => window.__demo?.chapter(t), text); }
  async read(ms) { await this.page.waitForTimeout(Math.round(ms * READ_SCALE)); }
  async say(html, ms = 3500) { await this.caption(html); await this.read(ms); }

  // ---------------------------------------------------------------- cursor
  async moveTo(x, y, steps) {
    const dist = Math.hypot(x - this.x, y - this.y);
    const n = steps ?? Math.max(8, Math.min(40, Math.round(dist / 25)));
    await this.page.mouse.move(x, y, { steps: DRY ? 2 : n });
    this.x = x; this.y = y;
  }
  async locate(target) {
    const loc = typeof target === 'string' ? this.page.locator(target).first() : target;
    await loc.waitFor({ state: 'visible', timeout: 30000 });
    await loc.evaluate(el => el.scrollIntoView({ block: 'center', inline: 'nearest', behavior: 'instant' }));
    await this.page.waitForTimeout(150);
    const box = await loc.boundingBox();
    if (!box) throw new SceneError(`no box for ${target}`);
    return { loc, box };
  }
  async hover(target, ms = 600) {
    const { box } = await this.locate(target);
    await this.moveTo(box.x + box.width / 2, box.y + box.height / 2);
    await this.read(ms);
  }
  async click(target, { pauseAfter = 400, offset } = {}) {
    const { box } = await this.locate(target);
    const x = box.x + (offset ? offset[0] : box.width / 2);
    const y = box.y + (offset ? offset[1] : box.height / 2);
    await this.moveTo(x, y);
    await this.page.waitForTimeout(DRY ? 30 : 180);
    await this.page.mouse.down(); await this.page.mouse.up();
    await this.page.waitForTimeout(DRY ? 50 : pauseAfter);
  }
  async tab(text, scope = 'body') {
    const loc = this.page.locator(`${scope} a[data-toggle="tab"]:visible, ${scope} a[data-bs-toggle="tab"]:visible`)
      .filter({ hasText: new RegExp(`^\\s*${text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\s*$`) }).first();
    await this.click(loc, { pauseAfter: 700 });
  }
  async navTab(text) {
    const loc = this.page.locator('.navbar-nav > li > a').filter({ hasText: text }).first();
    await this.click(loc, { pauseAfter: 900 });
    await this.page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' }));
  }
  async scrollTo(target) { await this.locate(target); await this.page.waitForTimeout(300); }

  // ---------------------------------------------------------------- inputs
  async setNumber(id, value) {
    await this.click(`#${id}`, { pauseAfter: 100 });
    await this.page.keyboard.press('Control+A');
    await this.page.keyboard.type(String(value), { delay: DRY ? 0 : 90 });
    await this.page.keyboard.press('Tab');
    await this.page.waitForTimeout(DRY ? 100 : 500);
  }
  async setText(id, value) { await this.setNumber(id, value); }
  async check(id, on = true) {
    const box = this.page.locator(`#${id}`);
    if ((await box.isChecked()) !== on) await this.click(box.locator('xpath=..'));
  }
  async checkGroup(id, label, on = true) {
    const input = this.page.locator(`#${id} input[value="${label}"]`);
    if ((await input.isChecked()) !== on) await this.click(input.locator('xpath=..'));
  }
  // selectize single/multi: open the control, click the option, so the dropdown shows on screen.
  async selectize(id, optionText, { typeFilter = false } = {}) {
    // Click the typing box (not a selected chip), optionally type to filter, click the option.
    const typing = this.page.locator(`#${id}-selectized`);
    await this.click(typing, { pauseAfter: 500 });
    if (typeFilter) {
      await this.page.keyboard.type(optionText, { delay: DRY ? 0 : 80 });
      await this.page.waitForTimeout(400);
    }
    const opt = typing.locator('xpath=ancestor::div[contains(@class,"selectize-control")]')
      .locator('.selectize-dropdown .option').filter({ hasText: optionText }).first();
    try {
      await opt.waitFor({ state: 'visible', timeout: 5000 });
      const box = await opt.boundingBox();
      await this.moveTo(box.x + Math.min(box.width / 2, 120), box.y + box.height / 2);
      await this.page.waitForTimeout(DRY ? 30 : 180);
      await this.page.mouse.down(); await this.page.mouse.up();
      await this.page.waitForTimeout(DRY ? 50 : 400);
    } catch (e) {
      // Fallback: selectize's own API, so multi-selects keep their other items.
      this.note(`selectize fallback for ${id}=${optionText}: ${e.message.split('\n')[0]}`);
      const ok = await this.page.evaluate(([i, label]) => {
        const s = document.getElementById(i)?.selectize; if (!s) return false;
        const hit = Object.values(s.options).find(o => String(o[s.settings.labelField]).includes(label) || String(o[s.settings.valueField]) === label);
        if (!hit) return false;
        s.addItem(hit[s.settings.valueField]); return true;
      }, [id, optionText]);
      if (!ok) throw new SceneError(`selectize ${id}: no option "${optionText}"`);
    }
    await this.page.keyboard.press('Escape');
    await this.page.waitForTimeout(300);
  }
  // shinyWidgets::pickerInput (bootstrap-select)
  async picker(id, optionTexts) {
    const btn = this.page.locator(`button[data-id="${id}"]`);
    await this.click(btn, { pauseAfter: 500 });
    for (const t of [].concat(optionTexts)) {
      const opt = this.page.locator('.bootstrap-select.show .dropdown-menu li a, .bootstrap-select.open .dropdown-menu li a')
        .filter({ hasText: t }).first();
      await this.click(opt, { pauseAfter: 350 });
    }
    if (await this.page.locator('.bootstrap-select.show, .bootstrap-select.open').count())
      await this.page.keyboard.press('Escape');
    await this.page.waitForTimeout(400);
  }
  async select(id, valueOrLabel) {
    // Plain <select> (selectize=FALSE) or selectize, whichever the page has.
    const isSelectize = await this.page.locator(`#${id}-selectized`).count();
    if (isSelectize) return this.selectize(id, valueOrLabel);
    await this.click(`#${id}`, { pauseAfter: 200 });
    await this.page.locator(`#${id}`).selectOption({ label: valueOrLabel }).catch(() =>
      this.page.locator(`#${id}`).selectOption(valueOrLabel));
    await this.page.waitForTimeout(400);
  }
  // Click a download button and save the file under out/downloads/.
  async download(target, name) {
    const dir = path.join(OUT, 'downloads');
    fs.mkdirSync(dir, { recursive: true });
    const [dl] = await Promise.all([
      this.page.waitForEvent('download', { timeout: 60000 }),
      this.click(target, { pauseAfter: 300 }),
    ]);
    const file = path.join(dir, name ?? dl.suggestedFilename());
    await dl.saveAs(file);
    if (dl.failure && await dl.failure()) throw new SceneError(`download failed: ${await dl.failure()}`);
    return file;
  }
  async upload(buttonInputId, files) {
    // Click the visible "Browse" button; Playwright catches the file chooser, so no OS dialog.
    const btn = this.page.locator(`#${buttonInputId}`).locator('xpath=ancestor::label[1]');
    const [chooser] = await Promise.all([
      this.page.waitForEvent('filechooser', { timeout: 15000 }),
      this.click(btn, { pauseAfter: 100 }),
    ]);
    await chooser.setFiles(files);
  }

  // ---------------------------------------------------------------- waits
  async waitFor(label, fn, { timeout = 600000, busy = null } = {}) {
    const start = this.now();
    if (busy) await this.page.evaluate(l => window.__demo?.busy(l), busy);
    let stop = false;
    const watch = (async () => {        // fail fast on an app error instead of waiting out the timeout
      while (!stop) { await this.page.waitForTimeout(700); if (!stop) await this.checkErrors(); }
    })();
    try {
      await Promise.race([fn(timeout), watch]);
    } catch (e) {
      throw new SceneError(`wait "${label}" failed after ${((this.now() - start) / 1000).toFixed(1)} s: ${e.message.split('\n')[0]}`);
    } finally {
      stop = true;
      await watch.catch(() => {});
      if (busy) await this.page.evaluate(() => window.__demo?.busy(null));
    }
    const end = this.now();
    this.scene.waits.push({ label, start, end, ms: end - start });
    await this.checkErrors();
    return end - start;
  }
  async waitNote(text, opts = {}) {
    return this.waitFor(`notification: ${text}`, t =>
      this.page.locator('.shiny-notification-content').filter({ hasText: text }).first()
        .waitFor({ state: 'visible', timeout: t }), opts);
  }
  async waitPlot(id, opts = {}) {
    return this.waitFor(`plot: ${id}`, t =>
      this.page.locator(`#${id} .main-svg, #${id} img, #${id} svg`).first().waitFor({ state: 'visible', timeout: t }), opts);
  }
  async waitVisible(selector, opts = {}) {
    return this.waitFor(`visible: ${selector}`, t =>
      this.page.locator(selector).first().waitFor({ state: 'visible', timeout: t }), opts);
  }
  async waitIdle(opts = {}) {
    return this.waitFor('shiny idle', t => this.page.waitForFunction(
      () => !document.documentElement.classList.contains('shiny-busy'), null, { timeout: t }), opts);
  }
  async notesText() {
    return this.page.locator('.shiny-notification-content').allTextContents();
  }
  note(msg) { this.scene.notes.push(msg); console.log(`    note: ${msg}`); }

  // Fails the run on a red Shiny error notification or red output error text.
  // The Bonsai run-time pop-up uses type="error" for its colour, so it is allowed.
  async checkErrors() {
    const errs = await this.page.evaluate(() => {
      const out = [];
      document.querySelectorAll('.shiny-notification-error').forEach(n => {
        if (n.id === 'shiny-notification-bonsai_time_estimate') return;
        out.push('notification: ' + n.innerText.trim());
      });
      document.querySelectorAll('.shiny-output-error').forEach(n => {
        if (n.classList.contains('shiny-output-error-validation')) return;
        if (n.classList.contains('shiny-output-error-shiny.silent.error')) return;
        const t = n.innerText.trim();
        const visible = n.offsetParent !== null;
        if (t && visible) out.push(`output ${n.id}: ${t}`);
      });
      return out;
    });
    if (errs.length) throw new SceneError(`app error shown: ${errs.join(' | ')}`);
  }

  async shot(name, target) {
    const dir = path.join(OUT, DRY ? 'dry' : 'shots');
    fs.mkdirSync(dir, { recursive: true });
    const file = path.join(dir, `${name}.png`);
    if (target) {
      // Clean element capture (for the 5-up comparison): no caption, cursor or toasts.
      await this.page.mouse.move(5, H - 5);   // plotly hides its toolbar once the mouse leaves
      await this.page.waitForTimeout(400);
      await this.page.evaluate(() => window.__demo?.hideAll(true));
      try { await this.page.locator(target).first().screenshot({ path: file }); }
      finally { await this.page.evaluate(() => window.__demo?.hideAll(false)); }
    }
    else await this.page.screenshot({ path: file });
    return file;
  }
}

async function main() {
  fs.mkdirSync(OUT, { recursive: true });
  const rawDir = path.join(OUT, 'raw');
  if (!DRY) fs.rmSync(rawDir, { recursive: true, force: true });

  const browser = await chromium.launch({ channel: 'msedge', headless: false,
    args: ['--window-size=1920,1160', '--force-device-scale-factor=1', '--hide-scrollbars'] });
  const context = await browser.newContext({
    viewport: { width: W, height: H }, deviceScaleFactor: 1, acceptDownloads: true,
    ...(DRY ? {} : { recordVideo: { dir: rawDir, size: { width: W, height: H } } }),
  });
  await context.addInitScript({ path: path.join(HERE, 'overlay.js') });
  const page = await context.newPage();
  const t0 = Date.now();
  const d = new Driver(page, t0);
  d.paths = {
    repo: REPO, out: OUT,
    pbmc: path.join(REPO, 'tests', 'testthat', 'test_PBMC_10k_v2.fcs'),
    comp: path.join(HERE, 'data', 'compensation'),
    batch: path.join(HERE, 'data', 'batch'),
    www: path.join(REPO, 'www'),
  };
  page.on('pageerror', e => d.scene && d.note(`page error: ${e.message}`));

  await page.goto(URL);
  await page.locator('#raw_data-fcsFile').waitFor({ state: 'attached', timeout: 120000 });
  await page.waitForFunction(() => window.Shiny && window.Shiny.shinyapp && window.Shiny.shinyapp.isConnected(), null, { timeout: 60000 });

  let failed = null;
  for (const s of scenes) {
    if (s.n > UNTIL) break;
    d.scene = { n: s.n, id: s.id, title: s.title, start: d.now(), end: null, status: 'running', waits: [], notes: [], card: !!s.card };
    d.log.push(d.scene);
    if (SKIP.has(s.n)) { d.scene.status = 'skipped'; d.scene.end = d.now(); console.log(`[${s.n}] ${s.title} (skipped)`); continue; }
    console.log(`[${s.n}] ${s.title}`);
    try {
      if (!s.card) {
        await d.chapter(`Step ${scenes.filter(x => !x.card).indexOf(s) + 1} · ${s.title}`);
        await s.run(d);
        await d.checkErrors();
        await d.shot(`${String(s.n).padStart(2, '0')}_${s.id}`);
      }
      d.scene.status = 'ok';
    } catch (e) {
      d.scene.status = 'failed'; d.scene.error = e.message;
      console.error(`    FAILED: ${e.message}`);
      await d.shot(`${String(s.n).padStart(2, '0')}_${s.id}_FAILED`).catch(() => {});
      failed = e;
    }
    d.scene.end = d.now();
    if (failed) break;
  }
  await d.caption(null); await d.chapter(null);

  const video = page.video();
  await context.close();
  await browser.close();
  const log = {
    created: new Date().toISOString(), dry: DRY, url: URL, viewport: [W, H],
    video: video ? path.relative(OUT, await video.path()) : null,
    total_ms: d.now(), scenes: d.log, files: d.files,
  };
  fs.writeFileSync(path.join(OUT, DRY ? 'dry_log.json' : 'scene_log.json'), JSON.stringify(log, null, 2));
  console.log(failed ? 'Run FAILED' : 'Run complete');
  process.exit(failed ? 1 : 0);
}

main().catch(e => { console.error(e); process.exit(2); });
