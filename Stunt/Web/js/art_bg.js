'use strict';
// Locations: palettes, parallax scenery, terrain, ramps, traffic, props and weather.

const PALETTES = {
  winter: { sky: ['#6fa3db', '#bcd7f0', '#eef4fb'], sun: '#fffbe8', sunY: 0.2, fog: '#dce8f5', ridge: '#a9bfd8',
    far: '#8fa6c4', mid: '#6d84a3', near: '#4f6584', ground: ['#5d6f86', '#36435a'], cap: '#f7fbff', capEdge: '#c6d7ea', win: '#f6d98a', light: 0.15 },
  night: { sky: ['#070b22', '#1c1d4a', '#4b2f63'], moon: '#f2f0dc', sunY: 0.16, fog: '#2a2552', ridge: '#1b1d3d',
    far: '#23264d', mid: '#1a1c3a', near: '#121329', ground: ['#2a2c38', '#15161d'], cap: '#5b5f6e', capEdge: '#9aa0b4', win: '#ffd27a', light: 1 },
  garages: { sky: ['#f08a5d', '#f9c58d', '#fde8c4'], sun: '#fff3d1', sunY: 0.3, fog: '#f6cfa0', ridge: '#d99a6c',
    far: '#bf7c5a', mid: '#94604a', near: '#6b4334', ground: ['#6b4a35', '#3b2a20'], cap: '#8a9a3c', capEdge: '#b8c45a', win: '#fde68a', light: 0.25 },
  build: { sky: ['#4aa6e8', '#9fd3f5', '#f4ead2'], sun: '#fffbe0', sunY: 0.14, fog: '#dbe7ee', ridge: '#a5bccb',
    far: '#93aabb', mid: '#6f8597', near: '#56606b', ground: ['#8a7660', '#4f4234'], cap: '#a99577', capEdge: '#cbb994', win: '#ffe9a8', light: 0 },
  quarry: { sky: ['#3f9be0', '#8fcdf2', '#fde6b6'], sun: '#fff8d8', sunY: 0.12, fog: '#f3dcb2', ridge: '#e0b47a',
    far: '#d49d62', mid: '#b97d48', near: '#7d5a37', ground: ['#c98d4e', '#7b4f2b'], cap: '#e8c07e', capEdge: '#f6dba6', win: '#fff', light: 0 },
  port: { sky: ['#050a16', '#13253d', '#2f4a66'], moon: '#dfe8f5', sunY: 0.18, fog: '#1d3048', ridge: '#132238',
    far: '#18283d', mid: '#111d2e', near: '#0b1320', ground: ['#323a47', '#171c24'], cap: '#5d6878', capEdge: '#8d9bb0', win: '#ffcf6b', light: 1 },
};

const SURF_LOOK = {
  snow: ['#ffffff', '#d9e7f5'], ice: ['#bfe8ff', '#7cc6ef'], mud: ['#5a3a22', '#3e2716'], sand: ['#f0cd8c', '#d8a865'],
  puddle: ['#7fb7e0', '#3f78a8'], gravel: ['#a59b8c', '#7e7466'], asphalt: null,
};

// ---------- Scenery generation ----------
const LAYER_SPEC = {
  winter: [
    { f: 0.12, s: 0.2, dy: -0.02, ridge: 1, gap: [6, 16], items: [['panel', 4], ['tower', 1], ['chimney', 1]] },
    { f: 0.32, s: 0.34, dy: 0.06, gap: [3, 10], items: [['panel', 4], ['pine', 3], ['birch', 2]] },
    { f: 0.62, s: 0.55, dy: 0.1, gap: [2, 7], items: [['pine', 3], ['birch', 3], ['garage', 2], ['fence', 2], ['lamp', 2], ['snowman', 1]] },
  ],
  night: [
    { f: 0.1, s: 0.2, dy: -0.04, gap: [1, 5], items: [['tower', 5], ['panel', 3]] },
    { f: 0.3, s: 0.34, dy: 0.05, gap: [2, 7], items: [['panel', 5], ['tower', 2], ['billboard', 1]] },
    { f: 0.62, s: 0.55, dy: 0.1, gap: [2, 7], items: [['kiosk', 2], ['lamp', 4], ['tree', 2], ['fence', 1], ['busstop', 1]] },
  ],
  garages: [
    { f: 0.12, s: 0.2, dy: -0.02, ridge: 1, gap: [3, 9], items: [['tree', 5], ['panel', 2], ['chimney', 1]] },
    { f: 0.32, s: 0.34, dy: 0.06, gap: [2, 6], items: [['garage', 5], ['tree', 3], ['pole', 2]] },
    { f: 0.62, s: 0.55, dy: 0.1, gap: [2, 6], items: [['garage', 4], ['tree', 3], ['fence', 2], ['wreck', 1], ['pole', 2]] },
  ],
  build: [
    { f: 0.1, s: 0.2, dy: -0.03, gap: [2, 8], items: [['tower', 4], ['panel', 2], ['crane', 2]] },
    { f: 0.3, s: 0.34, dy: 0.05, gap: [4, 10], items: [['skeleton', 3], ['crane', 2], ['panel', 1]] },
    { f: 0.62, s: 0.55, dy: 0.1, gap: [2, 7], items: [['fence', 4], ['pile', 2], ['cabin', 2], ['lamp', 1], ['cones', 2]] },
  ],
  quarry: [
    { f: 0.1, s: 0.2, dy: -0.06, ridge: 2, gap: [8, 20], items: [['pine', 2]] },
    { f: 0.3, s: 0.34, dy: 0.04, ridge: 1, gap: [3, 9], items: [['pine', 4], ['dacha', 3], ['tree', 2]] },
    { f: 0.62, s: 0.55, dy: 0.1, gap: [3, 9], items: [['dacha', 3], ['pine', 2], ['excavator', 1], ['fence', 1], ['bush', 3]] },
  ],
  port: [
    { f: 0.1, s: 0.2, dy: -0.03, gap: [3, 12], items: [['ship', 2], ['portcrane', 2], ['tower', 1]] },
    { f: 0.3, s: 0.34, dy: 0.05, gap: [1, 6], items: [['stack', 5], ['portcrane', 2]] },
    { f: 0.62, s: 0.55, dy: 0.1, gap: [2, 6], items: [['stack', 3], ['lamp', 4], ['bollard', 2], ['fence', 1]] },
  ],
};
const ITEM_W = { panel: [14, 26], tower: [7, 12], chimney: [3, 3], pine: [3, 4], birch: [2.6, 3.4], tree: [4, 6], garage: [10, 22],
  fence: [8, 16], lamp: [2, 2], snowman: [2, 2], billboard: [8, 8], kiosk: [4, 4], busstop: [6, 6], pole: [2, 2], wreck: [4.2, 4.2],
  crane: [16, 22], skeleton: [14, 22], pile: [5, 8], cabin: [6, 6], cones: [3, 4], dacha: [6, 8], excavator: [7, 7], bush: [2, 3],
  ship: [40, 60], portcrane: [14, 18], stack: [7, 14], bollard: [1, 1] };

function makeScenery(L) {
  const key = L.loc.key, rng = new RNG(1000 + L.loc.id * 77), layers = [];
  for (const spec of LAYER_SPEC[key]) {
    const els = [], total = spec.items.reduce((a, b) => a + b[1], 0);
    let x = -80;
    const end = (L.end + 200) * spec.f / spec.s + 160;
    while (x < end) {
      let r = rng.next() * total, kind = spec.items[0][0];
      for (const [k, w] of spec.items) { r -= w; if (r <= 0) { kind = k; break; } }
      const wr = ITEM_W[kind], w = rng.r(wr[0], wr[1]);
      els.push({ kind, x, w, seed: rng.int(0, 1e9), h: rng.next(), v: rng.next() });
      x += w + rng.r(spec.gap[0], spec.gap[1]);
    }
    layers.push({ spec, els });
  }
  // ground decorations (world space)
  const deco = [];
  for (let x = 5; x < L.end; x += rng.r(3, 9)) deco.push({ x, k: rng.int(0, 4), s: rng.r(0.6, 1.3), d: rng.r(0.4, 2.2) });
  // night lamps along the road
  const lamps = L.lights.map((l) => l.x);
  if (L.loc.night) for (let x = 20; x < L.end; x += rng.r(22, 34)) lamps.push(x);
  return { layers, deco, lamps, rng, particles: [], stars: Array.from({ length: 90 }, () => [rng.next(), rng.next() * 0.55, rng.r(0.5, 1.8)]) };
}

// ---------- Sky ----------
function drawSky(ctx, W, H, pal, cam, t, sc) {
  const g = ctx.createLinearGradient(0, 0, 0, H);
  g.addColorStop(0, pal.sky[0]); g.addColorStop(0.55, pal.sky[1]); g.addColorStop(1, pal.sky[2]);
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  if (pal.moon) {
    for (const [sx, sy, r] of sc.stars) {
      ctx.globalAlpha = 0.35 + 0.35 * Math.sin(t * 2 + sx * 50);
      ctx.fillStyle = '#fff'; ctx.fillRect(((sx * W * 1.3 - cam.x * 0.4) % (W * 1.3) + W * 1.3) % (W * 1.3) - W * 0.15, sy * H, r, r);
    }
    ctx.globalAlpha = 1;
  }
  const bx = W * 0.78, by = H * pal.sunY, rr0 = H * (pal.moon ? 0.07 : 0.09);
  const glow = ctx.createRadialGradient(bx, by, 0, bx, by, rr0 * 6);
  glow.addColorStop(0, hexA(pal.moon || pal.sun, 0.55)); glow.addColorStop(1, hexA(pal.moon || pal.sun, 0));
  ctx.fillStyle = glow; ctx.fillRect(bx - rr0 * 6, by - rr0 * 6, rr0 * 12, rr0 * 12);
  ctx.beginPath(); ctx.arc(bx, by, rr0, 0, TAU); ctx.fillStyle = pal.moon || pal.sun; ctx.fill();
  if (pal.moon) { ctx.beginPath(); ctx.arc(bx - rr0 * 0.3, by - rr0 * 0.2, rr0 * 0.22, 0, TAU); ctx.arc(bx + rr0 * 0.35, by + rr0 * 0.3, rr0 * 0.14, 0, TAU); ctx.fillStyle = 'rgba(0,0,0,0.08)'; ctx.fill(); }
  // clouds
  ctx.fillStyle = pal.moon ? 'rgba(120,140,190,0.12)' : 'rgba(255,255,255,0.55)';
  for (let i = 0; i < 6; i++) {
    const span = W * 1.6, cx = ((i * 337 + t * 6 - cam.x * 0.8) % span + span) % span - W * 0.3, cy = H * (0.08 + (i * 0.07) % 0.25), s = H * (0.05 + (i % 3) * 0.02);
    ctx.beginPath(); ctx.ellipse(cx, cy, s * 3, s, 0, 0, TAU); ctx.ellipse(cx + s * 1.5, cy - s * 0.5, s * 1.8, s * 0.9, 0, 0, TAU); ctx.ellipse(cx - s * 1.6, cy - s * 0.2, s * 1.4, s * 0.7, 0, 0, TAU); ctx.fill();
  }
}

// ---------- Parallax layers ----------
function drawLayers(ctx, W, H, L, pal, sc, cam, t) {
  const n = sc.layers.length, d = ctx.getTransform().a; // device pixel ratio set by caller
  sc.layers.forEach((layer, i) => {
    const sp = layer.spec, k = cam.z * sp.s;
    const col = pal[['far', 'mid', 'near'][i]];
    // horizon sits just above the visible road; far layers higher
    const baseY = cam.gy - H * (0.2 - sp.dy * 1.2) + (cam.y - cam.ref) * cam.z * sp.f * 0.15;
    const ox = W * 0.38 - cam.x * sp.f * cam.z;
    // ridge silhouettes
    if (sp.ridge) {
      for (let r = 0; r < sp.ridge; r++) {
        ctx.beginPath(); ctx.moveTo(0, H);
        const amp = H * (r ? 0.1 : 0.16), seed = L.loc.id * 3 + i + r;
        for (let x = 0; x <= W + 20; x += 16) {
          const wx = (x - ox) / k * 0.6 + r * 300;
          const y = baseY - amp * (0.5 + 0.3 * Math.sin(wx * 0.013 + seed) + 0.2 * Math.sin(wx * 0.037 + seed * 2) + 0.1 * Math.sin(wx * 0.11));
          ctx.lineTo(x, y);
        }
        ctx.lineTo(W, H); ctx.closePath();
        ctx.fillStyle = r ? mixHex(pal.ridge, col, 0.4) : pal.ridge; ctx.fill();
      }
    }
    for (const e of layer.els) {
      const px = ox + e.x * k;
      if (px > W + 40 || px + e.w * k < -40 * k) continue;
      ctx.setTransform(k * d, 0, 0, -k * d, px * d, baseY * d);
      drawItem(ctx, e, col, pal, i, t);
    }
    ctx.setTransform(d, 0, 0, d, 0, 0);
    ctx.fillStyle = col; ctx.fillRect(0, baseY - 1, W, H - baseY + 1);
    // atmospheric haze between layers
    const hz = ctx.createLinearGradient(0, baseY - H * 0.35, 0, baseY + 4);
    hz.addColorStop(0, hexA(pal.fog, 0)); hz.addColorStop(1, hexA(pal.fog, pal.moon ? 0.12 : 0.28 - i * 0.06));
    ctx.fillStyle = hz; ctx.fillRect(0, baseY - H * 0.35, W, H * 0.35 + 4);
  });
  ctx.setTransform(d, 0, 0, d, 0, 0);
}

function windows(ctx, x0, y0, w, h, cols, rows, pal, seed, lit, frame) {
  const cw = w / cols, rh = h / rows;
  let s = seed;
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    s = (s * 1103515245 + 12345) & 0x7fffffff;
    const on = (s % 100) / 100 < lit;
    ctx.fillStyle = on ? pal.win : frame;
    ctx.fillRect(x0 + c * cw + cw * 0.22, y0 + r * rh + rh * 0.28, cw * 0.56, rh * 0.5);
  }
}

function drawItem(ctx, e, col, pal, li, t) {
  const w = e.w, dark = shade(col, -0.18), lite = mixHex(col, pal.fog, 0.25), night = pal.light >= 1;
  const lit = night ? 0.45 : pal.light * 0.4;
  const winOff = shade(col, -0.25);
  ctx.lineJoin = 'round';
  switch (e.kind) {
    case 'panel': {
      const h = 9 + e.h * (li === 0 ? 22 : 14), floors = Math.max(3, Math.round(h / 3));
      ctx.fillStyle = col; ctx.fillRect(0, 0, w, h);
      ctx.fillStyle = lite; ctx.fillRect(0, h - 0.6, w, 0.6);
      ctx.fillStyle = dark; for (let x = w / 4; x < w - 1; x += w / 4) ctx.fillRect(x, 0, 0.18, h);
      windows(ctx, 0.6, 1.2, w - 1.2, h - 2.2, Math.round(w / 1.6), floors, pal, e.seed, lit, winOff);
      if (e.v > 0.5) { ctx.fillStyle = dark; ctx.fillRect(w * 0.3, h, 0.15, 2.4); ctx.fillRect(w * 0.3 - 0.8, h + 1.8, 1.6, 0.12); }
      if (li > 0) { ctx.fillStyle = dark; for (let fy = 3; fy < h - 2; fy += 3) ctx.fillRect(w * 0.55, fy, 2.2, 0.5); }
      break;
    }
    case 'tower': {
      const h = 22 + e.h * 30;
      ctx.fillStyle = col; ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0, h); ctx.lineTo(w * 0.5, h + 2 + e.v * 3); ctx.lineTo(w, h); ctx.lineTo(w, 0); ctx.fill();
      windows(ctx, 0.5, 1, w - 1, h - 2, Math.max(2, Math.round(w / 1.3)), Math.round(h / 2.2), pal, e.seed, lit, winOff);
      if (night) { ctx.fillStyle = Math.sin(t * 3 + e.seed) > 0 ? '#ff4040' : '#701818'; ctx.fillRect(w * 0.5 - 0.3, h + 2 + e.v * 3, 0.6, 0.6); }
      break;
    }
    case 'chimney': {
      const h = 26 + e.h * 10;
      ctx.fillStyle = col; ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0.6, h); ctx.lineTo(2.4, h); ctx.lineTo(3, 0); ctx.fill();
      ctx.fillStyle = '#c0392b'; ctx.fillRect(0.5, h - 3, 2, 1.2); ctx.fillRect(0.4, h - 7, 2.2, 1.2);
      ctx.fillStyle = hexA(pal.fog, 0.6);
      for (let i = 0; i < 5; i++) { const p = (t * 0.15 + i / 5) % 1; ctx.beginPath(); ctx.arc(1.5 + p * 10, h + 1 + p * 7, 1 + p * 3, 0, TAU); ctx.fill(); }
      break;
    }
    case 'pine': {
      const h = 6 + e.h * 6; ctx.fillStyle = dark; ctx.fillRect(w / 2 - 0.2, 0, 0.4, 1.4);
      ctx.fillStyle = shade(col, -0.05);
      for (let i = 0; i < 3; i++) { const y = 1 + i * h * 0.27, ww = w * (1 - i * 0.25); ctx.beginPath(); ctx.moveTo(w / 2 - ww / 2, y); ctx.lineTo(w / 2, y + h * 0.45); ctx.lineTo(w / 2 + ww / 2, y); ctx.fill(); }
      if (pal === PALETTES.winter) { ctx.fillStyle = hexA('#ffffff', 0.85); for (let i = 0; i < 3; i++) { const y = 1 + i * h * 0.27, ww = w * (1 - i * 0.25); ctx.beginPath(); ctx.moveTo(w / 2 - ww * 0.3, y + h * 0.17); ctx.lineTo(w / 2, y + h * 0.45); ctx.lineTo(w / 2 + ww * 0.3, y + h * 0.17); ctx.fill(); } }
      break;
    }
    case 'birch': {
      const h = 7 + e.h * 5;
      ctx.fillStyle = mixHex('#eeeeee', col, 0.35); ctx.fillRect(w / 2 - 0.18, 0, 0.36, h);
      ctx.fillStyle = shade(col, -0.3); for (let y = 0.6; y < h; y += 1.1) ctx.fillRect(w / 2 - 0.18, y, 0.2, 0.12);
      ctx.strokeStyle = mixHex('#dddddd', col, 0.5); ctx.lineWidth = 0.1;
      for (let i = 0; i < 5; i++) { const y = h * (0.45 + i * 0.1), s = i % 2 ? 1 : -1; ctx.beginPath(); ctx.moveTo(w / 2, y); ctx.quadraticCurveTo(w / 2 + s * 1, y + 0.6, w / 2 + s * 1.5, y + 1.6); ctx.stroke(); }
      if (pal !== PALETTES.winter) { ctx.fillStyle = hexA('#e6b43c', 0.8); ctx.beginPath(); ctx.ellipse(w / 2, h * 0.85, 1.6, 2.4, 0, 0, TAU); ctx.fill(); }
      break;
    }
    case 'tree': {
      const h = 5 + e.h * 4, aut = pal === PALETTES.garages;
      const leaf = aut ? ['#e0782f', '#f2a541', '#c9502a', '#e8c547'][e.seed % 4] : col;
      ctx.fillStyle = dark; ctx.beginPath(); ctx.moveTo(w / 2 - 0.3, 0); ctx.lineTo(w / 2 - 0.12, h * 0.6); ctx.lineTo(w / 2 + 0.12, h * 0.6); ctx.lineTo(w / 2 + 0.3, 0); ctx.fill();
      const lc = li === 2 ? leaf : mixHex(leaf, pal.fog, 0.45 - li * 0.15);
      ctx.fillStyle = night ? shade(col, 0.1) : lc;
      ctx.beginPath(); ctx.arc(w / 2, h * 0.75, w * 0.36, 0, TAU); ctx.arc(w / 2 - w * 0.25, h * 0.6, w * 0.27, 0, TAU); ctx.arc(w / 2 + w * 0.26, h * 0.62, w * 0.28, 0, TAU); ctx.fill();
      if (!night) { ctx.fillStyle = hexA('#ffffff', 0.15); ctx.beginPath(); ctx.arc(w / 2 - 0.4, h * 0.85, w * 0.18, 0, TAU); ctx.fill(); }
      break;
    }
    case 'bush': { ctx.fillStyle = shade(col, 0.05); ctx.beginPath(); ctx.ellipse(w / 2, 0.3, w / 2, 1.1, 0, 0, Math.PI); ctx.fill(); break; }
    case 'garage': {
      const n = Math.max(2, Math.round(w / 3.6)), gw = w / n, h = 2.7;
      ctx.fillStyle = col; ctx.fillRect(0, 0, w, h); ctx.fillStyle = dark; ctx.fillRect(-0.2, h, w + 0.4, 0.35);
      const doors = ['#4f7a5a', '#7a4f45', '#5b6c84', '#8a7a46', '#6a5a7a'];
      for (let i = 0; i < n; i++) {
        const dc = li === 2 ? doors[(e.seed + i) % 5] : mixHex(doors[(e.seed + i) % 5], col, 0.55);
        ctx.fillStyle = night ? shade(dc, -0.5) : dc; ctx.fillRect(i * gw + 0.35, 0, gw - 0.7, 2.15);
        ctx.fillStyle = hexA('#000000', 0.18); ctx.fillRect(i * gw + gw / 2 - 0.04, 0, 0.08, 2.15);
        if ((e.seed >> i) & 1) { ctx.fillStyle = hexA('#3a2414', 0.35); ctx.fillRect(i * gw + 0.5, 0, gw * 0.4, 0.5); }
      }
      if (pal === PALETTES.winter) { ctx.fillStyle = '#f5f9ff'; ctx.fillRect(-0.2, h + 0.3, w + 0.4, 0.3); }
      break;
    }
    case 'fence': {
      const n = Math.round(w / 2.6), pw = w / n;
      for (let i = 0; i < n; i++) {
        ctx.fillStyle = i % 2 ? col : shade(col, 0.06); ctx.fillRect(i * pw, 0, pw - 0.1, 2.2);
        ctx.fillStyle = dark; for (let k = 0; k < 3; k++) ctx.fillRect(i * pw + 0.3 + k * 0.7, 0.4, 0.45, 0.12);
      }
      if (e.v > 0.6) { ctx.save(); ctx.scale(1, -1); ctx.fillStyle = hexA(['#ff5577', '#55ccff', '#ffee55'][e.seed % 3], li === 2 ? 0.8 : 0.4); ctx.font = 'bold 0.9px Russo One'; ctx.fillText(['ЦОЙ ЖИВ', 'ЙОУ', 'РАЙОН 77'][e.seed % 3], 1, -0.8); ctx.restore(); }
      break;
    }
    case 'lamp': {
      ctx.fillStyle = dark; ctx.fillRect(0.9, 0, 0.18, 6.4); ctx.fillRect(0.9, 6.2, 1.4, 0.16);
      ctx.fillStyle = night ? '#ffe7a3' : dark; ctx.fillRect(1.9, 5.95, 0.6, 0.28);
      if (night) {
        const g = ctx.createRadialGradient(2.2, 6, 0, 2.2, 6, 3); g.addColorStop(0, 'rgba(255,220,140,0.45)'); g.addColorStop(1, 'rgba(255,220,140,0)');
        ctx.fillStyle = g; ctx.fillRect(-1, 3, 6.4, 6);
      }
      break;
    }
    case 'snowman': {
      ctx.fillStyle = '#f4f8ff'; ctx.beginPath(); ctx.arc(1, 0.6, 0.65, 0, TAU); ctx.arc(1, 1.55, 0.45, 0, TAU); ctx.arc(1, 2.2, 0.32, 0, TAU); ctx.fill();
      ctx.fillStyle = '#f97316'; ctx.beginPath(); ctx.moveTo(1.25, 2.2); ctx.lineTo(1.7, 2.15); ctx.lineTo(1.25, 2.1); ctx.fill();
      ctx.fillStyle = '#334155'; ctx.fillRect(0.75, 2.45, 0.5, 0.3);
      break;
    }
    case 'billboard': {
      ctx.fillStyle = dark; ctx.fillRect(3.8, 0, 0.4, 5);
      ctx.fillStyle = shade(col, 0.15); ctx.fillRect(0, 5, 8, 3.4);
      ctx.fillStyle = night ? '#ff3d7f' : '#e84a5f'; ctx.fillRect(0.3, 5.3, 7.4, 2.8);
      ctx.save(); ctx.scale(1, -1); ctx.fillStyle = '#fff'; ctx.font = 'bold 1.3px Russo One'; ctx.fillText(['ШАУРМА', 'СТАНТ', 'КВАС'][e.seed % 3], 0.8, -6.1); ctx.restore();
      break;
    }
    case 'kiosk': {
      ctx.fillStyle = shade(col, 0.12); ctx.fillRect(0, 0, 4, 2.8); ctx.fillStyle = '#c0392b'; ctx.fillRect(-0.2, 2.8, 4.4, 0.6);
      ctx.fillStyle = night ? '#ffd27a' : '#9fc7e6'; ctx.fillRect(0.4, 1.0, 3.2, 1.4);
      ctx.save(); ctx.scale(1, -1); ctx.fillStyle = '#fff'; ctx.font = 'bold 0.45px Russo One'; ctx.fillText('ПРОДУКТЫ 24', 0.25, -2.95); ctx.restore();
      break;
    }
    case 'busstop': {
      ctx.fillStyle = dark; ctx.fillRect(0, 0, 0.2, 2.8); ctx.fillRect(5.8, 0, 0.2, 2.8); ctx.fillRect(-0.3, 2.8, 6.6, 0.3);
      ctx.fillStyle = hexA('#9fd0ff', 0.25); ctx.fillRect(0.2, 0.6, 5.6, 2.2); ctx.fillStyle = dark; ctx.fillRect(1, 0.6, 4, 0.2);
      break;
    }
    case 'pole': {
      ctx.fillStyle = dark; ctx.fillRect(0.9, 0, 0.25, 9); ctx.fillRect(0, 8.4, 2, 0.18);
      ctx.strokeStyle = dark; ctx.lineWidth = 0.05; ctx.beginPath(); ctx.moveTo(0.1, 8.6); ctx.quadraticCurveTo(-9, 6.8, -18, 8.6); ctx.moveTo(1.9, 8.6); ctx.quadraticCurveTo(-7, 7.2, -16, 8.6); ctx.stroke();
      break;
    }
    case 'wreck': {
      ctx.fillStyle = mixHex('#8a4b2a', col, 0.4); ctx.beginPath(); ctx.moveTo(0, 0.4); ctx.lineTo(4.2, 0.4); ctx.lineTo(4.1, 1.0); ctx.lineTo(3.1, 1.1); ctx.lineTo(2.6, 1.6); ctx.lineTo(1.1, 1.6); ctx.lineTo(0.6, 1.0); ctx.lineTo(0, 0.9); ctx.fill();
      ctx.fillStyle = dark; ctx.fillRect(0.6, 0, 0.8, 0.45); ctx.fillRect(2.9, 0, 0.8, 0.45);
      break;
    }
    case 'crane': {
      const h = 26 + e.h * 12; ctx.strokeStyle = li === 0 ? col : mixHex('#f2b632', col, 0.5); ctx.lineWidth = 0.25;
      ctx.strokeRect(w * 0.3, 0, 1.2, h);
      ctx.beginPath(); for (let y = 0; y < h; y += 1.2) { ctx.moveTo(w * 0.3, y); ctx.lineTo(w * 0.3 + 1.2, y + 1.2); } ctx.stroke();
      ctx.strokeRect(w * 0.3 - 6, h, w * 0.7 + 6, 1);
      ctx.beginPath(); ctx.moveTo(w * 0.3 + 0.6, h + 4); ctx.lineTo(w * 0.3 - 6, h + 1); ctx.moveTo(w * 0.3 + 0.6, h + 4); ctx.lineTo(w, h + 1); ctx.stroke();
      ctx.lineWidth = 0.06; const hx = w * 0.7 + Math.sin(t * 0.3 + e.seed) * 2; ctx.beginPath(); ctx.moveTo(hx, h); ctx.lineTo(hx, h - 8); ctx.stroke();
      ctx.fillStyle = ctx.strokeStyle; ctx.fillRect(hx - 1.5, h - 9, 3, 1);
      if (night) { ctx.fillStyle = '#ff4040'; ctx.fillRect(w * 0.3 + 0.4, h + 4, 0.5, 0.5); }
      break;
    }
    case 'skeleton': {
      const fl = 3 + Math.floor(e.h * 4), h = fl * 3.2; ctx.fillStyle = col;
      for (let f = 0; f <= fl; f++) ctx.fillRect(0, f * 3.2, w, 0.4);
      for (let x = 0; x <= w; x += w / 4) ctx.fillRect(x - 0.25, 0, 0.5, h);
      ctx.fillStyle = hexA('#3d8b4a', 0.55); ctx.fillRect(w * 0.6, h - 6.4, w * 0.4, 6.4);
      break;
    }
    case 'pile': { ctx.fillStyle = shade(col, 0.1); ctx.beginPath(); ctx.moveTo(0, 0); ctx.quadraticCurveTo(w / 2, 4 * e.h + 2, w, 0); ctx.fill(); break; }
    case 'cabin': {
      ctx.fillStyle = mixHex('#3b82f6', col, 0.45); ctx.fillRect(0, 0.4, 6, 2.6); ctx.fillStyle = dark; ctx.fillRect(0, 0, 0.5, 0.4); ctx.fillRect(5.5, 0, 0.5, 0.4);
      ctx.fillStyle = '#cfe8ff'; ctx.fillRect(0.8, 1.4, 1.4, 1); ctx.fillRect(3.4, 1.4, 1.4, 1);
      break;
    }
    case 'cones': { for (let i = 0; i < 3; i++) { ctx.fillStyle = '#f97316'; ctx.beginPath(); ctx.moveTo(i * 1.1, 0); ctx.lineTo(i * 1.1 + 0.35, 0.9); ctx.lineTo(i * 1.1 + 0.7, 0); ctx.fill(); ctx.fillStyle = '#fff'; ctx.fillRect(i * 1.1 + 0.2, 0.35, 0.3, 0.15); } break; }
    case 'dacha': {
      const wc = ['#d97757', '#7aa0c4', '#9ac17a', '#e0c068'][e.seed % 4], c2 = li === 2 ? wc : mixHex(wc, col, 0.5);
      ctx.fillStyle = c2; ctx.fillRect(0.5, 0, w - 1, 3);
      ctx.fillStyle = shade(c2, -0.35); ctx.beginPath(); ctx.moveTo(0, 3); ctx.lineTo(w / 2, 5.2); ctx.lineTo(w, 3); ctx.fill();
      ctx.fillStyle = '#cfe8ff'; ctx.fillRect(1.4, 1.2, 1.3, 1.1); ctx.fillRect(w - 2.7, 1.2, 1.3, 1.1);
      ctx.fillStyle = shade(c2, -0.2); ctx.fillRect(w / 2 - 0.15, 3.4, 0.6, 0.9);
      break;
    }
    case 'excavator': {
      ctx.fillStyle = '#e8a21c'; ctx.fillRect(0.5, 0.8, 3.4, 2); ctx.fillStyle = '#2a2a2a'; ctx.fillRect(0, 0, 4.6, 0.8);
      ctx.fillStyle = '#9fd0ff'; ctx.fillRect(2.6, 1.6, 1.0, 1.0);
      ctx.strokeStyle = '#e8a21c'; ctx.lineWidth = 0.4; ctx.beginPath(); ctx.moveTo(3.6, 2.2); ctx.lineTo(5.6, 4); ctx.lineTo(6.8, 1.0); ctx.stroke();
      ctx.fillStyle = '#555'; ctx.beginPath(); ctx.moveTo(6.4, 1.2); ctx.lineTo(7.2, 0.4); ctx.lineTo(6.2, 0.2); ctx.fill();
      break;
    }
    case 'ship': {
      ctx.fillStyle = col; ctx.beginPath(); ctx.moveTo(0, 3); ctx.lineTo(3, 0); ctx.lineTo(w - 2, 0); ctx.lineTo(w, 4); ctx.lineTo(0, 4); ctx.fill();
      ctx.fillRect(w - 9, 4, 6, 6); ctx.fillRect(w - 6, 10, 1, 3);
      const cc = ['#7a2e2e', '#2e4a7a', '#7a6a2e', '#2e7a52'];
      for (let x = 3; x < w - 11; x += 3.2) for (let y = 4; y < 4 + 2.4 * (1 + (x * 7 % 3)); y += 2.4) { ctx.fillStyle = mixHex(cc[(x * 3 + y) % 4 | 0], col, 0.6); ctx.fillRect(x, y, 3, 2.3); }
      windows(ctx, w - 9, 5, 6, 5, 3, 3, pal, e.seed, 0.6, winOff);
      break;
    }
    case 'portcrane': {
      const h = 22 + e.h * 6; ctx.fillStyle = li === 2 ? '#b33a3a' : mixHex('#b33a3a', col, 0.55);
      ctx.fillRect(2, 0, 0.8, h); ctx.fillRect(w - 3, 0, 0.8, h); ctx.fillRect(-6, h, w + 14, 1.4); ctx.fillRect(2, h * 0.4, w - 4.2, 0.6);
      ctx.beginPath(); ctx.moveTo(2, h); ctx.lineTo(w / 2, h + 5); ctx.lineTo(w - 2.2, h); ctx.lineTo(w / 2, h + 4); ctx.fill();
      ctx.fillRect(w / 2 - 1, h - 2, 2, 2);
      if (night) { ctx.fillStyle = '#ffd36b'; ctx.fillRect(w / 2 - 0.3, h - 2.6, 0.6, 0.6); }
      break;
    }
    case 'stack': {
      const cc = ['#c0392b', '#2e86de', '#e1b12c', '#16a085', '#8e44ad', '#d35400', '#7f8c8d'];
      const n = Math.round(w / 6.2) || 1, cw = w / n;
      for (let i = 0; i < n; i++) {
        const hgt = 1 + ((e.seed >> i) % 3);
        for (let j = 0; j < hgt; j++) {
          const c0 = cc[(e.seed + i * 3 + j) % 7], c1 = mixHex(c0, col, night ? 0.72 : 0.5 - li * 0.15);
          ctx.fillStyle = c1; ctx.fillRect(i * cw, j * 2.6, cw - 0.1, 2.5);
          ctx.fillStyle = shade(c1, -0.2); for (let x = 0.4; x < cw - 0.2; x += 0.5) ctx.fillRect(i * cw + x, j * 2.6 + 0.2, 0.12, 2.1);
        }
      }
      break;
    }
    case 'bollard': { ctx.fillStyle = shade(col, 0.2); ctx.fillRect(0.2, 0, 0.6, 0.7); ctx.fillRect(0, 0.6, 1, 0.25); break; }
  }
}

// ---------- Terrain ----------
function visibleRange(pts, x0, x1) {
  let lo = 0, hi = pts.length - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (pts[m][0] <= x0) lo = m; else hi = m; }
  let e = lo; while (e < pts.length - 1 && pts[e][0] < x1) e++;
  return [lo, e];
}

function drawTerrain(ctx, L, pal, sc, x0, x1, yBottom, t) {
  const pts = L.pts, [a, b] = visibleRange(pts, x0, x1);
  // body
  ctx.beginPath(); ctx.moveTo(pts[a][0], yBottom);
  for (let i = a; i <= b; i++) ctx.lineTo(pts[i][0], pts[i][1]);
  ctx.lineTo(pts[b][0], yBottom); ctx.closePath();
  const top = L.heightAt((x0 + x1) / 2);
  const g = ctx.createLinearGradient(0, top, 0, top - 14);
  g.addColorStop(0, pal.ground[0]); g.addColorStop(1, pal.ground[1]);
  ctx.fillStyle = g; ctx.fill();
  // soil strata & stones
  ctx.save(); ctx.clip();
  ctx.fillStyle = hexA('#000000', 0.12);
  for (const d of sc.deco) {
    if (d.x < x0 - 2 || d.x > x1 + 2) continue;
    const y = L.heightAt(d.x) - 0.6 - d.d;
    ctx.beginPath(); ctx.ellipse(d.x, y, 0.35 * d.s, 0.2 * d.s, 0, 0, TAU); ctx.fill();
  }
  ctx.strokeStyle = hexA('#000000', 0.1); ctx.lineWidth = 0.18;
  for (const off of [1.6, 3.4]) {
    ctx.beginPath();
    for (let i = a; i <= b; i++) { const p = pts[i]; i === a ? ctx.moveTo(p[0], p[1] - off) : ctx.lineTo(p[0], p[1] - off - Math.sin(p[0] * 0.3) * 0.2); }
    ctx.stroke();
  }
  ctx.restore();
  // surface cap
  const cap = (col, w) => {
    ctx.beginPath(); for (let i = a; i <= b; i++) i === a ? ctx.moveTo(pts[i][0], pts[i][1]) : ctx.lineTo(pts[i][0], pts[i][1]);
    ctx.strokeStyle = col; ctx.lineWidth = w; ctx.lineJoin = 'round'; ctx.stroke();
  };
  cap(shade(pal.ground[1], -0.3), 0.5);
  cap(pal.cap, 0.32);
  ctx.save(); ctx.translate(0, 0.08); cap(pal.capEdge, 0.08); ctx.restore();
  // surface patches
  for (const s of L.surf) {
    if (s.x1 < x0 || s.x0 > x1) continue;
    const look = SURF_LOOK[s.type]; if (!look) continue;
    const [c, d] = visibleRange(pts, Math.max(s.x0, x0), Math.min(s.x1, x1));
    ctx.beginPath();
    const sx0 = Math.max(s.x0, pts[c][0]);
    ctx.moveTo(sx0, L.heightAt(sx0));
    for (let i = c + 1; i <= d; i++) if (pts[i][0] <= s.x1) ctx.lineTo(pts[i][0], pts[i][1]);
    const ex = Math.min(s.x1, pts[d][0]); ctx.lineTo(ex, L.heightAt(ex));
    ctx.lineCap = 'round';
    ctx.strokeStyle = look[1]; ctx.lineWidth = 0.44; ctx.stroke();
    ctx.strokeStyle = look[0]; ctx.lineWidth = 0.26; ctx.stroke();
    if (s.type === 'puddle' || s.type === 'ice') {
      ctx.strokeStyle = 'rgba(255,255,255,0.7)'; ctx.lineWidth = 0.05; ctx.setLineDash([0.6, 1.4]); ctx.lineDashOffset = -t * (s.type === 'puddle' ? 1.2 : 0); ctx.stroke(); ctx.setLineDash([]);
    }
    ctx.lineCap = 'butt';
  }
  // grass tufts / snow lumps along the cap
  for (const d of sc.deco) {
    if (d.x < x0 || d.x > x1 || d.k > 1) continue;
    const y = L.heightAt(d.x);
    ctx.fillStyle = pal.cap;
    if (pal === PALETTES.garages) {
      ctx.strokeStyle = pal.capEdge; ctx.lineWidth = 0.06; ctx.beginPath();
      for (let k = -2; k <= 2; k++) { ctx.moveTo(d.x + k * 0.1, y); ctx.lineTo(d.x + k * 0.16, y + 0.35 * d.s); } ctx.stroke();
    } else if (pal === PALETTES.winter) { ctx.beginPath(); ctx.ellipse(d.x, y + 0.08, 0.5 * d.s, 0.18 * d.s, 0, 0, Math.PI); ctx.fill(); }
  }
}

// ---------- Ramps & stairs ----------
function drawFeatures(ctx, L, x0, x1, pal) {
  for (const f of L.features) {
    if (f.x1 < x0 - 2 || f.x0 > x1 + 2) continue;
    if (f.type === 'ramp') drawRamp(ctx, L, f, pal); else drawStairs(ctx, L, f, pal);
  }
}
function drawRamp(ctx, L, f, pal) {
  const steel = f.style === 'build' || f.style === 'port';
  const n = Math.max(6, Math.round((f.x1 - f.x0) / 0.25));
  const surf = []; for (let i = 0; i <= n; i++) { const x = f.x0 + (f.x1 - f.x0) * i / n; surf.push([x, L.heightAt(x)]); }
  const base = f.y0;
  // under-structure
  ctx.beginPath(); ctx.moveTo(f.x0, base);
  for (const p of surf) ctx.lineTo(p[0], p[1]);
  ctx.lineTo(f.x1, base); ctx.closePath();
  ctx.fillStyle = steel ? '#3a4150' : '#5b3a22'; ctx.fill();
  ctx.save(); ctx.clip();
  ctx.strokeStyle = steel ? '#5b6577' : '#7a5232'; ctx.lineWidth = 0.14;
  const step = 1.2;
  ctx.beginPath();
  for (let x = f.x1 - 0.1; x > f.x0; x -= step) { const h = L.heightAt(x); ctx.moveTo(x, base); ctx.lineTo(x, h); }
  for (let x = f.x1 - 0.1; x > f.x0 + step; x -= step) { ctx.moveTo(x, base + 0.1); ctx.lineTo(x - step, L.heightAt(x - step) - 0.1); }
  ctx.stroke();
  if (steel) { for (let x = f.x0; x < f.x1; x += 0.8) { ctx.fillStyle = (Math.floor(x / 0.8) % 2) ? '#f2b632' : '#1d1d1d'; ctx.fillRect(x, base, 0.8, 0.25); } }
  ctx.restore();
  // deck
  ctx.beginPath(); surf.forEach((p, i) => i ? ctx.lineTo(p[0], p[1]) : ctx.moveTo(p[0], p[1]));
  ctx.strokeStyle = INK; ctx.lineWidth = 0.34; ctx.lineJoin = 'round'; ctx.stroke();
  ctx.strokeStyle = steel ? '#9aa6b8' : '#d39a5c'; ctx.lineWidth = 0.22; ctx.stroke();
  ctx.strokeStyle = steel ? '#cbd5e1' : '#f0c088'; ctx.lineWidth = 0.05; ctx.save(); ctx.translate(0, 0.07); ctx.stroke(); ctx.restore();
  // plank seams
  ctx.strokeStyle = hexA('#000000', 0.35); ctx.lineWidth = 0.03; ctx.beginPath();
  for (let i = 2; i < surf.length; i += 3) { const p = surf[i]; ctx.moveTo(p[0], p[1] + 0.1); ctx.lineTo(p[0], p[1] - 0.11); } ctx.stroke();
  // lip edge: back post + chevrons
  const lip = surf[surf.length - 1];
  ctx.fillStyle = INK; ctx.fillRect(lip[0] - 0.12, base, 0.24, lip[1] - base);
  ctx.fillStyle = steel ? '#f2b632' : '#e8442e'; ctx.fillRect(lip[0] - 0.08, lip[1] - 0.45, 0.16, 0.4);
  if (pal === PALETTES.winter) { ctx.beginPath(); surf.forEach((p, i) => i ? ctx.lineTo(p[0], p[1] + 0.1) : ctx.moveTo(p[0], p[1] + 0.1)); ctx.strokeStyle = 'rgba(255,255,255,0.75)'; ctx.lineWidth = 0.08; ctx.stroke(); }
}
function drawStairs(ctx, L, f, pal) {
  const base = Math.min(f.y0, f.y1) - 2.5, pr = f.prof;
  // concrete block under the steps
  ctx.beginPath(); ctx.moveTo(pr[0][0], base); for (const p of pr) ctx.lineTo(p[0], p[1]); ctx.lineTo(pr[pr.length - 1][0], base); ctx.closePath();
  ctx.fillStyle = '#6b7280'; ctx.fill();
  ctx.beginPath(); pr.forEach((p, i) => i ? ctx.lineTo(p[0], p[1]) : ctx.moveTo(p[0], p[1]));
  ctx.strokeStyle = '#2a2d33'; ctx.lineWidth = 0.22; ctx.lineJoin = 'miter'; ctx.stroke();
  ctx.strokeStyle = '#c9ced6'; ctx.lineWidth = 0.1; ctx.stroke();
  // steel skid plank laid along the step noses (this is what the wheels ride on)
  const n = Math.max(4, Math.round((f.x1 - f.x0) / 0.3)), xs = f.x0 - 0.6, xe = f.x1 + 0.6;
  ctx.beginPath();
  for (let i = 0; i <= n; i++) { const x = lerp(xs, xe, i / n); i ? ctx.lineTo(x, L.heightAt(x)) : ctx.moveTo(x, L.heightAt(x)); }
  ctx.strokeStyle = INK; ctx.lineWidth = 0.3; ctx.lineJoin = 'round'; ctx.stroke();
  ctx.strokeStyle = '#94a3b8'; ctx.lineWidth = 0.18; ctx.stroke();
  ctx.strokeStyle = '#e2e8f0'; ctx.lineWidth = 0.04; ctx.save(); ctx.translate(0, 0.06); ctx.stroke(); ctx.restore();
  // railing
  const r0 = [f.x0 + 0.2, L.heightAt(f.x0 + 0.2) + 0.95], r1 = [f.x1 - 0.2, L.heightAt(f.x1 - 0.2) + 0.95];
  ctx.strokeStyle = '#2a2d33'; ctx.lineWidth = 0.09; ctx.beginPath(); ctx.moveTo(r0[0], r0[1]); ctx.lineTo(r1[0], r1[1]);
  for (let i = 0; i <= 4; i++) { const x = lerp(r0[0], r1[0], i / 4); ctx.moveTo(x, lerp(r0[1], r1[1], i / 4)); ctx.lineTo(x, L.heightAt(x)); }
  ctx.stroke();
  ctx.strokeStyle = '#e8442e'; ctx.lineWidth = 0.05; ctx.beginPath(); ctx.moveTo(r0[0], r0[1]); ctx.lineTo(r1[0], r1[1]); ctx.stroke();
}

// ---------- Solids (traffic, containers) ----------
function drawCar(ctx, s, t, cop) {
  const w = s.w, h = s.h, c = cop ? '#f8fafc' : s.color;
  ctx.save(); ctx.translate(s.x, s.y);
  shape(ctx, [[0.05, 0.25], [w - 0.05, 0.25], [w, h * 0.55], [w * 0.8, h * 0.62], [w * 0.64, h], [w * 0.24, h], [w * 0.1, h * 0.62], [0, h * 0.55]], gloss(ctx, 0, h, 0, 0.2, c));
  shape(ctx, [[w * 0.27, h * 0.66], [w * 0.29, h * 0.93], [w * 0.47, h * 0.93], [w * 0.47, h * 0.66]], '#a6d3f2');
  shape(ctx, [[w * 0.51, h * 0.66], [w * 0.51, h * 0.93], [w * 0.62, h * 0.93], [w * 0.75, h * 0.66]], '#a6d3f2');
  ctx.fillStyle = 'rgba(255,255,255,0.45)'; ctx.fillRect(w * 0.31, h * 0.8, w * 0.05, h * 0.1);
  if (cop) {
    ctx.fillStyle = '#1d4ed8'; ctx.fillRect(0.05, h * 0.36, w - 0.1, h * 0.12);
    ctx.save(); ctx.scale(1, -1); ctx.fillStyle = '#1d4ed8'; ctx.font = 'bold 0.32px Russo One'; ctx.fillText('ДПС', w * 0.4, -h * 0.5); ctx.restore();
    const on = Math.floor(t * 6) % 2;
    rr(ctx, w * 0.36, h, w * 0.2, 0.14, 0.04); ctx.fillStyle = '#111'; ctx.fill();
    ctx.fillStyle = on ? '#3b82f6' : '#1e3a8a'; ctx.fillRect(w * 0.37, h + 0.02, w * 0.08, 0.1);
    ctx.fillStyle = on ? '#7f1d1d' : '#ef4444'; ctx.fillRect(w * 0.47, h + 0.02, w * 0.08, 0.1);
    const gl = ctx.createRadialGradient(w * 0.46, h + 0.1, 0, w * 0.46, h + 0.1, 2.4);
    gl.addColorStop(0, on ? 'rgba(59,130,246,0.45)' : 'rgba(239,68,68,0.45)'); gl.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = gl; ctx.fillRect(w * 0.46 - 2.4, h - 2.3, 4.8, 4.8);
  } else { ctx.fillStyle = hexA('#000000', 0.2); ctx.fillRect(0.1, h * 0.42, w - 0.2, 0.05); }
  ctx.fillStyle = '#fde68a'; ctx.fillRect(w - 0.12, h * 0.42, 0.1, 0.12); ctx.fillStyle = '#ef4444'; ctx.fillRect(0.02, h * 0.42, 0.1, 0.12);
  for (const wx of [w * 0.2, w * 0.8]) drawWheel(ctx, wx, 0.32, 0.32, 0, 'mag', '#9aa1ac', 0);
  ctx.restore();
}
function drawSolid(ctx, s, t) {
  if (s.kind === 'car' || s.kind === 'cop') return drawCar(ctx, s, t, s.kind === 'cop');
  ctx.save(); ctx.translate(s.x, s.y);
  const w = s.w, h = s.h;
  if (s.kind === 'bus') {
    shape(ctx, [[0, 0.35], [w, 0.35], [w, h - 0.2, w - 0.2, h], [0.25, h], [0, h - 0.25]], gloss(ctx, 0, h, 0, 0, '#f2b632'));
    ctx.fillStyle = '#2b3a4a'; for (let x = 0.6; x < w - 1.6; x += 1.6) ctx.fillRect(x, h * 0.5, 1.35, h * 0.36);
    ctx.fillStyle = 'rgba(255,255,255,0.3)'; for (let x = 0.7; x < w - 1.6; x += 1.6) ctx.fillRect(x, h * 0.72, 0.3, h * 0.1);
    ctx.fillStyle = '#e8442e'; ctx.fillRect(0, h * 0.32, w, 0.18);
    ctx.fillStyle = '#2b3a4a'; ctx.fillRect(w - 1.2, 0.5, 0.9, h * 0.82);
    ctx.save(); ctx.scale(1, -1); ctx.fillStyle = '#111'; ctx.font = 'bold 0.55px Russo One'; ctx.fillText('МАРШРУТ 77', 1.2, -h * 0.2); ctx.restore();
    for (const wx of [1.8, w - 2.4]) drawWheel(ctx, wx, 0.45, 0.48, 0, 'mag', '#9aa1ac', 0);
  } else if (s.kind === 'container') {
    const c = s.color === '#f5f6fa' ? '#2e86de' : s.color;
    ctx.fillStyle = INK; ctx.fillRect(-0.04, -0.04, w + 0.08, h + 0.08);
    ctx.fillStyle = gloss(ctx, 0, h, 0, 0, c); ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = shade(c, -0.22); for (let x = 0.3; x < w - 0.2; x += 0.42) ctx.fillRect(x, 0.15, 0.14, h - 0.3);
    ctx.fillStyle = shade(c, 0.25); ctx.fillRect(0, h - 0.14, w, 0.14);
    ctx.save(); ctx.scale(1, -1); ctx.fillStyle = 'rgba(255,255,255,0.8)'; ctx.font = 'bold 0.5px Russo One'; ctx.fillText('RAYON LINE', 0.6, -h * 0.55); ctx.restore();
  } else if (s.kind === 'pipe') {
    ctx.beginPath(); ctx.ellipse(w / 2, h / 2, w / 2, h / 2, 0, 0, TAU); ctx.fillStyle = '#9aa1ac'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
  } else {
    ctx.fillStyle = INK; ctx.fillRect(-0.04, -0.04, w + 0.08, h + 0.08);
    for (let x = 0; x < w; x += 0.5) { ctx.fillStyle = Math.floor(x / 0.5) % 2 ? '#e8442e' : '#f8fafc'; ctx.fillRect(x, h * 0.45, 0.5, h * 0.4); }
    ctx.fillStyle = '#7b818c'; ctx.fillRect(0.1, 0, 0.2, h * 0.45); ctx.fillRect(w - 0.3, 0, 0.2, h * 0.45);
  }
  ctx.restore();
}

// ---------- Props ----------
function worldText(ctx, text, x, y, size, color, align, stroke) {
  ctx.save(); ctx.translate(x, y); ctx.scale(1, -1);
  ctx.font = `${size}px Russo One`; ctx.textAlign = align || 'center'; ctx.textBaseline = 'middle';
  if (stroke) { ctx.lineWidth = size * 0.18; ctx.strokeStyle = stroke; ctx.lineJoin = 'round'; ctx.strokeText(text, 0, 0); }
  ctx.fillStyle = color; ctx.fillText(text, 0, 0); ctx.restore();
}
function drawCoin(ctx, c, t) {
  const sx = Math.cos(t * 4 + c.x * 0.5), w = 0.32 * Math.max(0.15, Math.abs(sx));
  ctx.beginPath(); ctx.ellipse(c.x, c.y, w, 0.32, 0, 0, TAU);
  ctx.fillStyle = sx > 0 ? '#ffd23f' : '#e0a91a'; ctx.fill(); ctx.strokeStyle = '#8a5a00'; ctx.lineWidth = 0.05; ctx.stroke();
  ctx.beginPath(); ctx.ellipse(c.x, c.y, w * 0.6, 0.2, 0, 0, TAU); ctx.strokeStyle = 'rgba(255,255,255,0.6)'; ctx.lineWidth = 0.04; ctx.stroke();
}
function drawProps(ctx, L, sc, x0, x1, t, pal) {
  for (const cp of L.checkpoints) {
    if (cp.x < x0 - 3 || cp.x > x1 + 3) continue;
    const y = L.heightAt(cp.x);
    ctx.fillStyle = INK; ctx.fillRect(cp.x - 0.06, y, 0.12, 3.2);
    const wave = Math.sin(t * 5) * 0.12;
    ctx.beginPath(); ctx.moveTo(cp.x, y + 3.2); ctx.quadraticCurveTo(cp.x + 0.6, y + 3.2 + wave, cp.x + 1.3, y + 3.1); ctx.lineTo(cp.x + 1.3, y + 2.3); ctx.quadraticCurveTo(cp.x + 0.6, y + 2.4 - wave, cp.x, y + 2.4); ctx.closePath();
    ctx.fillStyle = cp.hit ? '#22c55e' : '#f2b632'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = 0.04; ctx.stroke();
  }
  for (const c of L.cams) {
    if (c.x < x0 - 3 || c.x > x1 + 3) continue;
    const y = L.heightAt(c.x);
    ctx.fillStyle = '#4b5563'; ctx.fillRect(c.x - 0.08, y, 0.16, 4);
    rr(ctx, c.x - 0.1, y + 3.7, 0.9, 0.55, 0.08); ctx.fillStyle = '#e5e7eb'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = 0.04; ctx.stroke();
    ctx.beginPath(); ctx.arc(c.x + 0.6, y + 3.97, 0.14, 0, TAU); ctx.fillStyle = '#111'; ctx.fill();
    if (c.flash > 0) { ctx.beginPath(); ctx.arc(c.x + 0.6, y + 3.97, 2.5 * c.flash, 0, TAU); ctx.fillStyle = `rgba(255,255,255,${c.flash * 0.8})`; ctx.fill(); }
    worldText(ctx, '60', c.x + 0.35, y + 3.2, 0.32, '#111');
    ctx.beginPath(); ctx.arc(c.x + 0.35, y + 3.2, 0.3, 0, TAU); ctx.strokeStyle = '#e8442e'; ctx.lineWidth = 0.07; ctx.stroke();
  }
  for (const p of L.posts) {
    if (p.x < x0 - 6 || p.x > x1 + 4) continue;
    const y = L.heightAt(p.x);
    ctx.fillStyle = INK; ctx.fillRect(p.x - 1.05, y - 0.05, 2.1, 2.75);
    ctx.fillStyle = '#e5e7eb'; ctx.fillRect(p.x - 1, y, 2, 2.6); ctx.fillStyle = '#1d4ed8'; ctx.fillRect(p.x - 1, y + 1.0, 2, 0.3);
    ctx.fillStyle = '#9fd0ff'; ctx.fillRect(p.x - 0.75, y + 1.5, 1.5, 0.8);
    ctx.fillStyle = '#334155'; ctx.fillRect(p.x - 1.2, y + 2.6, 2.4, 0.3);
    worldText(ctx, 'ДПС', p.x, y + 3.2, 0.5, '#1d4ed8', 'center', '#fff');
  }
  for (const b of L.boosts) {
    if (b.x < x0 - 3 || b.x > x1 + 3) continue;
    const y = L.heightAt(b.x);
    for (let i = 0; i < 3; i++) {
      const a = 0.4 + 0.6 * ((Math.sin(t * 10 - i) + 1) / 2);
      ctx.fillStyle = `rgba(56,248,180,${a})`; ctx.beginPath(); const x = b.x + i * 0.7;
      ctx.moveTo(x, y + 0.06); ctx.lineTo(x + 0.4, y + 0.16); ctx.lineTo(x, y + 0.26); ctx.lineTo(x + 0.2, y + 0.16); ctx.fill();
    }
  }
  for (const s of L.signs) {
    if (s.x < x0 - 6 || s.x > x1 + 6) continue;
    const y = L.heightAt(s.x);
    ctx.fillStyle = '#4b5563'; ctx.fillRect(s.x - 0.06, y, 0.12, 2.2);
    ctx.font = '0.5px Russo One'; const tw = Math.max(2.2, ctx.measureText(s.text).width + 0.6);
    rr(ctx, s.x - tw / 2, y + 2.1, tw, 0.8, 0.1); ctx.fillStyle = '#1e40af'; ctx.fill(); ctx.strokeStyle = '#fff'; ctx.lineWidth = 0.05; ctx.stroke();
    worldText(ctx, s.text, s.x, y + 2.5, 0.42, '#fff');
  }
  // finish arch
  if (L.finish > x0 - 8 && L.finish < x1 + 8) {
    const y = L.heightAt(L.finish), x = L.finish;
    for (const px of [x - 0.25, x + 5.5]) { ctx.fillStyle = INK; ctx.fillRect(px - 0.2, y, 0.4, 5.4); ctx.fillStyle = '#e8442e'; ctx.fillRect(px - 0.14, y, 0.28, 5.3); }
    for (let i = 0; i < 14; i++) for (let j = 0; j < 2; j++) { ctx.fillStyle = (i + j) % 2 ? '#111' : '#fff'; ctx.fillRect(x - 0.4 + i * 0.45, y + 4.8 + j * 0.45, 0.45, 0.45); }
    worldText(ctx, 'ФИНИШ', x + 2.6, y + 6.3, 0.9, '#ffd23f', 'center', INK);
  }
  // lamps along the road (world layer, behind bike)
  for (const lx of sc.lamps) {
    if (lx < x0 - 4 || lx > x1 + 4) continue;
    const y = L.heightAt(lx);
    ctx.fillStyle = '#2a2d36'; ctx.fillRect(lx - 0.07, y, 0.14, 5.2); ctx.fillRect(lx - 0.07, y + 5.1, 1.2, 0.1);
    ctx.fillStyle = pal.light >= 1 ? '#fff1c2' : '#555'; ctx.fillRect(lx + 0.75, y + 4.95, 0.45, 0.15);
    if (pal.light >= 1) {
      ctx.save(); ctx.globalCompositeOperation = 'lighter';
      const g = ctx.createLinearGradient(0, y + 5, 0, y);
      g.addColorStop(0, 'rgba(255,210,120,0.32)'); g.addColorStop(1, 'rgba(255,210,120,0.03)');
      ctx.beginPath(); ctx.moveTo(lx + 0.75, y + 5); ctx.lineTo(lx + 1.2, y + 5); ctx.lineTo(lx + 3.4, y); ctx.lineTo(lx - 1.4, y); ctx.closePath(); ctx.fillStyle = g; ctx.fill();
      ctx.restore();
    }
  }
}

// ---------- Weather (screen space) ----------
function drawWeather(ctx, W, H, kind, sc, dt, cam, wind) {
  if (kind === 'none') return;
  const P = sc.particles, want = kind === 'rain' ? 140 : kind === 'snow' ? 110 : kind === 'leaves' ? 26 : 40;
  while (P.length < want) P.push({ x: Math.random() * W, y: Math.random() * H, z: 0.5 + Math.random(), r: Math.random() * TAU, c: Math.floor(Math.random() * 4) });
  const dx = -cam.vx * cam.z * dt;
  for (const p of P) {
    if (kind === 'rain') { p.y += 900 * p.z * dt; p.x += dx * p.z - 120 * wind * dt; }
    else if (kind === 'snow') { p.y += 50 * p.z * dt; p.x += dx * p.z * 0.8 + Math.sin(p.r += dt * 2) * 20 * dt - 30 * wind * dt; }
    else if (kind === 'leaves') { p.y += 60 * p.z * dt; p.x += dx * p.z - 160 * wind * dt; p.r += dt * 4; }
    else { p.y += Math.sin(p.r += dt) * 8 * dt; p.x += dx * p.z * 0.6 - 60 * wind * dt; }
    if (p.y > H + 10) { p.y = -10; p.x = Math.random() * W * 1.2; }
    if (p.x < -20) p.x += W + 40; else if (p.x > W + 20) p.x -= W + 40;
  }
  ctx.save();
  if (kind === 'rain') {
    ctx.strokeStyle = 'rgba(170,200,240,0.45)'; ctx.lineWidth = 1.2; ctx.beginPath();
    for (const p of P) { ctx.moveTo(p.x, p.y); ctx.lineTo(p.x - 4 * wind - 2, p.y - 16 * p.z); } ctx.stroke();
  } else if (kind === 'snow') {
    ctx.fillStyle = 'rgba(255,255,255,0.9)';
    for (const p of P) { ctx.beginPath(); ctx.arc(p.x, p.y, 1.2 + p.z * 1.4, 0, TAU); ctx.fill(); }
  } else if (kind === 'leaves') {
    const lc = ['#e0782f', '#f2a541', '#c9502a', '#e8c547'];
    for (const p of P) { ctx.save(); ctx.translate(p.x, p.y); ctx.rotate(p.r); ctx.scale(1, Math.sin(p.r * 1.3)); ctx.fillStyle = lc[p.c]; ctx.beginPath(); ctx.ellipse(0, 0, 5 * p.z, 2.5 * p.z, 0, 0, TAU); ctx.fill(); ctx.restore(); }
  } else {
    ctx.fillStyle = 'rgba(255,236,200,0.35)';
    for (const p of P) { ctx.beginPath(); ctx.arc(p.x, p.y, 1 + p.z * 2, 0, TAU); ctx.fill(); }
  }
  ctx.restore();
}

function drawVignette(ctx, W, H, night) {
  const g = ctx.createRadialGradient(W / 2, H * 0.55, H * 0.35, W / 2, H * 0.55, W * 0.7);
  g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(1, night ? 'rgba(0,0,10,0.5)' : 'rgba(20,10,0,0.22)');
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
}
