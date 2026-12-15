/* Approaches review: shared page code.
   - METHODS: one name and one colour per approach, used by every figure.
   - Small DOM / SVG helpers, a line chart, horizontal bars, packet strips.
   - TOY: a live 8-element line array (exact covariance + one simulated
     160-sample training block, and one 320-sample signal-free gap) for the
     intuition figures. It is a teaching
     model, not the study: the measured numbers come from DATA. */
const RV = (() => {
  'use strict';
  const METHODS = {
    none:   { name: 'No nulling',                      short: 'No nulling',     color: '--m-none' },
    dn:     { name: 'Detect & null',                   short: 'Detect & null',  color: '--m-dn' },
    fix1:   { name: 'Fix 1 (frequency-aware null)',    short: 'Fix 1',          color: '--m-fix1' },
    ms:     { name: 'Max SINR',                        short: 'Max SINR',       color: '--m-ms' },
    ms30:   { name: 'Max SINR, loading 30',            short: 'Max SINR L30',   color: '--m-ms' },
    msrule: { name: 'Max SINR, loading rule (D5)',     short: 'Max SINR rule',  color: '--m-msrule' },
    msbest: { name: 'Max SINR, best loading in hindsight', short: 'Max SINR best L', color: '--m-ms', dash: '2 3' },
    ms300:  { name: 'Max SINR, loading 300',           short: 'Max SINR L300',  color: '--m-msrule' },
    mvdr:   { name: 'Preamble-trained MVDR, L = 1',    short: 'Preamble MVDR',  color: '--m-mvdr' },
    mmse:   { name: 'Preamble-trained MMSE, L = 1',    short: 'Preamble MMSE',  color: '--m-mmse' },
    mvdr10: { name: 'Preamble-trained MVDR, L = 10',   short: 'MVDR L10',       color: '--m-mvdr', dash: '6 3' },
    mmse10: { name: 'Preamble-trained MMSE, L = 10',   short: 'MMSE L10',       color: '--m-mmse', dash: '6 3' },
    hybrid: { name: 'Hybrid: measured direction + long memory (failure mode)', short: 'Hybrid', color: '--m-hybrid', dash: '1.5 3' },
    gap:      { name: 'Gap MVDR: jammer learned between packets, L = 1', short: 'Gap MVDR', color: '--m-gap' },
    gapideal: { name: 'Gap MVDR with ideal gap timing (diagnostic)', short: 'Gap MVDR, ideal', color: '--m-gap', dash: '2 3' },
    spectral: { name: 'Spectral MVDR: jammer learned from its own frequency bins, L = 1', short: 'Spectral MVDR', color: '--m-spectral' },
    oracle: { name: 'Oracle (the ceiling)',            short: 'Oracle',         color: '--m-ref', dash: '4 3' },
    // earlier studies (review_earlier.js): add-ons and the scalar-SINR regime
    notch:  { name: 'RF notch at the estimated jammer frequency (add-on)', short: 'RF notch', color: '--m-notch' },
    fix2:   { name: 'Fix 2 (band null: nulls across the band)', short: 'Fix 2 band null', color: '--m-fix2' },
    bandit: { name: 'Codebook bandit (Mode S: a link-quality reading only)', short: 'Bandit (Mode S)', color: '--m-bandit' },
    spsa:   { name: 'SPSA (Mode S: a link-quality reading only)', short: 'SPSA (Mode S)', color: '--m-spsa' },
  };
  const ARRAY_LABEL = { irregular_array_4: 'irregular_array_4 (8 el.)', patchs_with_monopoles: 'patchs_with_monopoles (6 el.)' };
  const SVGNS = 'http://www.w3.org/2000/svg';

  // ── formatting ──
  const minus = (s) => String(s).replace(/^-/, '−');
  function fmt(x, d = 1) {
    if (x === null || x === undefined || !isFinite(x)) return '–';
    return minus(Number(x).toFixed(d));
  }
  function db(x) { return 10 * Math.log10(x); }
  function lin(xdb) { return Math.pow(10, xdb / 10); }
  function rateOf(merDb) {
    if (merDb >= 25) return { mbps: 54, label: '54 Mb/s' };
    if (merDb >= 16) return { mbps: 24, label: '24 Mb/s' };
    if (merDb >= 5) return { mbps: 6, label: '6 Mb/s' };
    return { mbps: 0, label: 'link lost' };
  }

  // ── DOM helpers ──
  function h(tag, attrs, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (k === 'style' && typeof v === 'object') Object.assign(el.style, v);
      else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (k === 'html') el.innerHTML = v;
      else if (v !== false && v !== null && v !== undefined) el.setAttribute(k, v);
    }
    for (const kid of kids.flat()) {
      if (kid === null || kid === undefined || kid === false) continue;
      el.append(kid instanceof Node ? kid : document.createTextNode(kid));
    }
    return el;
  }
  function s(tag, attrs, text) {
    const el = document.createElementNS(SVGNS, tag);
    for (const [k, v] of Object.entries(attrs || {})) if (v !== null && v !== undefined) el.setAttribute(k, v);
    if (text !== undefined) el.textContent = text;
    return el;
  }
  const swatch = (key, line) => h('span', { class: 'sw' + (line ? ' line' : ''), style: { background: `var(${METHODS[key].color})` } });

  // A labelled group of toggle buttons; returns {get, set}.
  function buttons(container, label, options, value, onChange) {
    const box = h('div', { class: 'ctl', role: 'group', 'aria-label': label }, h('span', { class: 'lab' }, label));
    let current = value;
    const btns = options.map(([val, text]) => {
      const b = h('button', { type: 'button', 'aria-pressed': String(val === current) }, text);
      b.addEventListener('click', () => {
        current = val;
        btns.forEach((x, i) => x.setAttribute('aria-pressed', String(options[i][0] === current)));
        onChange(current);
      });
      box.append(b);
      return b;
    });
    container.append(box);
    return { get: () => current };
  }
  // A labelled range slider with a live readout.
  function slider(container, o) {
    const input = h('input', { type: 'range', id: o.id, min: o.min, max: o.max, step: o.step, value: o.value, 'aria-label': o.label });
    const out = h('output', { for: o.id }, o.fmt(Number(o.value)));
    input.addEventListener('input', () => { out.textContent = o.fmt(Number(input.value)); o.onInput(Number(input.value)); });
    container.append(h('label', { class: 'ctl', for: o.id }, h('span', { class: 'lab' }, o.label), input, out));
    return input;
  }

  // ── tooltip ──
  let tipEl = null;
  function tip(evt, html) {
    if (!tipEl) { tipEl = h('div', { class: 'tip', role: 'status' }); document.body.append(tipEl); }
    tipEl.innerHTML = html;
    tipEl.style.display = 'block';
    const pad = 14, w = tipEl.offsetWidth, hh = tipEl.offsetHeight;
    let x = evt.clientX + pad, y = evt.clientY + pad;
    if (x + w > window.innerWidth - 8) x = evt.clientX - w - pad;
    if (y + hh > window.innerHeight - 8) y = evt.clientY - hh - pad;
    tipEl.style.left = Math.max(8, x) + 'px';
    tipEl.style.top = Math.max(8, y) + 'px';
  }
  function untip() { if (tipEl) tipEl.style.display = 'none'; }

  // ── line chart ──
  // o: {width,height,margin,x:{min,max,log,ticks,fmt,label},y:{min,max,ticks,fmt,label},
  //     series:[{key,label,color,dash,width,points:[[x,y]...]}], vlines, bands, hover, tipTitle}
  function lineChart(container, o) {
    const W = o.width || 660, H = o.height || 300;
    const m = Object.assign({ l: 48, r: 14, t: 12, b: 40 }, o.margin || {});
    const X = o.x, Y = o.y;
    const xv = (v) => (X.log ? Math.log10(v) : v);
    const sx = (v) => m.l + (xv(v) - xv(X.min)) / (xv(X.max) - xv(X.min)) * (W - m.l - m.r);
    const sy = (v) => {
      const c = Math.max(Y.min, Math.min(Y.max, v));
      return m.t + (1 - (c - Y.min) / (Y.max - Y.min)) * (H - m.t - m.b);
    };
    const svg = s('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': o.aria || 'chart' });
    for (const b of o.bands || []) {
      svg.append(s('rect', { x: sx(b.x0), y: m.t, width: Math.max(0, sx(b.x1) - sx(b.x0)), height: H - m.t - m.b,
        style: `fill:${b.fill || 'var(--sunken)'}` }));
      if (b.label) svg.append(s('text', { x: (sx(b.x0) + sx(b.x1)) / 2, y: m.t + 12, 'text-anchor': 'middle' }, b.label));
    }
    for (const t of Y.ticks) {
      svg.append(s('line', { class: 'gridl', x1: m.l, x2: W - m.r, y1: sy(t), y2: sy(t) }));
      svg.append(s('text', { x: m.l - 7, y: sy(t) + 3.5, 'text-anchor': 'end' }, (Y.fmt || fmt)(t)));
    }
    for (const t of X.ticks) {
      svg.append(s('line', { class: 'axis', x1: sx(t), x2: sx(t), y1: H - m.b, y2: H - m.b + 4 }));
      svg.append(s('text', { x: sx(t), y: H - m.b + 16, 'text-anchor': 'middle' }, (X.fmt || fmt)(t)));
    }
    svg.append(s('line', { class: 'axis', x1: m.l, x2: W - m.r, y1: H - m.b, y2: H - m.b }));
    if (X.label) svg.append(s('text', { x: (m.l + W - m.r) / 2, y: H - 6, 'text-anchor': 'middle' }, X.label));
    if (Y.label) svg.append(s('text', { x: 12, y: (m.t + H - m.b) / 2, 'text-anchor': 'middle',
      transform: `rotate(-90 12 ${(m.t + H - m.b) / 2})` }, Y.label));
    if (Y.clipNote) svg.append(s('text', { x: W - m.r, y: m.t - 2, 'text-anchor': 'end' }, Y.clipNote));
    for (const v of o.vlines || []) {
      svg.append(s('line', { x1: sx(v.x), x2: sx(v.x), y1: m.t, y2: H - m.b,
        style: `stroke:${v.color || 'var(--ink3)'};stroke-width:1;stroke-dasharray:${v.dash || '3 3'}` }));
      if (v.label) svg.append(s('text', { x: sx(v.x) + 4, y: m.t + (v.dy || 10), class: 'lbl' }, v.label));
    }
    for (const ser of o.series) {
      const pts = ser.points.filter((p) => p[1] !== null && isFinite(p[1]));
      if (!pts.length) continue;
      const d = pts.map((p, i) => (i ? 'L' : 'M') + sx(p[0]).toFixed(1) + ' ' + sy(p[1]).toFixed(1)).join('');
      svg.append(s('path', { d, fill: 'none', style: `stroke:var(${ser.color});stroke-width:${ser.width || 2};` +
        `stroke-dasharray:${ser.dash || 'none'};stroke-linejoin:round;stroke-linecap:round` }));
      if (ser.dots) for (const p of pts) svg.append(s('circle', { cx: sx(p[0]), cy: sy(p[1]), r: 2.8, style: `fill:var(${ser.color})` }));
    }
    for (const mk of o.markers || []) {
      svg.append(s('circle', { cx: sx(mk.x), cy: sy(mk.y), r: mk.r || 4.5, style: `fill:${mk.fill || 'var(--surface)'};stroke:var(${mk.color});stroke-width:2` }));
      if (mk.label) svg.append(s('text', { x: sx(mk.x) + 7, y: sy(mk.y) - 6, class: 'lbl' }, mk.label));
    }
    if (o.hover !== false) {
      const xs = [...new Set(o.series.flatMap((ser) => ser.points.map((p) => p[0])))].sort((a, b) => a - b);
      const cross = s('line', { y1: m.t, y2: H - m.b, style: 'stroke:var(--ink3);stroke-width:1;display:none' });
      svg.append(cross);
      const hit = s('rect', { x: m.l, y: m.t, width: W - m.l - m.r, height: H - m.t - m.b, style: 'fill:transparent' });
      svg.append(hit);
      hit.addEventListener('mousemove', (evt) => {
        const box = svg.getBoundingClientRect();
        const px = (evt.clientX - box.left) * W / box.width;
        let best = xs[0];
        for (const x of xs) if (Math.abs(sx(x) - px) < Math.abs(sx(best) - px)) best = x;
        cross.setAttribute('x1', sx(best)); cross.setAttribute('x2', sx(best)); cross.style.display = '';
        const rows = o.series.map((ser) => {
          const p = ser.points.find((q) => q[0] === best);
          return p ? `<div style="display:flex;gap:8px;align-items:center"><span class="sw line" style="background:var(${ser.color})"></span>` +
            `<span style="flex:1">${ser.label}</span><b>${(o.tipFmt || ((v) => fmt(v, 2) + ' dB'))(p[1])}</b></div>` : '';
        }).join('');
        tip(evt, `<div style="font-weight:600;margin-bottom:4px">${(o.tipTitle || ((x) => fmt(x)))(best)}</div>${rows}`);
      });
      hit.addEventListener('mouseleave', () => { cross.style.display = 'none'; untip(); });
    }
    container.replaceChildren(svg);
    return svg;
  }

  // ── horizontal bars ──
  // o: {items:[{key,label,value,display,note}], max, label, width}
  function hbars(container, o) {
    const W = o.width || 660, rowH = o.rowH || 30, labW = o.labW || 190, m = { t: 6, b: 30, r: 70 };
    const H = m.t + m.b + rowH * o.items.length;
    const sx = (v) => labW + Math.max(0, Math.min(o.max, v)) / o.max * (W - labW - m.r);
    const svg = s('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': o.aria || 'bar chart' });
    for (const t of o.ticks) {
      svg.append(s('line', { class: 'gridl', x1: sx(t), x2: sx(t), y1: m.t, y2: H - m.b }));
      svg.append(s('text', { x: sx(t), y: H - m.b + 15, 'text-anchor': 'middle' }, fmt(t, 0)));
    }
    if (o.label) svg.append(s('text', { x: (labW + W - m.r) / 2, y: H - 4, 'text-anchor': 'middle' }, o.label));
    o.items.forEach((it, i) => {
      const y = m.t + i * rowH;
      svg.append(s('text', { x: labW - 10, y: y + rowH / 2 + 4, 'text-anchor': 'end', class: 'lbl' }, it.label));
      const bar = s('rect', { x: labW, y: y + 6, width: Math.max(2, sx(it.value) - labW), height: rowH - 12, rx: 2,
        style: `fill:var(${it.color || (METHODS[it.key] ? METHODS[it.key].color : '--ink3')})` });
      svg.append(bar);
      const over = it.value > o.max;
      svg.append(s('text', { x: sx(it.value) + 6, y: y + rowH / 2 + 4, class: 'big' }, (it.display || fmt(it.value, 1)) + (over ? ' →' : '')));
      if (it.tip) {
        bar.addEventListener('mousemove', (evt) => tip(evt, it.tip));
        bar.addEventListener('mouseleave', untip);
      }
    });
    container.replaceChildren(svg);
  }

  // ── packet strip: one row per method, one cell per packet ──
  function strip(container, o) {
    const n = o.packets.length;
    const grid = h('div', { class: 'strip', style: { gridTemplateColumns: `auto repeat(${n}, minmax(0, 1fr))` } });
    for (const row of o.rows) {
      grid.append(h('div', { class: 'name' }, swatch(row.key), ' ', row.label));
      row.values.forEach((v, i) => {
        const c = h('div', { class: 'cell', style: { background: o.colorOf(v), outline: o.packets[i] === 0 ? '2px solid var(--ink)' : 'none' } });
        c.addEventListener('mousemove', (evt) => tip(evt, `<b>${row.label}</b><br>packet ${o.packets[i] >= 0 ? '+' : ''}${o.packets[i]}` +
          ` (${o.packets[i] < 0 ? 'jammer off' : 'jammer on'})<br>gap to the oracle: <b>${fmt(v, 1)} dB</b>`));
        c.addEventListener('mouseleave', untip);
        grid.append(c);
      });
    }
    grid.append(h('div', { class: 'name' }));
    o.packets.forEach((p) => grid.append(h('div', { class: 'note', style: { textAlign: 'center', fontSize: '.68rem' } },
      p % 5 === 0 ? (p > 0 ? '+' + p : minus(String(p))) : '')));
    container.replaceChildren(grid);
  }
  function gapColor(v) {
    if (v < 1) return 'var(--v-good-bg)';
    if (v < 3) return 'color-mix(in srgb, var(--v-ok) 35%, var(--v-ok-bg))';
    if (v < 10) return 'color-mix(in srgb, var(--v-bad) 45%, var(--v-bad-bg))';
    return 'var(--v-bad)';
  }

  // ════════════════════════ TOY MODEL ════════════════════════
  // 8-element half-wavelength line array at 2.4 GHz, Wi-Fi signal at the
  // carrier, CW jammer tone 3.28 MHz above it (as in the study), noise 1 per
  // element. Hardware error: a frozen per-element gain and phase error shape,
  // scaled by the sliders. Detection is assumed perfect (the study's detector
  // found the jammer in every case). Max SINR uses the exact long-memory
  // covariance; the preamble modes use one simulated 160-sample training block.
  const TOY = (() => {
    const N = 8, FC = 2.4e9, FOFF = 3.28e6, FS = 20e6, K = 160;
    function rng(seed) {                  // mulberry32
      let a = seed >>> 0;
      return () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
    }
    function gauss(r) { const u = Math.max(1e-12, r()), v = r(); return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v); }
    // frozen error shape: zero-mean, unit-RMS phase and gain draws per element
    const SHAPE = (() => {
      const r = rng(20261202);
      const norm = (z) => { const mu = z.reduce((a, b) => a + b, 0) / z.length; const c = z.map((x) => x - mu);
        const rms = Math.sqrt(c.reduce((a, b) => a + b * b, 0) / c.length); return c.map((x) => x / rms); };
      return { phase: norm(Array.from({ length: N }, () => gauss(r))), gain: norm(Array.from({ length: N }, () => gauss(r))) };
    })();
    // complex vectors: Float64Array(2N) [re0, im0, re1, im1, ...]
    function steer(thetaDeg, f, err) {
      const v = new Float64Array(2 * N);
      const k = Math.PI * (f / FC) * Math.sin(thetaDeg * Math.PI / 180);
      for (let n = 0; n < N; n++) {
        let amp = 1, ph = k * n;
        if (err) { amp = Math.pow(10, err.gainDb * SHAPE.gain[n] / 20); ph += err.phaseDeg * Math.PI / 180 * SHAPE.phase[n]; }
        v[2 * n] = amp * Math.cos(ph); v[2 * n + 1] = amp * Math.sin(ph);
      }
      return v;
    }
    const zeros = () => new Float64Array(2 * N * N);
    function eye(scale) { const M = zeros(); for (let i = 0; i < N; i++) M[2 * (i * N + i)] = scale; return M; }
    function addOuter(M, v, p) {             // M += p v v^H
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
        const ar = v[2 * i], ai = v[2 * i + 1], br = v[2 * j], bi = -v[2 * j + 1];
        M[2 * (i * N + j)] += p * (ar * br - ai * bi); M[2 * (i * N + j) + 1] += p * (ar * bi + ai * br);
      }
      return M;
    }
    function addDiag(M, x) { const C = M.slice(); for (let i = 0; i < N; i++) C[2 * (i * N + i)] += x; return C; }
    function solve(M, b) {                    // complex Gaussian elimination, partial pivoting
      const A = M.slice(), x = b.slice();
      for (let c = 0; c < N; c++) {
        let p = c, best = -1;
        for (let r = c; r < N; r++) { const m = Math.hypot(A[2 * (r * N + c)], A[2 * (r * N + c) + 1]); if (m > best) { best = m; p = r; } }
        if (p !== c) {
          for (let j = 0; j < N; j++) for (let q = 0; q < 2; q++) { const t = A[2 * (c * N + j) + q]; A[2 * (c * N + j) + q] = A[2 * (p * N + j) + q]; A[2 * (p * N + j) + q] = t; }
          for (let q = 0; q < 2; q++) { const t = x[2 * c + q]; x[2 * c + q] = x[2 * p + q]; x[2 * p + q] = t; }
        }
        const pr = A[2 * (c * N + c)], pi = A[2 * (c * N + c) + 1], pd = pr * pr + pi * pi;
        for (let r = c + 1; r < N; r++) {
          const ar = A[2 * (r * N + c)], ai = A[2 * (r * N + c) + 1];
          const fr = (ar * pr + ai * pi) / pd, fi = (ai * pr - ar * pi) / pd;
          for (let j = c; j < N; j++) {
            const br = A[2 * (c * N + j)], bi = A[2 * (c * N + j) + 1];
            A[2 * (r * N + j)] -= fr * br - fi * bi; A[2 * (r * N + j) + 1] -= fr * bi + fi * br;
          }
          const br = x[2 * c], bi = x[2 * c + 1];
          x[2 * r] -= fr * br - fi * bi; x[2 * r + 1] -= fr * bi + fi * br;
        }
      }
      for (let r = N - 1; r >= 0; r--) {
        let sr = x[2 * r], si = x[2 * r + 1];
        for (let j = r + 1; j < N; j++) {
          const ar = A[2 * (r * N + j)], ai = A[2 * (r * N + j) + 1];
          sr -= ar * x[2 * j] - ai * x[2 * j + 1]; si -= ar * x[2 * j + 1] + ai * x[2 * j];
        }
        const pr = A[2 * (r * N + r)], pi = A[2 * (r * N + r) + 1], pd = pr * pr + pi * pi;
        x[2 * r] = (sr * pr + si * pi) / pd; x[2 * r + 1] = (si * pr - sr * pi) / pd;
      }
      return x;
    }
    function inner(w, v) {                    // w^H v
      let re = 0, im = 0;
      for (let n = 0; n < N; n++) { const a = w[2 * n], b = -w[2 * n + 1], c = v[2 * n], d = v[2 * n + 1]; re += a * c - b * d; im += a * d + b * c; }
      return [re, im];
    }
    function quad(w, M) {                     // w^H M w (real)
      let acc = 0;
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
        const mr = M[2 * (i * N + j)], mi = M[2 * (i * N + j) + 1];
        const tr = mr * w[2 * j] - mi * w[2 * j + 1], ti = mr * w[2 * j + 1] + mi * w[2 * j];
        acc += w[2 * i] * tr + w[2 * i + 1] * ti;
      }
      return acc;
    }
    function project(a, v) {                  // a - v (v^H a)/(v^H v)
      const [cr, ci] = inner(v, a), vv = inner(v, v)[0], out = a.slice();
      for (let n = 0; n < N; n++) { out[2 * n] -= (v[2 * n] * cr - v[2 * n + 1] * ci) / vv; out[2 * n + 1] -= (v[2 * n] * ci + v[2 * n + 1] * cr) / vv; }
      return out;
    }

    // p: {snrDb, jnrDb, phaseDeg, gainDb, thetaS, thetaJ, L, seed}
    function run(p) {
      const Ps = lin(p.snrDb), Pj = lin(p.jnrDb), err = { phaseDeg: p.phaseDeg, gainDb: p.gainDb };
      const fJ = FC + FOFF;
      const asTrue = steer(p.thetaS, FC, err), ajTrue = steer(p.thetaJ, fJ, err);
      const asModel = steer(p.thetaS, FC, null);
      const Rin = addOuter(eye(1), ajTrue, Pj);                 // interference + noise
      const R = addOuter(Rin.slice(), asTrue, Ps);              // long-memory covariance (exact)
      // leak of the calibration error out of the look direction (D5's epsilon)
      const gAmp = p.gainDb * Math.LN10 / 20, phRad = p.phaseDeg * Math.PI / 180;
      const eps = Math.sqrt((1 - 1 / N) * (phRad * phRad + gAmp * gAmp));
      const Lrule = Math.max(1, eps * N * Ps);
      // one 160-sample training block (the L-LTF): known symbols d, received X
      const r = rng(p.seed || 7);
      const d = new Float64Array(2 * K), X = new Float64Array(2 * N * K);
      const phi0 = 2 * Math.PI * r();
      for (let k = 0; k < K; k++) {
        d[2 * k] = (r() < 0.5 ? -1 : 1) / Math.SQRT2; d[2 * k + 1] = (r() < 0.5 ? -1 : 1) / Math.SQRT2;
        const jph = 2 * Math.PI * FOFF / FS * k + phi0, jr = Math.sqrt(Pj) * Math.cos(jph), ji = Math.sqrt(Pj) * Math.sin(jph);
        const sr = Math.sqrt(Ps) * d[2 * k], si = Math.sqrt(Ps) * d[2 * k + 1];
        for (let n = 0; n < N; n++) {
          const nr = gauss(r) / Math.SQRT2, ni = gauss(r) / Math.SQRT2;
          X[2 * (n * K + k)]     = asTrue[2 * n] * sr - asTrue[2 * n + 1] * si + ajTrue[2 * n] * jr - ajTrue[2 * n + 1] * ji + nr;
          X[2 * (n * K + k) + 1] = asTrue[2 * n] * si + asTrue[2 * n + 1] * sr + ajTrue[2 * n] * ji + ajTrue[2 * n + 1] * jr + ni;
        }
      }
      // h_hat = X d^H / (d d^H): the signal's direction on this hardware (scaled by sqrt(Ps))
      const hHat = new Float64Array(2 * N), rxd = new Float64Array(2 * N);
      for (let n = 0; n < N; n++) {
        let re = 0, im = 0;
        for (let k = 0; k < K; k++) { const xr = X[2 * (n * K + k)], xi = X[2 * (n * K + k) + 1], dr = d[2 * k], di = -d[2 * k + 1];
          re += xr * dr - xi * di; im += xr * di + xi * dr; }
        hHat[2 * n] = re / K; hHat[2 * n + 1] = im / K; rxd[2 * n] = re / K; rxd[2 * n + 1] = im / K;
      }
      // block covariance XX^H/K and residual covariance EE^H/K, E = X - h_hat d
      const RK = zeros(), RE = zeros(), E = new Float64Array(2 * N * K);
      for (let n = 0; n < N; n++) for (let k = 0; k < K; k++) {
        const hr = hHat[2 * n], hi = hHat[2 * n + 1], dr = d[2 * k], di = d[2 * k + 1];
        E[2 * (n * K + k)] = X[2 * (n * K + k)] - (hr * dr - hi * di);
        E[2 * (n * K + k) + 1] = X[2 * (n * K + k) + 1] - (hr * di + hi * dr);
      }
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
        let ar = 0, ai = 0, br = 0, bi = 0;
        for (let k = 0; k < K; k++) {
          const xr = X[2 * (i * K + k)], xi = X[2 * (i * K + k) + 1], yr = X[2 * (j * K + k)], yi = -X[2 * (j * K + k) + 1];
          ar += xr * yr - xi * yi; ai += xr * yi + xi * yr;
          const er = E[2 * (i * K + k)], ei = E[2 * (i * K + k) + 1], fr = E[2 * (j * K + k)], fi = -E[2 * (j * K + k) + 1];
          br += er * fr - ei * fi; bi += er * fi + ei * fr;
        }
        RK[2 * (i * N + j)] = ar / K; RK[2 * (i * N + j) + 1] = ai / K;
        RE[2 * (i * N + j)] = br / K; RE[2 * (i * N + j) + 1] = bi / K;
      }
      // one 320-sample gap before the packet (16 us): jammer + noise only, no signal
      const RG = zeros(), KG = 320, G = new Float64Array(2 * N * KG), phiG = 2 * Math.PI * r();
      for (let k = 0; k < KG; k++) {
        const jph = 2 * Math.PI * FOFF / FS * k + phiG, jr = Math.sqrt(Pj) * Math.cos(jph), ji = Math.sqrt(Pj) * Math.sin(jph);
        for (let n = 0; n < N; n++) {
          G[2 * (n * KG + k)]     = ajTrue[2 * n] * jr - ajTrue[2 * n + 1] * ji + gauss(r) / Math.SQRT2;
          G[2 * (n * KG + k) + 1] = ajTrue[2 * n] * ji + ajTrue[2 * n + 1] * jr + gauss(r) / Math.SQRT2;
        }
      }
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
        let ar = 0, ai = 0;
        for (let k = 0; k < KG; k++) {
          const xr = G[2 * (i * KG + k)], xi = G[2 * (i * KG + k) + 1], yr = G[2 * (j * KG + k)], yi = -G[2 * (j * KG + k) + 1];
          ar += xr * yr - xi * yi; ai += xr * yi + xi * yr;
        }
        RG[2 * (i * N + j)] = ar / KG; RG[2 * (i * N + j) + 1] = ai / KG;
      }
      const W = {
        none:   asModel,
        dn:     project(asModel, steer(p.thetaJ, FC, null)),
        fix1:   project(asModel, steer(p.thetaJ, fJ, null)),
        ms:     solve(addDiag(R, p.L), asModel),
        msrule: solve(addDiag(R, Lrule), asModel),
        mmse:   solve(addDiag(RK, 1), rxd),
        mvdr:   solve(addDiag(RE, 1), hHat),
        hybrid: solve(addDiag(R, 10), hHat),
        gap:    solve(addDiag(RG, 1), asModel),
        oracle: solve(Rin, asTrue),
      };
      const sinr = {};
      for (const [k, w] of Object.entries(W)) {
        const [gr, gi] = inner(w, asTrue);
        sinr[k] = db(Ps * (gr * gr + gi * gi) / quad(w, Rin));
      }
      const loss = {};
      for (const k of Object.keys(W)) loss[k] = sinr.oracle - sinr[k];
      // Every pattern is relative to the full coherent array gain, |w^H a|^2 / (||w||^2 N):
      // 0 dB = all N elements adding in phase, so no direction can exceed 0 dB
      // (Cauchy-Schwarz). A weight vector that cancels the signal shows as a dip at
      // the signal, not as the whole pattern rising.
      function rel(w, v) {
        const [ar, ai] = inner(w, v), [nw] = inner(w, w);
        return (ar * ar + ai * ai) / (nw * N + 1e-30);
      }
      function pattern(key) {
        const w = W[key], out = [];
        for (let t = -90; t <= 90; t += 0.5) out.push([t, Math.max(-60, db(rel(w, steer(t, fJ, err)) + 1e-12))]);
        return out;
      }
      function gainToward(key, theta, f) { return db(rel(W[key], steer(theta, f, err)) + 1e-12); }
      function signalGain(key) { return db(rel(W[key], asTrue) + 1e-12); }
      return { sinr, loss, pattern, gainToward, signalGain, eps, Lrule, N, fJ, FC };
    }
    return { run, N, K };
  })();

  return { METHODS, ARRAY_LABEL, fmt, minus, db, lin, rateOf, h, s, swatch, buttons, slider, tip, untip,
           lineChart, hbars, strip, gapColor, TOY };
})();
