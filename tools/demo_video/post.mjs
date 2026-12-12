// Post-production for the demo recording.
//
//   node post.mjs            out/raw/*.webm + out/scene_log.json -> out/cytogater_demo.mp4
//
// 1. Cuts the raw video into parts: normal-speed stretches play as recorded; every
//    wait longer than 4 s (scene_log waits) plays in about 3 s with a "SPED UP" badge.
// 2. Renders the title card, the 5-method comparison (scene 14) and the end card
//    from HTML (Edge, via Playwright) and inserts them.
// 3. Encodes every part the same way (H.264, 1920x1080, 30 fps, yuv420p) and joins them.
// 4. Writes chapters.txt (YouTube format) and contact_sheet.png (one frame per scene),
//    then checks codec, size, frame rate and duration.
import { chromium } from 'playwright';
import ffmpegPath from 'ffmpeg-static';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '..', '..');
const OUT = path.join(HERE, 'out');
const WORK = path.join(OUT, 'post');
const FINAL = path.join(OUT, 'cytogater_demo.mp4');
const W = 1920, H = 1080, FPS = 30;
const SPEEDUP_MIN_MS = 4000, SPEEDUP_TO_S = 3;
const CARD_S = { title: 6, compare: 9, end: 7 };
const FONT = 'C\\:/Windows/Fonts/segoeuib.ttf';
const ENC = ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p', '-r', String(FPS), '-an'];

function ff(args, what) {
  const r = spawnSync(ffmpegPath, ['-hide_banner', '-loglevel', 'error', '-y', ...args], { encoding: 'utf8', maxBuffer: 1 << 26 });
  if (r.status !== 0) throw new Error(`ffmpeg failed (${what}): ${r.stderr}`);
  return r;
}
const fmt = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;

// ------------------------------------------------------------------ inputs
const log = JSON.parse(fs.readFileSync(path.join(OUT, 'scene_log.json'), 'utf8'));
if (log.dry) throw new Error('scene_log.json is from a dry run; record first');
const raw = path.join(OUT, log.video);
if (!fs.existsSync(raw)) throw new Error(`raw video missing: ${raw}`);
const bad = log.scenes.filter(s => s.status !== 'ok');
if (bad.length) throw new Error(`scenes not ok: ${bad.map(s => `${s.n} ${s.status}`).join(', ')}`);
fs.rmSync(WORK, { recursive: true, force: true });
fs.mkdirSync(WORK, { recursive: true });

// ------------------------------------------------------------------ cards
const logo = f => pathToFileURL(path.join(REPO, 'www', f)).href;
const page = (body, extra = '') => `<!doctype html><html><head><meta charset="utf-8"><style>
  html,body{margin:0;width:${W}px;height:${H}px;overflow:hidden}
  body{font-family:"Segoe UI",Arial,sans-serif;color:#0f172a;
    background:radial-gradient(circle at 30% 20%,#eef2ff 0,#fff 55%,#f1f5f9 100%);
    display:flex;flex-direction:column;align-items:center;justify-content:center}
  h1{font-size:96px;margin:24px 0 8px;letter-spacing:-1px} h2{font-weight:500;font-size:40px;margin:0;color:#334155}
  .muted{color:#64748b;font-size:30px;margin-top:28px} ${extra}</style></head><body>${body}</body></html>`;

const methods = ['K-means', 'DBSCAN', 'FlowSOM', 'Phenograph', 'Bonsai'];
const cards = {
  title: page(`<img src="${logo('cytogater_logo.png')}" style="height:220px">
    <h1>How to use CytoGateR</h1>
    <h2>A step-by-step guide: upload, check, cluster, gate, compare and export</h2>
    <div class="muted">Recorded in the real app · long waits are sped up</div>`),
  compare: page(`<h2 style="font-size:42px;font-weight:600;color:#0f172a;margin-bottom:24px">Same 5,000 cells, five clustering methods: pick the one that fits your data</h2>
    <div class="grid">${methods.map(m => {
      const f = log.files[`cluster_${m}`];
      return `<figure><img src="${pathToFileURL(f).href}"><figcaption>${m === 'Phenograph' ? 'PhenoGraph' : m}</figcaption></figure>`;
    }).join('')}</div>`,
    `.grid{display:grid;grid-template-columns:repeat(3,580px);gap:18px 28px;justify-content:center}
     figure{margin:0;background:#fff;border-radius:14px;box-shadow:0 6px 20px rgba(15,23,42,.12);padding:10px;text-align:center}
     figure img{width:560px;height:340px;object-fit:contain} figcaption{font:600 28px "Segoe UI";margin-top:4px}
     figure:nth-child(4){grid-column:1/2;margin-left:304px} figure:nth-child(5){grid-column:2/3;margin-left:304px}`),
  end: page(`<div style="display:flex;gap:90px;align-items:center">
      <img src="${logo('cytogater_logo.png')}" style="height:200px">
      <!-- white artwork: show it on the app's dark navbar colour -->
      <div style="background:#2c3e50;border-radius:22px;padding:28px 40px"><img src="${logo('vido_bioinfo_logo.png')}" style="height:140px;display:block"></div></div>
    <h1 style="font-size:72px">github.com/Helmy-Lab/CytoGateR</h1>
    <h2>VIDO Bioinformatics</h2>`),
};
for (const m of methods) if (!log.files[`cluster_${m}`]) throw new Error(`missing 5-up shot for ${m}`);

const browser = await chromium.launch({ channel: 'msedge' });
const bpage = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
for (const [name, html] of Object.entries(cards)) {
  const f = path.join(WORK, `card_${name}.html`);
  fs.writeFileSync(f, html);
  await bpage.goto(pathToFileURL(f).href);
  await bpage.waitForLoadState('networkidle');
  await bpage.screenshot({ path: path.join(WORK, `card_${name}.png`) });
}

// ------------------------------------------------------------------ timeline
// Recorder times are ms since the page opened, which is when the video starts.
const sceneById = Object.fromEntries(log.scenes.map(s => [s.id, s]));
const live = log.scenes.filter(s => !s.card);
const t0 = live[0].start / 1000;
const tEnd = live[live.length - 1].end / 1000;

// Long waits, merged where they overlap.
let fast = log.scenes.flatMap(s => s.waits).filter(w => w.ms > SPEEDUP_MIN_MS)
  .map(w => [w.start / 1000, w.end / 1000]).sort((a, b) => a[0] - b[0]);
fast = fast.reduce((acc, w) => {
  const last = acc[acc.length - 1];
  if (last && w[0] <= last[1]) last[1] = Math.max(last[1], w[1]); else acc.push([...w]);
  return acc;
}, []);

// Cut points: scene boundaries (cards go in between) and sped-up intervals.
const compareAt = sceneById.compare.start / 1000;
const parts = [{ kind: 'card', name: 'title' }];
let t = t0;
const pushLive = (a, b) => { if (b - a > 0.05) parts.push({ kind: 'live', a, b }); };
for (const [a, b] of fast) {
  if (b <= t || a >= tEnd) continue;
  if (compareAt > t && compareAt <= a) { pushLive(t, compareAt); parts.push({ kind: 'card', name: 'compare' }); t = compareAt; }
  pushLive(t, a);
  parts.push({ kind: 'fast', a: Math.max(a, t), b });
  t = b;
}
if (compareAt > t) { pushLive(t, compareAt); parts.push({ kind: 'card', name: 'compare' }); t = compareAt; }
pushLive(t, tEnd);
parts.push({ kind: 'card', name: 'end' });

// ------------------------------------------------------------------ encode parts
let outT = 0;
const mapT = [];                    // [rawStart, rawEnd, outStart, outEnd] for live/fast parts
const cardAt = {};
const list = [];
parts.forEach((p, i) => {
  const file = path.join(WORK, `part_${String(i).padStart(3, '0')}.mp4`);
  if (p.kind === 'card') {
    const d = CARD_S[p.name];
    ff(['-loop', '1', '-t', String(d), '-i', path.join(WORK, `card_${p.name}.png`),
        '-vf', `fps=${FPS},format=yuv420p,fade=t=in:st=0:d=0.5,fade=t=out:st=${d - 0.5}:d=0.5`, ...ENC, file], `card ${p.name}`);
    cardAt[p.name] = outT; outT += d;
  } else {
    const dur = p.b - p.a;
    let vf = `fps=${FPS},scale=${W}:${H}`, outDur = dur;
    if (p.kind === 'fast') {
      outDur = Math.min(dur, SPEEDUP_TO_S);
      const k = outDur / dur;
      const x = Math.round(dur / outDur);
      vf = `setpts=${k.toFixed(6)}*PTS,${vf},drawtext=fontfile='${FONT}':text='SPED UP x${x}':` +
           `x=36:y=96:fontsize=34:fontcolor=white:box=1:boxcolor=0xDC2626@0.92:boxborderw=14`;
    }
    ff(['-ss', p.a.toFixed(3), '-t', dur.toFixed(3), '-i', raw, '-vf', vf, '-t', outDur.toFixed(3), ...ENC, file],
       `${p.kind} ${p.a.toFixed(1)}-${p.b.toFixed(1)}`);
    mapT.push([p.a, p.b, outT, outT + outDur]);
    outT += outDur;
  }
  list.push(`file '${file.replace(/\\/g, '/')}'`);
  process.stdout.write(`\r  encoded ${i + 1}/${parts.length}`);
});
console.log();
fs.writeFileSync(path.join(WORK, 'list.txt'), list.join('\n'));
ff(['-f', 'concat', '-safe', '0', '-i', path.join(WORK, 'list.txt'), '-c', 'copy', '-movflags', '+faststart', FINAL], 'concat');

// ------------------------------------------------------------------ chapters
const toOut = rt => {
  for (const [a, b, oa, ob] of mapT) if (rt >= a - 1e-6 && rt <= b + 1e-6) return oa + (rt - a) / (b - a) * (ob - oa);
  return null;
};
const cardTitle = { title: 'Introduction', compare: 'The five clustering methods side by side', end: 'Where to get CytoGateR' };
let step = 0;
const chapters = log.scenes.map(s => {
  const at = s.card ? cardAt[s.id] : toOut(s.start / 1000);
  return { n: s.n, title: s.card ? cardTitle[s.id] : `Step ${++step}: ${s.title}`, at: at ?? 0 };
}).sort((a, b) => a.at - b.at);
chapters[0].at = 0;
fs.writeFileSync(path.join(OUT, 'chapters.txt'), chapters.map(c => `${fmt(c.at)} ${c.title}`).join('\n') + '\n');

// ------------------------------------------------------------------ contact sheet
const frames = [];
for (const s of log.scenes) {
  let at;
  if (s.card) at = cardAt[s.id] + CARD_S[s.id] / 2;
  else {
    const a = toOut(s.start / 1000), b = toOut(s.end / 1000) ?? outT;
    at = ((a ?? 0) + b) / 2;
  }
  const f = path.join(WORK, `frame_${String(s.n).padStart(2, '0')}.jpg`);
  ff(['-ss', at.toFixed(2), '-i', FINAL, '-frames:v', '1', '-vf', 'scale=480:-1', '-q:v', '3', f], `frame ${s.n}`);
  frames.push({ s, f, at });
}
const sheet = path.join(WORK, 'contact_sheet.html');
fs.writeFileSync(sheet, `<!doctype html><meta charset="utf-8"><style>
  body{margin:0;padding:16px;background:#0f172a;font:15px "Segoe UI";color:#e2e8f0;width:${4 * 496 + 16}px}
  .g{display:grid;grid-template-columns:repeat(4,480px);gap:16px} img{width:480px;display:block;border-radius:6px}
  div.c b{color:#7dd3fc}</style><div class="g">${frames.map(({ s, f, at }) =>
  `<div class="c"><img src="${pathToFileURL(f).href}"><b>${s.n}</b> ${s.title} <span style="color:#94a3b8">${fmt(at)}</span></div>`).join('')}</div>`);
await bpage.setViewportSize({ width: 4 * 496 + 32, height: 800 });
await bpage.goto(pathToFileURL(sheet).href);
await bpage.waitForLoadState('networkidle');
await bpage.screenshot({ path: path.join(OUT, 'contact_sheet.png'), fullPage: true });
await browser.close();

// ------------------------------------------------------------------ checks (spec section 6, item 5)
const probe = spawnSync(ffmpegPath, ['-hide_banner', '-i', FINAL], { encoding: 'utf8' }).stderr;
const dur = /Duration: (\d+):(\d+):([\d.]+)/.exec(probe);
const secs = dur ? (+dur[1]) * 3600 + (+dur[2]) * 60 + (+dur[3]) : NaN;
const checks = {
  h264: /Video: h264/.test(probe),
  size_1920x1080: /1920x1080/.test(probe),
  fps_30: /\b30 fps\b/.test(probe),
  duration_7_to_11_min: secs >= 420 && secs <= 660,
};
const summary = { file: FINAL, duration: fmt(secs), seconds: secs, parts: parts.length, sped_up: fast.length, checks };
fs.writeFileSync(path.join(OUT, 'post_summary.json'), JSON.stringify(summary, null, 2));
console.log(JSON.stringify(summary, null, 2));
if (!Object.values(checks).every(Boolean)) { console.error('Post-production checks FAILED'); process.exit(1); }
