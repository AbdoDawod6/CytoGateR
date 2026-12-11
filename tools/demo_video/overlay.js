// Injected into every page of the demo recording (context.addInitScript).
// Draws: caption bar, chapter badge, a visible cursor with click ripple, and a
// "working" timer shown while the app computes. Exposes window.__demo for the
// recorder. Pointer-events are off everywhere so the overlay never takes a click.
(() => {
  if (window.__demo) return;

  const css = `
  #demo-overlay-root, #demo-overlay-root * { pointer-events: none !important; box-sizing: border-box; }
  #demo-caption {
    position: fixed; left: 50%; bottom: 28px; transform: translateX(-50%);
    max-width: 1500px; padding: 16px 30px; border-radius: 14px;
    background: rgba(17, 24, 39, 0.90); color: #fff; z-index: 2147483600;
    font: 500 29px/1.35 "Segoe UI", Arial, sans-serif; text-align: center;
    box-shadow: 0 10px 30px rgba(0,0,0,.35); transition: opacity .35s ease;
  }
  #demo-caption.hidden { opacity: 0; }
  #demo-caption b { color: #7dd3fc; font-weight: 600; }
  #demo-chapter {
    position: fixed; right: 26px; top: 74px; z-index: 2147483600;
    padding: 8px 16px; border-radius: 999px; background: rgba(79, 70, 229, .93);
    color: #fff; font: 600 19px/1.2 "Segoe UI", Arial, sans-serif;
    box-shadow: 0 6px 18px rgba(0,0,0,.25); transition: opacity .35s ease;
  }
  #demo-chapter.hidden { opacity: 0; }
  #demo-busy {
    position: fixed; left: 50%; top: 84px; transform: translateX(-50%); z-index: 2147483600;
    padding: 10px 22px; border-radius: 12px; background: rgba(255,255,255,.96);
    border: 2px solid #4f46e5; color: #1f2937; font: 600 21px "Segoe UI", Arial, sans-serif;
    display: none; align-items: center; gap: 14px; box-shadow: 0 8px 24px rgba(0,0,0,.2);
  }
  #demo-busy.show { display: flex; }
  #demo-busy .spin { width: 22px; height: 22px; border: 3px solid #c7d2fe; border-top-color: #4f46e5;
    border-radius: 50%; animation: demo-spin .8s linear infinite; }
  #demo-busy .t { font-variant-numeric: tabular-nums; color: #4f46e5; }
  @keyframes demo-spin { to { transform: rotate(360deg); } }
  #demo-cursor { position: fixed; left: 0; top: 0; z-index: 2147483647; width: 30px; height: 30px;
    transform: translate(-3px, -2px); will-change: left, top; }
  .demo-ripple { position: fixed; z-index: 2147483646; width: 16px; height: 16px; margin: -8px 0 0 -8px;
    border-radius: 50%; border: 3px solid rgba(239, 68, 68, .95); animation: demo-ripple .6s ease-out forwards; }
  @keyframes demo-ripple { to { transform: scale(4.2); opacity: 0; } }
  .demo-highlight { outline: 4px solid rgba(250, 204, 21, .95) !important; outline-offset: 3px !important;
    border-radius: 6px; transition: outline-color .3s; }
  `;

  const cursorSvg = `<svg viewBox="0 0 24 24" width="30" height="30"><path d="M3 2 L3 19 L7.5 15 L10.5 22 L13.5 20.7 L10.6 14 L17 14 Z"
    fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>`;

  function mount() {
    if (document.getElementById('demo-overlay-root')) return;
    const style = document.createElement('style');
    style.textContent = css;
    document.head.appendChild(style);
    const root = document.createElement('div');
    root.id = 'demo-overlay-root';
    root.innerHTML = `<div id="demo-caption" class="hidden"></div>
      <div id="demo-chapter" class="hidden"></div>
      <div id="demo-busy"><div class="spin"></div><span class="l"></span><span class="t"></span></div>
      <div id="demo-cursor">${cursorSvg}</div>`;
    document.body.appendChild(root);
    const cur = root.querySelector('#demo-cursor');
    cur.style.left = '960px'; cur.style.top = '540px';
    document.addEventListener('mousemove', e => { cur.style.left = e.clientX + 'px'; cur.style.top = e.clientY + 'px'; }, true);
    document.addEventListener('mousedown', e => {
      const r = document.createElement('div');
      r.className = 'demo-ripple'; r.style.left = e.clientX + 'px'; r.style.top = e.clientY + 'px';
      root.appendChild(r); setTimeout(() => r.remove(), 700);
    }, true);
  }

  let busyTimer = null;
  window.__demo = {
    caption(html) {
      mount();
      const el = document.getElementById('demo-caption');
      if (!html) { el.classList.add('hidden'); return; }
      el.innerHTML = html; el.classList.remove('hidden');
    },
    chapter(text) {
      mount();
      const el = document.getElementById('demo-chapter');
      if (!text) { el.classList.add('hidden'); return; }
      el.textContent = text; el.classList.remove('hidden');
    },
    busy(label) {
      mount();
      const el = document.getElementById('demo-busy');
      clearInterval(busyTimer);
      if (!label) { el.classList.remove('show'); return; }
      const t0 = Date.now();
      el.querySelector('.l').textContent = label;
      const tick = () => { const s = Math.floor((Date.now() - t0) / 1000);
        el.querySelector('.t').textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')} real time`; };
      tick(); busyTimer = setInterval(tick, 250);
      el.classList.add('show');
    },
    hideAll(on) {
      mount();
      document.getElementById('demo-overlay-root').style.visibility = on ? 'hidden' : '';
      document.querySelectorAll('.shiny-notification').forEach(n => { n.style.visibility = on ? 'hidden' : ''; });
    },
    highlight(sel, on) {
      document.querySelectorAll(sel).forEach(e => e.classList.toggle('demo-highlight', !!on));
    },
  };

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', mount);
  else mount();
})();
