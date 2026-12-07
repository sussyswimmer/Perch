/*
 * line-field.js: the Perch line style as a web element.
 *
 * Thin hairlines follow the top edge of a subject (a logo, a word, or a built-in line) and run on
 * past both sides; light like a reflection in chrome travels along them. Black and white only.
 * Each element is one WebGL2 canvas: keep it to about 8 on a page.
 *
 *   <script src="line-field.js" defer></script>
 *   <line-field src="logo.svg" size="0.2" light="pointer" style="height:80vh;background:#000"></line-field>
 *
 * Attributes (all optional; see SKILL.md):
 *   src | text | shape   the subject: a picture, a word, or "rise" / "level" when neither is given
 *   font      weight and family for text, e.g. "600 'Host Grotesk', sans-serif"
 *   subject   fill | chrome | none     size   subject height / element height (0.18)
 *   x, y      subject centre as shares of the box (0.5, 0.5)
 *   lines (7) gap (12.75 units; the subject's long side is 80 units) calm (4, text 6)
 *   light     drift | pointer | still | off     speed (0.6)     rest (0.12)
 *   base      on | off     theme   dark | light     mirror     left / right   tangent | level
 * Methods: snapshot() returns the current frame as a PNG data URL.
 * State: data-state is "ready", "no-webgl" or "error".
 */
(() => {
  'use strict';
  if (typeof window === 'undefined' || !window.customElements || customElements.get('line-field')) return;

  const VERT = `#version 300 es
in vec2 p;
void main() { gl_Position = vec4(p, 0.0, 1.0); }`;

  const FRAG = `#version 300 es
precision highp float;
uniform sampler2D uField;
uniform sampler2D uMask;
uniform vec2 uSize;
uniform float uCell;
uniform ivec2 uFieldSize;
uniform float uUnit;
uniform float uTime;
uniform float uSeed;
uniform float uLines;
uniform float uFirst;
uniform float uGap;
uniform float uRest;
uniform vec4 uPool[4];
uniform float uGain[4];
uniform int uSubject;
uniform float uBaseY;
uniform float uBaseSlide;
uniform int uTheme;
out vec4 outColor;

vec2 fieldAt(vec2 q) {
  vec2 g = q / uCell;
  ivec2 i = clamp(ivec2(floor(g)), ivec2(0), uFieldSize - 2);
  vec2 f = clamp(g - vec2(i), 0.0, 1.0);
  vec2 a = texelFetch(uField, i, 0).rg;
  vec2 b = texelFetch(uField, i + ivec2(1, 0), 0).rg;
  vec2 c = texelFetch(uField, i + ivec2(0, 1), 0).rg;
  vec2 d = texelFetch(uField, i + ivec2(1, 1), 0).rg;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z) - 0.5;
}

void main() {
  vec2 q = vec2(gl_FragCoord.x, uSize.y - gl_FragCoord.y);
  vec2 fs = fieldAt(q);
  float d = fs.x / uUnit;
  float s = fs.y / uUnit;
  float fp = 1.0 / uUnit;
  float t = uTime;
  float grain = hash(floor(q) + vec2(uSeed * 7.13, uSeed * 3.71));
  float m = uSubject > 0 ? texture(uMask, q / uSize).a : 0.0;

  float light = 0.0;
  float wide = 0.0;
  for (int i = 0; i < 4; i++) {
    vec4 p = uPool[i];
    float ds = (s - p.x) / p.z;
    float dd = (d - p.y) / p.w;
    light += uGain[i] * exp(-ds * ds - dd * dd);
    ds /= 2.2;
    dd /= 2.2;
    wide += uGain[i] * exp(-ds * ds - dd * dd);
  }

  float gapW = max(1.0, 1.3 * fp);
  float rimW = max(0.32, fp);
  float last = uFirst + uGap * (uLines - 1.0);
  float v = 0.0;
  if (d >= uFirst - 0.5 && d <= last + 0.5) {
    float k = clamp(floor((d - uFirst) / uGap), 0.0, uLines - 1.0);
    float a = s + k * 7.0;
    float liquid = 0.66 * sin(a * 0.031 - t * 1.45 + 1.2 * sin(d * 0.04 + a * 0.012 + t * 0.5))
                 + 0.34 * sin(a * 0.056 + d * 0.06 - t * 2.0 + 0.7 * sin(a * 0.022 - t * 0.8));
    float w = 0.015 + 0.36 * min(light, 1.25);
    float field = w - abs(liquid - 0.3) + grain * 0.07;
    float lit = smoothstep(-0.03, 0.03, field) * smoothstep(0.03, 0.12, light);
    float surface = sin(a * 0.058 + d * 0.16 - t * 1.9 + 1.4 * sin(a * 0.029 + d * 0.05 + t * 0.85)) + grain * 0.05;
    float horizon = smoothstep(-0.04, 0.0, surface) * (1.0 - smoothstep(0.02, 0.32, surface));
    lit *= 1.0 - 0.82 * horizon * smoothstep(0.1, 0.35, field);
    float j = clamp(floor((d - uFirst) / uGap + 0.5), 0.0, uLines - 1.0);
    float nearest = abs(d - (uFirst + j * uGap));
    float r = clamp(floor((d - uFirst - 0.5 * gapW - 0.5 * rimW) / uGap + 0.5), 0.0, uLines - 1.0);
    float rimAt = abs(d - (uFirst + r * uGap + 0.5 * gapW + 0.5 * rimW));
    float open = clamp((nearest - 0.5 * gapW) / fp + 0.5, 0.0, 1.0);
    float rim = clamp((0.5 * rimW - rimAt) / fp + 0.5, 0.0, 1.0);
    float rimLight = uRest + min(wide * 1.5, 1.0) * (0.5 + 0.5 * sin(s * 0.05 - t * 2.0 + k * 1.3));
    v = max(lit * open, rim * rimLight);
  }

  if (uBaseY > 0.0) {
    v *= 1.0 - smoothstep(uBaseY - 7.0 * uUnit, uBaseY - 1.5 * uUnit, q.y);
    float hw = max(0.16, 0.5 * fp);
    float cover = clamp((hw - abs(q.y - uBaseY) * fp) / fp + 0.5, 0.0, 1.0);
    float x = q.x * fp;
    float gx = (q.x - uBaseSlide) * fp / 44.0;
    float glow = exp(-gx * gx) * 1.25;
    float bl = 0.6 * sin(x * 0.06 - t * 2.3 + 0.8 * sin(x * 0.021 + t));
    float bLit = 0.05 + 0.95 * smoothstep(-0.045, 0.045, glow * 1.4 + bl * 0.35 - 0.55 + grain * 0.13);
    v = max(v, cover * max(uRest, bLit * min(glow * 2.0 + 0.06, 1.0)));
  }

  if (uSubject == 1) {
    v = max(v * (1.0 - m), m);
  } else if (uSubject == 2) {
    float sc = sin(s * 0.058 + d * 0.16 - t * 1.9 + 1.4 * sin(s * 0.029 + d * 0.05 + t * 0.85)) + grain * 0.05;
    float hz = smoothstep(-0.04, 0.0, sc) * (1.0 - smoothstep(0.02, 0.32, sc));
    v = mix(v, 1.0 - 0.82 * hz, m);
  }

  float g = pow(clamp(v, 0.0, 1.0), 1.0 / 2.2);
  outColor = uTheme == 1 ? vec4(0.0, 0.0, 0.0, g) : vec4(g, g, g, g);
}`;

  const style = document.createElement('style');
  style.textContent =
    'line-field{display:block;position:relative;overflow:hidden;isolation:isolate}' +
    'line-field>canvas.line-field-canvas{position:absolute;inset:0;width:100%;height:100%;display:block;pointer-events:none;z-index:0}' +
    'line-field>:not(canvas.line-field-canvas){position:relative;z-index:1}';
  document.head.appendChild(style);

  const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
  const canvasOf = (w, h) => {
    const c = document.createElement('canvas');
    c.width = w;
    c.height = h;
    return c;
  };
  const fontAt = (font, px) => {
    const m = /^\s*((?:italic|oblique|normal)\s+)?((?:[1-9]00|bold|bolder|lighter|normal)\s+)?(.*)$/i.exec(font || '');
    return (m[1] || '') + (m[2] || '') + px + 'px ' + (m[3] || 'sans-serif');
  };

  /** The lights: how they travel along the lines (s, in units) and above them (d). */
  const POOLS = [
    { span: 'view', phase: 0.08, dir: 1, d0: 40, d1: 11, ws: 24, wd: 17, gain: 1.1 },
    { span: 'near', phase: 0.55, dir: -1, d0: 20, d1: 3, ws: 22, wd: 14, gain: 0.95 },
    { span: 'view', phase: 0.62, dir: 1, d0: 50, d1: 26, ws: 18, wd: 11, gain: 0.75 },
  ];
  const UNITS_PER_SECOND = 55;

  async function loadImage(src) {
    const img = new Image();
    const url = new URL(src, document.baseURI);
    if (/^https?:$/.test(url.protocol) && url.origin !== location.origin) img.crossOrigin = 'anonymous';
    img.src = url.href;
    await img.decode();
    return img;
  }

  async function drawPicture(o, W, H, ctx) {
    const img = await loadImage(o.src);
    const nw = img.naturalWidth || 300, nh = img.naturalHeight || 150;
    const k = 1024 / Math.max(nw, nh);
    const tw = Math.max(1, Math.round(nw * k)), th = Math.max(1, Math.round(nh * k));
    const work = canvasOf(tw, th);
    const wc = work.getContext('2d', { willReadFrequently: true });
    wc.drawImage(img, 0, 0, tw, th);
    const pixels = wc.getImageData(0, 0, tw, th);
    const p = pixels.data;
    const n = tw * th;
    let clear = 0;
    for (let i = 0; i < n; i++) if (p[i * 4 + 3] < 250) clear++;
    const byAlpha = clear > n / 100;
    const lum = (i) => (0.2126 * p[i * 4] + 0.7152 * p[i * 4 + 1] + 0.0722 * p[i * 4 + 2]) / 255;
    const ground = byAlpha ? 0 : (lum(0) + lum(tw - 1) + lum((th - 1) * tw) + lum(n - 1)) / 4;
    let x0 = tw, x1 = -1, y0 = th, y1 = -1;
    for (let y = 0; y < th; y++) {
      for (let x = 0; x < tw; x++) {
        const i = y * tw + x;
        let a;
        if (byAlpha) {
          a = p[i * 4 + 3] / 255;
        } else {
          a = ground > 0.5 ? 1 - lum(i) : lum(i);
          p[i * 4] = p[i * 4 + 1] = p[i * 4 + 2] = 255;
          p[i * 4 + 3] = Math.round(a * 255);
        }
        if (a >= 0.5) {
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    if (x1 < x0) throw new Error('no ink in ' + o.src);
    if (!byAlpha) wc.putImageData(pixels, 0, 0);
    const bw = x1 - x0 + 1, bh = y1 - y0 + 1;
    let scale = (o.size * H) / bh;
    if (bw * scale > 0.92 * W) scale = (0.92 * W) / bw;
    const left = o.x * W - (x0 + bw / 2) * scale;
    const top = o.y * H - (y0 + bh / 2) * scale;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(byAlpha ? img : work, left, top, tw * scale, th * scale);
  }

  async function drawText(o, W, H, ctx) {
    try { await document.fonts.load(fontAt(o.font, 100), o.text); } catch (e) { /* the fallback face draws */ }
    ctx.font = fontAt(o.font, 100);
    let m = ctx.measureText(o.text);
    const ink = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent;
    const wide = m.actualBoundingBoxLeft + m.actualBoundingBoxRight;
    let scale = (o.size * H) / Math.max(ink, 1);
    if (wide * scale > 0.92 * W) scale = (0.92 * W) / Math.max(wide, 1);
    ctx.font = fontAt(o.font, 100 * scale);
    m = ctx.measureText(o.text);
    const l = m.actualBoundingBoxLeft, r = m.actualBoundingBoxRight;
    const a = m.actualBoundingBoxAscent, d = m.actualBoundingBoxDescent;
    ctx.fillStyle = '#fff';
    ctx.textBaseline = 'alphabetic';
    ctx.fillText(o.text, o.x * W - (r - l) / 2, o.y * H - (d - a) / 2);
  }

  /** The subject's ink box and its smoothed top edge, read back from the mask. */
  function readSubject(mask, W, H, calm) {
    const p = mask.getContext('2d', { willReadFrequently: true }).getImageData(0, 0, W, H).data;
    let x0 = W, x1 = -1, y0 = H, y1 = -1;
    const top = new Float32Array(W).fill(NaN);
    for (let x = 0; x < W; x++) {
      for (let y = 0; y < H; y++) {
        if (p[(y * W + x) * 4 + 3] >= 128) {
          if (Number.isNaN(top[x])) top[x] = y;
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    if (x1 < x0) return null;
    const w = x1 - x0 + 1;
    const raw = new Float32Array(w);
    let last = -1;
    for (let i = 0; i < w; i++) {
      const y = top[x0 + i];
      if (Number.isNaN(y)) continue;
      raw[i] = y;
      if (last < 0) for (let k = 0; k < i; k++) raw[k] = y;
      else for (let k = last + 1; k < i; k++) raw[k] = raw[last] + (y - raw[last]) * (k - last) / (i - last);
      last = i;
    }
    for (let k = last + 1; k < w; k++) raw[k] = raw[last];
    const U = Math.max(x1 - x0 + 1, y1 - y0 + 1) / 80;
    const sigma = Math.max(1, calm * U);
    const reach = Math.ceil(sigma * 3);
    const weights = new Float32Array(reach * 2 + 1);
    for (let o = -reach; o <= reach; o++) weights[o + reach] = Math.exp(-(o * o) / (2 * sigma * sigma));
    const smooth = new Float32Array(w);
    for (let i = 0; i < w; i++) {
      let sum = 0, weight = 0;
      for (let o = -reach; o <= reach; o++) {
        const wgt = weights[o + reach];
        sum += raw[clamp(i + o, 0, w - 1)] * wgt;
        weight += wgt;
      }
      smooth[i] = sum / weight;
    }
    const yAt = (x) => {
      const f = clamp(x - x0, 0, w - 1);
      const i = Math.min(Math.floor(f), w - 2);
      return i < 0 ? smooth[0] : smooth[i] + (smooth[i + 1] - smooth[i]) * (f - i);
    };
    return { x0, x1: x1 + 1, y0, y1: y1 + 1, U, yAt };
  }

  function subjectSpine(sub, o, W, H) {
    const U = sub.U, R = (W + H) * 2;
    const slope = (a, b) => clamp((sub.yAt(b) - sub.yAt(a)) / Math.max(b - a, 1), -0.8, 0.8);
    const sr = o.right === 'level' ? 0 : slope(sub.x1 - 6 * U, sub.x1);
    const sl = o.left === 'level' ? 0 : slope(sub.x0, sub.x0 + 6 * U);
    const pts = [[sub.x1 + R, sub.yAt(sub.x1) + sr * R]];
    const step = Math.max(2, 2 * U);
    for (let x = sub.x1; x > sub.x0; x -= step) pts.push([x, sub.yAt(x)]);
    pts.push([sub.x0, sub.yAt(sub.x0)]);
    pts.push([sub.x0 - R, sub.yAt(sub.x0) - sl * R]);
    return { pts, U, crownX: sub.x0 + 0.69 * (sub.x1 - sub.x0), rightX: sub.x1, leftX: sub.x0 };
  }

  /** "rise": the line of the Perch bird's back, level to the right and falling away to the left. */
  function shapeSpine(o, W, H) {
    const U = (o.size * H) / 80, R = (W + H) * 2;
    const cx = o.x * W, cy = o.y * H;
    if (o.shape === 'level') {
      return { pts: [[cx + R, cy], [cx, cy], [cx - R, cy]], U, crownX: cx, rightX: cx + 24 * U, leftX: cx - 80 * U };
    }
    const P = (ux, uy) => [cx + (ux - 64) * U, cy - (uy - 80) * U];
    const pts = [[cx + R, cy], P(64, 80)];
    const c = [[64, 80], [52, 80], [40, 62], [27, 45]];
    for (let i = 1; i <= 24; i++) {
      const t = i / 24, u = 1 - t;
      const b = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t];
      pts.push(P(b[0] * c[0][0] + b[1] * c[1][0] + b[2] * c[2][0] + b[3] * c[3][0],
                 b[0] * c[0][1] + b[1] * c[1][1] + b[2] * c[2][1] + b[3] * c[3][1]));
    }
    pts.push(P(9, 31));
    const dx = 9 - 27, dy = 31 - 45, l = Math.hypot(dx, dy);
    pts.push(P(9 + (dx / l) * (R / U), 31 + (dy / l) * (R / U)));
    return { pts, U, crownX: cx, rightX: cx + 24 * U, leftX: cx - 55 * U };
  }

  /** Signed distance to the line (+ above) and length along it, on a grid of cells. */
  function buildField(spine, W, H, C) {
    const pts = spine.pts;
    const n = pts.length - 1;
    const sx = new Float64Array(n), sy = new Float64Array(n), dx = new Float64Array(n), dy = new Float64Array(n);
    const l2 = new Float64Array(n), len = new Float64Array(n), start = new Float64Array(n);
    let total = 0;
    for (let k = 0; k < n; k++) {
      sx[k] = pts[k][0]; sy[k] = pts[k][1];
      dx[k] = pts[k + 1][0] - sx[k]; dy[k] = pts[k + 1][1] - sy[k];
      l2[k] = Math.max(dx[k] * dx[k] + dy[k] * dy[k], 1e-9);
      len[k] = Math.sqrt(l2[k]);
      start[k] = total;
      total += len[k];
    }
    // The line runs one way in x (right to left), so y and length along it are functions of x.
    const at = (x) => {
      for (let k = 0; k < n; k++) {
        const xa = sx[k], xb = sx[k] + dx[k];
        if (x <= xa && x >= xb) {
          const h = dx[k] === 0 ? 0 : (x - xa) / dx[k];
          return { y: sy[k] + dy[k] * h, along: start[k] + len[k] * h };
        }
      }
      return x > sx[0] ? { y: sy[0], along: 0 } : { y: sy[n - 1] + dy[n - 1], along: total };
    };
    const crown = at(spine.crownX).along;
    const gw = Math.ceil(W / C) + 2, gh = Math.ceil(H / C) + 2;
    const ys = new Float64Array(gw);
    for (let i = 0; i < gw; i++) ys[i] = at(i * C).y;
    const data = new Float32Array(gw * gh * 2);
    for (let j = 0; j < gh; j++) {
      const py = j * C;
      for (let i = 0; i < gw; i++) {
        const px = i * C;
        let best = Infinity, along = 0;
        for (let k = 0; k < n; k++) {
          const ax = px - sx[k], ay = py - sy[k];
          let h = (ax * dx[k] + ay * dy[k]) / l2[k];
          h = h < 0 ? 0 : h > 1 ? 1 : h;
          const qx = ax - dx[k] * h, qy = ay - dy[k] * h;
          const dd = qx * qx + qy * qy;
          if (dd < best) { best = dd; along = start[k] + h * len[k]; }
        }
        const o = (j * gw + i) * 2;
        data[o] = py <= ys[i] ? Math.sqrt(best) : -Math.sqrt(best);
        data[o + 1] = along - crown;
      }
    }
    const U = spine.U;
    return {
      data, gw, gh, C,
      sRight: (at(spine.rightX).along - crown) / U,
      sLeft: (at(spine.leftX).along - crown) / U,
      sViewRight: (at(W).along - crown) / U,
      sViewLeft: (at(0).along - crown) / U,
    };
  }

  class LineField extends HTMLElement {
    static get observedAttributes() {
      return ['src', 'text', 'font', 'shape', 'subject', 'size', 'x', 'y', 'lines', 'gap', 'calm',
        'light', 'speed', 'rest', 'base', 'theme', 'mirror', 'left', 'right'];
    }

    connectedCallback() {
      if (this.canvas) return;
      this.canvas = document.createElement('canvas');
      this.canvas.className = 'line-field-canvas';
      this.canvas.setAttribute('aria-hidden', 'true');
      this.prepend(this.canvas);
      this.canvas.addEventListener('webglcontextlost', this.onLost = (e) => { e.preventDefault(); this.stop(); this.gl = null; });
      this.canvas.addEventListener('webglcontextrestored', this.onRestored = () => { if (this.initGL()) this.schedule(); });
      if (!this.initGL()) return;
      this.frame = 0;
      this.visible = true;
      this.pointer = { s: 0, d: 0, ts: 0, td: 0, gain: 0, until: 0 };
      this.t0 = performance.now();
      this.resizer = new ResizeObserver(() => this.schedule());
      this.resizer.observe(this);
      this.watcher = new IntersectionObserver((entries) => {
        this.visible = entries[entries.length - 1].isIntersecting;
        this.loop();
      });
      this.watcher.observe(this);
      this.onPointer = (e) => this.point(e);
      this.onVisibility = () => this.loop();
      this.onMotion = () => this.schedule();
      this.onFonts = () => { if (this.hasAttribute('text')) this.schedule(); };
      window.addEventListener('pointermove', this.onPointer, { passive: true });
      document.addEventListener('visibilitychange', this.onVisibility);
      motion.addEventListener('change', this.onMotion);
      if (document.fonts) document.fonts.addEventListener('loadingdone', this.onFonts);
      this.schedule();
    }

    disconnectedCallback() {
      this.stop();
      clearTimeout(this.timer);
      this.resizer && this.resizer.disconnect();
      this.watcher && this.watcher.disconnect();
      window.removeEventListener('pointermove', this.onPointer);
      document.removeEventListener('visibilitychange', this.onVisibility);
      motion.removeEventListener('change', this.onMotion);
      if (document.fonts) document.fonts.removeEventListener('loadingdone', this.onFonts);
      const lose = this.gl && this.gl.getExtension('WEBGL_lose_context');
      if (lose) lose.loseContext();
      if (this.canvas) this.canvas.remove();
      this.canvas = null;
      this.gl = null;
      this.ready = false;
    }

    attributeChangedCallback() {
      if (this.canvas) this.schedule();
    }

    initGL() {
      const gl = this.canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: false });
      if (!gl) {
        this.dataset.state = 'no-webgl';
        return false;
      }
      const shader = (type, source) => {
        const s = gl.createShader(type);
        gl.shaderSource(s, source);
        gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
        return s;
      };
      try {
        const program = gl.createProgram();
        gl.attachShader(program, shader(gl.VERTEX_SHADER, VERT));
        gl.attachShader(program, shader(gl.FRAGMENT_SHADER, FRAG));
        gl.bindAttribLocation(program, 0, 'p');
        gl.linkProgram(program);
        if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
        this.program = program;
      } catch (err) {
        this.dataset.state = 'error';
        console.error('line-field:', err);
        return false;
      }
      const buffer = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
      const texture = () => {
        const t = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, t);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        return t;
      };
      this.fieldTex = texture();
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      this.maskTex = texture();
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
      this.loc = {};
      for (const name of ['uField', 'uMask', 'uSize', 'uCell', 'uFieldSize', 'uUnit', 'uTime', 'uSeed', 'uLines', 'uFirst',
        'uGap', 'uRest', 'uPool', 'uGain', 'uSubject', 'uBaseY', 'uBaseSlide', 'uTheme']) {
        this.loc[name] = gl.getUniformLocation(this.program, name);
      }
      this.gl = gl;
      return true;
    }

    options() {
      const num = (name, def, lo, hi) => {
        const v = parseFloat(this.getAttribute(name));
        return Number.isFinite(v) ? clamp(v, lo, hi) : def;
      };
      const pick = (name, def, allowed) => {
        const v = (this.getAttribute(name) || '').trim().toLowerCase();
        return allowed.includes(v) ? v : def;
      };
      const src = this.getAttribute('src'), text = this.getAttribute('text');
      const hasSubject = !!(src || text);
      const light = pick('light', 'drift', ['drift', 'pointer', 'still', 'off']);
      return {
        src, text,
        font: this.getAttribute('font') || '600 sans-serif',
        shape: pick('shape', 'rise', ['rise', 'level']),
        subject: hasSubject ? pick('subject', 'fill', ['fill', 'chrome', 'none']) : 'none',
        size: num('size', 0.18, 0.01, 1),
        x: num('x', 0.5, -1, 2),
        y: num('y', 0.5, -1, 2),
        lines: Math.round(num('lines', 7, 1, 24)),
        gap: num('gap', 12.75, 2, 120),
        calm: num('calm', text ? 6 : 4, 0.5, 40),
        light: motion.matches && light !== 'off' ? 'still' : light,
        speed: num('speed', 0.6, 0, 5),
        rest: num('rest', 0.12, 0, 1),
        base: hasSubject && pick('base', 'on', ['on', 'off']) === 'on',
        theme: pick('theme', 'dark', ['dark', 'light']),
        mirror: this.hasAttribute('mirror'),
        left: pick('left', 'tangent', ['tangent', 'level']),
        right: pick('right', 'level', ['tangent', 'level']),
      };
    }

    schedule() {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => this.build(), 60);
    }

    async build() {
      if (!this.gl) return;
      const token = (this.token = (this.token || 0) + 1);
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const W = Math.max(2, Math.round(this.clientWidth * dpr));
      const H = Math.max(2, Math.round(this.clientHeight * dpr));
      const o = this.options();
      if (o.mirror) o.x = 1 - o.x;
      let mask = null, spine = null, sub = null;
      if (o.src || o.text) {
        mask = canvasOf(W, H);
        const ctx = mask.getContext('2d', { willReadFrequently: true });
        try {
          if (o.mirror) ctx.setTransform(-1, 0, 0, 1, W, 0);
          if (o.src) await drawPicture({ ...o, x: o.mirror ? 1 - o.x : o.x }, W, H, ctx);
          else await drawText({ ...o, x: o.mirror ? 1 - o.x : o.x }, W, H, ctx);
          ctx.setTransform(1, 0, 0, 1, 0, 0);
          sub = readSubject(mask, W, H, o.calm);
        } catch (err) {
          console.warn('line-field:', err);
          sub = null;
        }
        if (token !== this.token || !this.gl) return;
        if (sub) spine = subjectSpine(sub, o, W, H);
      }
      if (!spine) {
        spine = shapeSpine(o, W, H);
        o.subject = 'none';
        o.base = false;
      }
      const C = Math.max(2, Math.round(4 * dpr / 2));
      const field = buildField(spine, W, H, C);
      if (token !== this.token || !this.gl) return;

      const gl = this.gl;
      this.canvas.width = W;
      this.canvas.height = H;
      this.canvas.style.transform = o.mirror ? 'scaleX(-1)' : '';
      gl.bindTexture(gl.TEXTURE_2D, this.fieldTex);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 4);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RG32F, field.gw, field.gh, 0, gl.RG, gl.FLOAT, field.data);
      gl.bindTexture(gl.TEXTURE_2D, this.maskTex);
      if (mask && o.subject !== 'none') {
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, mask);
      } else {
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
      }
      this.o = o;
      this.W = W;
      this.H = H;
      this.U = spine.U;
      this.field = field;
      this.baseY = o.base && sub ? sub.y1 + 1.4 * spine.U : -1;
      this.ready = true;
      this.dataset.state = 'ready';
      this.stop();
      this.loop();
      this.dispatchEvent(new Event('ready'));
    }

    /** Where the lights are at time t (units). */
    pools(t) {
      const f = this.field, o = this.o;
      const out = new Float32Array(16), gains = new Float32Array(4);
      if (o.light === 'off') return { out, gains };
      const dim = o.light === 'pointer' ? 0.45 : 1;
      POOLS.forEach((p, i) => {
        let a, b;
        if (p.span === 'near') { a = f.sLeft + 160; b = f.sRight + 20; }
        else { a = Math.min(f.sViewRight, f.sRight - 160) - 60; b = Math.max(f.sViewLeft, f.sLeft + 120) + 60; }
        if (p.dir < 0) [a, b] = [b, a];
        const period = Math.abs(b - a) / UNITS_PER_SECOND;
        const k = (((t / period + p.phase) % 1) + 1) % 1;
        const e = 1 - Math.pow(1 - k, 1.6);
        out[i * 4] = a + (b - a) * k;
        out[i * 4 + 1] = p.d0 + (p.d1 - p.d0) * e;
        out[i * 4 + 2] = p.ws;
        out[i * 4 + 3] = p.wd;
        gains[i] = p.gain * dim * Math.pow(Math.sin(Math.PI * k), 0.6);
      });
      const q = this.pointer;
      out[12] = q.s; out[13] = q.d; out[14] = 26; out[15] = 16;
      gains[3] = q.gain;
      return { out, gains };
    }

    point(e) {
      if (!this.ready || this.o.light !== 'pointer') return;
      const r = this.getBoundingClientRect();
      const inside = e.clientX >= r.left && e.clientX <= r.right && e.clientY >= r.top && e.clientY <= r.bottom;
      if (!inside) return;
      let x = ((e.clientX - r.left) / r.width) * this.W;
      const y = ((e.clientY - r.top) / r.height) * this.H;
      if (this.o.mirror) x = this.W - x;
      const f = this.field;
      const gx = clamp(x / f.C, 0, f.gw - 1.001), gy = clamp(y / f.C, 0, f.gh - 1.001);
      const i = Math.floor(gx), j = Math.floor(gy), u = gx - i, v = gy - j;
      const at = (ii, jj, c) => f.data[((jj * f.gw) + ii) * 2 + c];
      const sample = (c) => (at(i, j, c) * (1 - u) + at(i + 1, j, c) * u) * (1 - v) + (at(i, j + 1, c) * (1 - u) + at(i + 1, j + 1, c) * u) * v;
      this.pointer.td = sample(0) / this.U;
      this.pointer.ts = sample(1) / this.U;
      if (this.pointer.gain < 0.02) { this.pointer.d = this.pointer.td; this.pointer.s = this.pointer.ts; }
      this.pointer.until = performance.now() + 1400;
    }

    loop() {
      if (!this.ready || !this.gl) return;
      const animate = this.o.light !== 'still' && this.o.light !== 'off' && this.visible && !document.hidden;
      if (!animate) {
        this.stop();
        this.draw(6, 1);
        return;
      }
      if (this.raf) return;
      const tick = (now) => {
        this.raf = requestAnimationFrame(tick);
        if (now - (this.last || 0) < 31) return;
        this.last = now;
        const q = this.pointer;
        const target = now < q.until ? 1.3 : 0;
        q.gain += (target - q.gain) * 0.08;
        q.s += (q.ts - q.s) * 0.16;
        q.d += (q.td - q.d) * 0.16;
        this.frame = (this.frame + 1) % 997;
        this.draw(((now - this.t0) / 1000) * this.o.speed + 6, this.frame);
      };
      this.raf = requestAnimationFrame(tick);
    }

    stop() {
      if (this.raf) cancelAnimationFrame(this.raf);
      this.raf = 0;
    }

    draw(t, seed) {
      const gl = this.gl, L = this.loc, o = this.o;
      if (!gl || !this.ready) return;
      this.lastT = t;
      const { out, gains } = this.pools(t);
      gl.viewport(0, 0, this.W, this.H);
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.useProgram(this.program);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.fieldTex);
      gl.uniform1i(L.uField, 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, this.maskTex);
      gl.uniform1i(L.uMask, 1);
      gl.uniform2f(L.uSize, this.W, this.H);
      gl.uniform1f(L.uCell, this.field.C);
      gl.uniform2i(L.uFieldSize, this.field.gw, this.field.gh);
      gl.uniform1f(L.uUnit, this.U);
      gl.uniform1f(L.uTime, t);
      gl.uniform1f(L.uSeed, seed);
      gl.uniform1f(L.uLines, o.lines);
      gl.uniform1f(L.uFirst, -0.2745 * (o.lines - 1) * o.gap);
      gl.uniform1f(L.uGap, o.gap);
      gl.uniform1f(L.uRest, Math.pow(o.rest, 2.2));
      gl.uniform4fv(L.uPool, out);
      gl.uniform1fv(L.uGain, gains);
      gl.uniform1i(L.uSubject, o.subject === 'fill' ? 1 : o.subject === 'chrome' ? 2 : 0);
      gl.uniform1f(L.uBaseY, this.baseY);
      const slide = ((t / 11) % 1) * this.W * 1.4 - this.W * 0.2;
      gl.uniform1f(L.uBaseSlide, slide);
      gl.uniform1i(L.uTheme, o.theme === 'light' ? 1 : 0);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    }

    /** The current frame as a PNG data URL (for posters, covers and stills). */
    snapshot() {
      if (!this.ready) return null;
      this.draw(this.lastT || 6, this.frame || 1);
      return this.canvas.toDataURL('image/png');
    }
  }

  customElements.define('line-field', LineField);
})();
