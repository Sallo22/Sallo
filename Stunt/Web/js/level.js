'use strict';
// Handcrafted level layouts built from a library of segments. Every location has its own
// designed sequence, so tracks never repeat; small seeded variation only changes details.

class LevelBuilder {
  constructor(loc) {
    this.loc = loc;
    this.rng = new RNG(1000 + loc.id * 7919);
    this.pts = [[-60, 0], [0, 0]];
    this.x = 0; this.y = 0;
    this.surf = []; this.solids = []; this.coins = []; this.props = []; this.pits = [];
    this.jumps = []; this.cams = []; this.posts = []; this.lights = []; this.checkpoints = [];
    this.signs = []; this.boosts = []; this.features = [];
  }
  pt(x, y) { this.x = x; this.y = y; this.pts.push([x, y]); }
  flat(len) {
    const n = Math.max(1, Math.round(len / 4));
    for (let i = 1; i <= n; i++) this.pt(this.x + len / n, this.y);
  }
  bez(p1x, p1y, ex, ey, n) {
    const x0 = this.x, y0 = this.y;
    for (let i = 1; i <= n; i++) {
      const t = i / n, u = 1 - t;
      this.pt(u * u * x0 + 2 * u * t * (x0 + p1x) + t * t * (x0 + ex), u * u * y0 + 2 * u * t * (y0 + p1y) + t * t * (y0 + ey));
    }
  }
  // Ramp that starts flat and ends at `deg` degrees after rising h over length len.
  rampUp(len, h, deg) {
    const k = h / Math.tan(deg * Math.PI / 180);
    this.bez(Math.max(0.1, len - k), 0, len, h, Math.max(6, Math.round(len * 1.6)));
  }
  // Ramp that starts at -deg and eases to flat, dropping h over len.
  // Smooth S-curve (rounded knuckle + run-out) so landings never catch an edge.
  rampDown(len, h, deg) {
    len = Math.max(len, h * 1.5 / Math.tan(Math.min(deg, 32) * Math.PI / 180));
    const x0 = this.x, y0 = this.y, n = Math.max(8, Math.round(len * 1.6));
    for (let i = 1; i <= n; i++) { const t = i / n; this.pt(x0 + len * t, y0 - h * t * t * (3 - 2 * t)); }
  }
  roll(len, amp, waves) {
    const x0 = this.x, y0 = this.y, n = Math.round(len * 1.2);
    for (let i = 1; i <= n; i++) {
      const t = i / n;
      this.pt(x0 + len * t, y0 + amp * (1 - Math.cos(t * TAU * waves)) * 0.5);
    }
  }
  slope(len, dy) {
    const x0 = this.x, y0 = this.y, n = Math.max(4, Math.round(len / 1.5));
    for (let i = 1; i <= n; i++) {
      const t = i / n;
      this.pt(x0 + len * t, y0 + dy * smooth(t));
    }
  }
  setSurf(x0, x1, type) { this.surf.push({ x0, x1, type }); }
  coinArc(x0, y0, vx, vy, count, step) {
    for (let i = 1; i <= count; i++) {
      const t = i * step;
      this.coins.push({ x: x0 + vx * t, y: y0 + 1.4 + vy * t - 10 * t * t });
    }
  }
  coinLine(x0, len, h, gap) {
    for (let x = x0; x < x0 + len; x += gap || 2.2) this.coins.push({ x, y: h + 1.3 });
  }
  // ---- composite pieces ----
  kicker(h, deg, landLen, opts) {
    opts = opts || {};
    const len = h * 3.2, rx0 = this.x, ry0 = this.y;
    this.rampUp(len, h, deg);
    const lipX = this.x, lipY = this.y;
    this.features.push({ type: 'ramp', x0: rx0, x1: lipX, y0: ry0, h, style: this.loc.key });
    const v = opts.v || 17, a = deg * Math.PI / 180;
    // steep back face down to base
    this.pt(this.x + 0.5, this.y - h * 0.5);
    let run = 1.5, clear = null;
    if (opts.cars) {
      for (let i = 0; i < opts.cars; i++) this.solid(opts.cop && i === 0 ? 'cop' : 'car', this.x + 0.6 + i * 4.6, this.y);
      run = 0.6 + opts.cars * 4.6;
    }
    if (h >= 1.8 || opts.cars) {
      // landing hill: sloped face up to a deck, then a long downslope to soak the impact
      const lh = Math.min(h * 0.6, 1.9);
      this.flat(run);
      this.pt(this.x + lh * 0.8, this.y + lh);
      clear = { x: this.x + 0.6, y: this.y };
      this.flat(1.2);
      this.rampDown(Math.max(8, lh * 4.2), lh, 24);
    }
    this.flat(landLen || 8);
    this.jumps.push({ lip: lipX, y: lipY, deg, kind: 'kicker', land: this.x, clear });
    if (!opts.noCoins) this.coinArc(lipX, lipY, v * Math.cos(a), v * Math.sin(a), 6, 0.13);
  }
  gap(h, deg, width, landH, opts) {
    opts = opts || {};
    const rx0 = this.x, ry0 = this.y;
    this.rampUp(h * 3, h, deg);
    const lipX = this.x, lipY = this.y, a = deg * Math.PI / 180, v = opts.v || 17;
    const pitTop = Math.min(lipY - h, lipY - 1);
    this.pt(this.x + 0.3, pitTop - 6);
    this.features.push({ type: 'ramp', x0: rx0, x1: lipX, y0: ry0, h, style: this.loc.key });
    this.pits.push({ x0: lipX, x1: lipX + width, y: pitTop - 6, top: pitTop, kind: opts.pit || this.loc.key });
    this.pt(lipX + width, pitTop - 6);
    // landing deck then downslope
    this.pt(lipX + width + 0.2, lipY + (landH || 0));
    this.flat(1.5);
    this.rampDown(10 + h * 2, (lipY + (landH || 0)) - (lipY - h), 28);
    this.jumps.push({ lip: lipX, y: lipY, deg, kind: 'gap', land: lipX + width, clear: { x: lipX + width + 0.8, y: lipY + (landH || 0) } });
    this.coinArc(lipX, lipY, v * Math.cos(a), v * Math.sin(a), 7, 0.12);
  }
  tabletop(h, top, deg) {
    this.rampUp(h * 3, h, deg);
    const lipX = this.x, lipY = this.y;
    this.flat(top);
    this.rampDown(h * 4, h, 24);
    this.jumps.push({ lip: lipX, y: lipY, deg, kind: 'table', land: this.x, clear: { x: lipX + top * 0.45, y: lipY } });
    this.coinArc(lipX, lipY, 16 * Math.cos(deg * Math.PI / 180), 16 * Math.sin(deg * Math.PI / 180), 6, 0.12);
  }
  // Stairs ride as a smooth incline over the step noses (a bike skims the edges);
  // the actual step profile is kept for drawing only.
  stairsDown(steps, rise, run) {
    const f = { type: 'stairs', x0: this.x, x1: this.x + steps * run, y0: this.y, y1: this.y - steps * rise, dir: -1, prof: [] };
    let x = this.x, y = this.y; f.prof.push([x, y]);
    for (let i = 0; i < steps; i++) { x += run; f.prof.push([x, y]); y -= rise; f.prof.push([x, y]); }
    this.features.push(f);
    this.pt(this.x + run * 0.5, this.y - rise * 0.15);
    this.pt(f.x1 - run * 0.5, f.y1 + rise * 0.15);
    this.pt(f.x1 + run * 0.6, f.y1);
    this.flat(4);
  }
  stairsUp(steps, rise, run) {
    const sx = this.x + run * 0.8;
    const f = { type: 'stairs', x0: sx, x1: sx + steps * run, y0: this.y, y1: this.y + steps * rise, dir: 1, prof: [] };
    let x = sx, y = this.y; f.prof.push([x, y]);
    for (let i = 0; i < steps; i++) { y += rise; f.prof.push([x, y]); x += run; f.prof.push([x, y]); }
    this.features.push(f);
    this.pt(sx + run * 0.5, this.y + rise * 0.85);
    this.pt(f.x1 - run * 0.5, f.y1 - rise * 0.05);
    this.pt(f.x1, f.y1);
  }
  whoops(n, amp, w) { this.roll(n * w, amp, n); }
  stepUp(h, len) { this.rampUp(h * 2.6, h, 32); this.flat(len || 6); }
  drop(h) { this.pt(this.x + 0.3, this.y - h); this.flat(1); this.rampDown(h * 2.2, 0.01, 20); this.flat(6); }
  solid(kind, x, y, tag) {
    const S = { car: [4.4, 1.45], bus: [11, 3.1], container: [6.2, 2.6], pipe: [5, 1.2], barrier: [2.2, 1.0], cop: [4.6, 1.5] };
    const [w, h] = S[kind];
    this.solids.push({ kind, x, y, w, h, tag, color: this.rng.pick(['#c0392b', '#2e86de', '#e1b12c', '#8e9aaf', '#f5f6fa', '#27ae60', '#6c5ce7']) });
    return this.solids[this.solids.length - 1];
  }
  carJump(cars, cop) { this.flat(3); this.kicker(2.1, 30, 10, { cars, cop, v: 18 }); }
  busJump() {
    this.flat(4);
    const rx0 = this.x, ry0 = this.y;
    this.rampUp(9.5, 3.4, 30);
    const lipX = this.x, lipY = this.y;
    this.features.push({ type: 'ramp', x0: rx0, x1: lipX, y0: ry0, h: 3.4, style: this.loc.key });
    this.pt(this.x + 0.3, this.y - 3.4);
    this.solid('bus', this.x + 2.2, this.y);
    this.flat(14);
    this.pt(this.x + 0.3, this.y + 3.0);
    this.flat(1.5);
    this.rampDown(13, 3.0, 24);
    this.flat(6);
    this.jumps.push({ lip: lipX, y: lipY, deg: 30, kind: 'bus', land: lipX + 16, clear: { x: lipX + 15.5, y: lipY - 0.4 } });
    this.coinArc(lipX, lipY, 19 * Math.cos(0.52), 19 * Math.sin(0.52), 8, 0.12);
  }
  // Big ramp onto a two-high stack, then drop down the "steps" of containers.
  containerStack() {
    this.flat(4);
    const rx0 = this.x, ry0 = this.y;
    this.rampUp(15, 5.6, 26);
    const lipX = this.x, top = this.y;
    this.features.push({ type: 'ramp', x0: rx0, x1: lipX, y0: ry0, h: 5.6, style: this.loc.key });
    this.pt(this.x + 0.2, ry0);
    const base = this.y, cx = this.x + 1.2;
    this.solid('container', cx, base); this.solid('container', cx, base + 2.6);
    this.solid('container', cx + 6.3, base); this.solid('container', cx + 6.3, base + 2.6);
    this.solid('container', cx + 12.6, base);
    this.flat(26);
    this.jumps.push({ lip: lipX, y: top, deg: 26, kind: 'stack', land: cx + 12.6, clear: { x: cx + 2, y: top - 0.4 } });
    this.coinLine(cx + 1, 6, base + 6.2, 1.9);
  }
  boostPad() { this.boosts.push({ x: this.x + 2, y: this.y }); this.flat(5); }
  checkpoint() { this.checkpoints.push({ x: this.x + 1, y: this.y }); this.flat(4); }
  cam() { this.cams.push({ x: this.x + 4, y: this.y }); this.flat(8); }
  post() { this.posts.push({ x: this.x + 6, y: this.y }); this.flat(12); }
  surfaceRun(len, type) { const x0 = this.x; this.flat(len); this.setSurf(x0, this.x, type); }

  finish() {
    this.flat(6);
    this.finishX = this.x + 2;
    this.flat(70);
    this.pt(this.x + 40, this.y);
  }
}

// Design scripts. Each entry: [name, ...args]
const LEVEL_SCRIPTS = {
  winter: [
    ['flat', 30], ['sign', 'Газ — вперёд'], ['whoops', 3, 0.5, 6], ['flat', 10], ['sign', 'Наклоняйся назад — вилли'], ['surfaceRun', 24, 'snow'],
    ['kicker', 1.3, 24, 10], ['coins', 18], ['flat', 10], ['checkpoint'], ['sign', 'В воздухе жми ТРЮК'], ['tabletop', 1.8, 10, 28],
    ['surfaceRun', 28, 'ice'], ['flat', 6], ['kicker', 2.0, 30, 12], ['post'], ['stairsDown', 6, 0.35, 1.1], ['checkpoint'],
    ['hill', 34, 5.5], ['surfaceRun', 20, 'snow'], ['carJump', 1], ['flat', 10], ['gap', 2.0, 28, 7, 0], ['checkpoint'],
    ['whoops', 4, 0.8, 7], ['surfaceRun', 22, 'ice'], ['tabletop', 2.4, 14, 30], ['cam'], ['flat', 8], ['kicker', 2.6, 32, 14],
    ['checkpoint'], ['stepUp', 1.6, 10], ['drop', 2.2], ['carJump', 2], ['flat', 8], ['coins', 24], ['finish'],
  ],
  night: [
    ['flat', 30], ['coins', 20], ['kicker', 1.6, 26, 10], ['light'], ['flat', 12], ['carJump', 1], ['checkpoint'], ['cam'],
    ['surfaceRun', 16, 'puddle'], ['tabletop', 2.2, 12, 30], ['stairsUp', 5, 0.3, 1.2], ['flat', 8], ['stairsDown', 8, 0.3, 1.0],
    ['checkpoint'], ['busJump'], ['post'], ['gap', 2.4, 30, 9, 0], ['checkpoint'], ['whoops', 5, 0.7, 6],
    ['surfaceRun', 20, 'puddle'], ['carJump', 2, true], ['flat', 10], ['hill', 40, 7], ['cam'], ['checkpoint'],
    ['kicker', 3.0, 34, 16], ['flat', 10], ['tabletop', 2.8, 16, 32], ['coins', 26], ['drop', 3], ['carJump', 3], ['finish'],
  ],
  garages: [
    ['flat', 28], ['surfaceRun', 18, 'mud'], ['kicker', 1.8, 28, 10], ['flat', 6], ['stepUp', 2.6, 24], ['coins', 22], ['drop', 2.6],
    ['checkpoint'], ['post'], ['surfaceRun', 14, 'puddle'], ['gap', 2.2, 30, 8, 1.0], ['whoops', 6, 0.9, 5.5], ['checkpoint'],
    ['carJump', 2, true], ['surfaceRun', 26, 'mud'], ['cam'], ['tabletop', 2.6, 18, 30], ['flat', 8], ['stepUp', 2.6, 30],
    ['kicker', 2.0, 30, 8, true], ['drop', 2.6], ['checkpoint'], ['hill', 36, 6], ['gap', 2.8, 32, 11, 0], ['surfaceRun', 20, 'mud'],
    ['checkpoint'], ['busJump'], ['post'], ['whoops', 4, 1.0, 7], ['kicker', 3.2, 35, 18], ['finish'],
  ],
  build: [
    ['flat', 28], ['coins', 16], ['containerStack'], ['checkpoint'], ['surfaceRun', 18, 'gravel'], ['kicker', 2.4, 30, 12],
    ['stairsUp', 6, 0.35, 1.0], ['flat', 10], ['gap', 2.6, 30, 10, -1], ['checkpoint'], ['post'], ['carJump', 2],
    ['surfaceRun', 22, 'sand'], ['tabletop', 3.0, 18, 32], ['containerStack'], ['checkpoint'], ['cam'], ['hill', 44, 8],
    ['gap', 3.0, 33, 13, 0], ['whoops', 5, 1.0, 6.5], ['checkpoint'], ['busJump'], ['stairsDown', 10, 0.35, 0.9], ['flat', 8],
    ['kicker', 3.6, 36, 20], ['coins', 24], ['carJump', 3, true], ['finish'],
  ],
  quarry: [
    ['flat', 28], ['surfaceRun', 20, 'sand'], ['hill', 40, 7], ['kicker', 2.6, 32, 14], ['checkpoint'], ['coins', 20],
    ['whoops', 7, 1.1, 6], ['gap', 2.8, 32, 12, 0], ['surfaceRun', 24, 'sand'], ['checkpoint'], ['post'],
    ['tabletop', 3.4, 20, 34], ['hill', 50, 10], ['surfaceRun', 14, 'puddle'], ['kicker', 3.0, 34, 16], ['checkpoint'], ['cam'],
    ['carJump', 2], ['gap', 3.2, 34, 15, 1.5], ['surfaceRun', 26, 'sand'], ['checkpoint'], ['busJump'], ['hill', 46, 9],
    ['whoops', 5, 1.3, 7], ['kicker', 4.0, 38, 22], ['coins', 26], ['finish'],
  ],
  port: [
    ['flat', 28], ['coins', 22], ['carJump', 1, true], ['containerStack'], ['checkpoint'], ['cam'], ['surfaceRun', 18, 'puddle'],
    ['gap', 2.8, 32, 12, 0], ['post'], ['busJump'], ['checkpoint'], ['stairsDown', 8, 0.35, 1.0], ['kicker', 3.0, 34, 14],
    ['tabletop', 3.2, 20, 33], ['checkpoint'], ['cam'], ['containerStack'], ['gap', 3.2, 34, 14, 1.0], ['whoops', 6, 1.0, 6],
    ['checkpoint'], ['post'], ['carJump', 3, true], ['hill', 44, 8], ['kicker', 3.8, 37, 20], ['checkpoint'], ['busJump'],
    ['gap', 3.6, 36, 16, 0], ['coins', 30], ['finish'],
  ],
};

function buildLevel(loc) {
  const b = new LevelBuilder(loc);
  const script = LEVEL_SCRIPTS[loc.key];
  for (const step of script) {
    const [name, ...a] = step;
    switch (name) {
      case 'flat': b.flat(a[0]); break;
      case 'whoops': b.whoops(a[0], a[1], a[2]); break;
      case 'surfaceRun': b.surfaceRun(a[0], a[1]); break;
      case 'kicker': b.kicker(a[0], a[1], a[2], a[3] ? { cars: 1, cop: true } : null); break;
      case 'tabletop': b.tabletop(a[0], a[1], a[2]); break;
      case 'gap': b.gap(a[0], a[1], a[2], a[3]); break;
      case 'stairsDown': b.stairsDown(a[0], a[1], a[2]); break;
      case 'stairsUp': b.stairsUp(a[0], a[1], a[2]); b.flat(4); break;
      case 'stepUp': b.stepUp(a[0], a[1]); break;
      case 'drop': b.drop(a[0]); break;
      case 'carJump': b.carJump(a[0], a[1]); break;
      case 'busJump': b.busJump(); break;
      case 'containerStack': b.containerStack(); break;
      case 'hill': b.slope(a[0] * 0.5, a[1]); b.flat(4); b.slope(a[0] * 0.5, -a[1]); break;
      case 'checkpoint': b.checkpoint(); break;
      case 'cam': b.cam(); break;
      case 'post': b.post(); break;
      case 'light': b.lights.push({ x: b.x }); break;
      case 'coins': b.coinLine(b.x + 2, a[0], b.y); b.flat(a[0] + 2); break;
      case 'sign': b.signs.push({ x: b.x + 6, y: b.y, text: a[0] }); break;
      case 'finish': b.finish(); break;
    }
  }
  const L = {
    loc, lights: b.lights, pts: b.pts, surf: b.surf, solids: b.solids, coins: b.coins, pits: b.pits, jumps: b.jumps, cams: b.cams,
    features: b.features, posts: b.posts, checkpoints: b.checkpoints, signs: b.signs, finish: b.finishX, end: b.x, boosts: b.boosts,
  };
  // column lookup for height queries
  L.heightAt = (x) => groundHeight(L, x);
  L.surfAt = (x) => {
    for (const s of L.surf) if (x >= s.x0 && x <= s.x1) return s.type;
    return 'asphalt';
  };
  return L;
}

function groundHeight(L, x) {
  const p = L.pts;
  let lo = 0, hi = p.length - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (p[m][0] <= x) lo = m; else hi = m; }
  const a = p[lo], c = p[hi];
  if (c[0] === a[0]) return Math.max(a[1], c[1]);
  return a[1] + (c[1] - a[1]) * clamp((x - a[0]) / (c[0] - a[0]), 0, 1);
}
// Height including the tops of parked cars, buses and containers (for AI riders).
function topHeight(L, x) {
  let h = groundHeight(L, x);
  for (const s of L.solids) if (x > s.x - 0.2 && x < s.x + s.w + 0.2) h = Math.max(h, s.y + s.h);
  return h;
}
