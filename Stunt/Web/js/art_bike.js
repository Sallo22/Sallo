'use strict';
// Vehicles, riders and traffic drawn as layered vector art (world units = metres, y up).

const INK = '#15161b';
const OUT = 0.035; // outline width in metres

function ik(a, t, l1, l2, bendSign) {
  const dx = t[0] - a[0], dy = t[1] - a[1];
  let d = Math.hypot(dx, dy);
  const maxd = l1 + l2 - 0.001;
  let tx = t[0], ty = t[1];
  if (d > maxd) { tx = a[0] + dx / d * maxd; ty = a[1] + dy / d * maxd; d = maxd; }
  const cosA = clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1);
  const base = Math.atan2(ty - a[1], tx - a[0]);
  const ang = base + bendSign * Math.acos(cosA);
  return { j: [a[0] + Math.cos(ang) * l1, a[1] + Math.sin(ang) * l1], end: [tx, ty] };
}

// ---- Rider pose (chassis-local) ----
const TRICK_POSES = {
  nohands: { hand: [0.05, 1.95], hand2: [-0.25, 1.9], hipD: [0, 0.05], sh: [0.02, 0.6] },
  superman: { hip: [-0.55, 1.15], sh: [0.42, 0.18], foot: [-1.35, 1.25], foot2: [-1.2, 1.05], freeFeet: true },
  indian: { hip: [-0.3, 0.98], sh: [0.3, 0.4], foot: [-0.95, 0.75], foot2: [-0.55, 1.25], freeFeet: true },
  cancan: { hipD: [0.02, 0.05], foot: [0.7, 0.62], freeFeet: 'near' },
  heelclick: { hipD: [-0.05, 0.08], foot: [0.62, 1.35], foot2: [0.55, 1.3], freeFeet: true, sh: [0.12, 0.5] },
  nofoot: { hipD: [0.0, 0.08], foot: [0.75, 0.35], foot2: [-0.85, 0.35], freeFeet: true },
  seatgrab: { hipD: [0.05, 0.2], hand2: [-0.25, 0.75], foot: [-0.75, 0.9], foot2: [-0.6, 1.1], freeFeet: true },
  lazyboy: { hip: [-0.45, 0.95], sh: [-0.45, 0.2], hand: [-0.1, 1.55], hand2: [-0.3, 1.5], foot: [0.55, 0.95], foot2: [0.6, 0.85], freeFeet: true },
};

function riderPose(bike, st) {
  // st: { lean -1..1, crouch 0..1, trick name, tb 0..1, wave }
  const g = bike.g;
  const bar = g.bar, peg = g.peg;
  const lean = st.lean || 0;
  let hip, sh;
  if (g.stand) {
    hip = [peg[0] - 0.12 + lean * 0.24, peg[1] + 0.72 - (st.crouch || 0) * 0.22 - Math.abs(lean) * 0.06];
  } else {
    hip = [g.seat[0] + lean * 0.12, g.seat[1] + 0.04 + (lean > 0 ? lean * 0.06 : 0)];
  }
  sh = [hip[0] + 0.26 + lean * 0.18, hip[1] + 0.5 - (st.crouch || 0) * 0.08 - Math.max(0, lean) * 0.08];
  let hand = [bar[0], bar[1]], hand2 = [bar[0] - 0.03, bar[1] - 0.01];
  let foot = [peg[0] + 0.05, peg[1]], foot2 = [peg[0] - 0.02, peg[1]];
  const T = st.trick && TRICK_POSES[st.trick], tb = st.tb || 0;
  if (T && tb > 0) {
    const L = (p, q) => [lerp(p[0], q[0], tb), lerp(p[1], q[1], tb)];
    if (T.hip) hip = L(hip, T.hip);
    if (T.hipD) hip = L(hip, [hip[0] + T.hipD[0], hip[1] + T.hipD[1]]);
    const shT = T.sh ? [hip[0] + T.sh[0], hip[1] + T.sh[1]] : [hip[0] + 0.26, hip[1] + 0.5];
    sh = L(sh, shT);
    if (T.hand) hand = L(hand, [T.hand[0] + Math.sin(st.wave || 0) * 0.06, T.hand[1]]);
    if (T.hand2) hand2 = L(hand2, T.hand2);
    if (T.foot) foot = L(foot, T.foot);
    if (T.foot2) foot2 = L(foot2, T.foot2);
  }
  const torsoA = Math.atan2(sh[1] - hip[1], sh[0] - hip[0]);
  const neck = [sh[0] + Math.cos(torsoA) * 0.08, sh[1] + Math.sin(torsoA) * 0.08];
  const head = [neck[0] + Math.cos(torsoA - 0.25) * 0.2 + 0.03, neck[1] + Math.sin(torsoA - 0.25) * 0.2];
  const leg = ik(hip, foot, 0.46, 0.46, 1), leg2 = ik(hip, foot2, 0.46, 0.46, 1);
  const arm = ik(sh, hand, 0.32, 0.32, -1), arm2 = ik(sh, hand2, 0.32, 0.32, -1);
  return {
    hip, shoulder: sh, neck, head, headAng: torsoA - Math.PI / 2 - 0.1,
    knee: leg.j, foot: leg.end, knee2: leg2.j, foot2: leg2.end,
    elbow: arm.j, hand: arm.end, elbow2: arm2.j, hand2: arm2.end,
  };
}
function poseToWorld(p, x, y, a) {
  const c = Math.cos(a), s = Math.sin(a), out = {};
  for (const k in p) {
    const v = p[k];
    out[k] = Array.isArray(v) ? [x + v[0] * c - v[1] * s, y + v[0] * s + v[1] * c] : v + (k === 'headAng' ? a : 0);
  }
  return out;
}

function limb(ctx, pts, w, col) {
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]);
  for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1]);
  ctx.strokeStyle = INK; ctx.lineWidth = w + OUT * 2; ctx.stroke();
  ctx.strokeStyle = col; ctx.lineWidth = w; ctx.stroke();
}

function drawRiderBack(ctx, P, R) {
  const dark = (c) => shade(c, -0.35);
  limb(ctx, [P.hip, P.knee2, P.foot2], 0.15, dark(R.pants));
  boot(ctx, P.knee2, P.foot2, '#2a2b31');
  limb(ctx, [P.shoulder, P.elbow2, P.hand2], 0.11, dark(R.top));
  glove(ctx, P.hand2, '#26272c');
}
function boot(ctx, knee, foot, col) {
  const a = Math.atan2(foot[1] - knee[1], foot[0] - knee[0]);
  ctx.save(); ctx.translate(foot[0], foot[1]); ctx.rotate(a + Math.PI / 2);
  rr(ctx, -0.09, -0.04, 0.24, 0.12, 0.05); ctx.fillStyle = col; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
  ctx.restore();
}
function glove(ctx, p, col) {
  ctx.beginPath(); ctx.arc(p[0], p[1], 0.065, 0, TAU); ctx.fillStyle = col; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
}
function rr(ctx, x, y, w, h, r) {
  ctx.beginPath(); ctx.moveTo(x + r, y); ctx.lineTo(x + w - r, y); ctx.quadraticCurveTo(x + w, y, x + w, y + r);
  ctx.lineTo(x + w, y + h - r); ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h); ctx.lineTo(x + r, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - r); ctx.lineTo(x, y + r); ctx.quadraticCurveTo(x, y, x + r, y); ctx.closePath();
}

function drawRiderFront(ctx, P, R) {
  // leg
  limb(ctx, [P.hip, P.knee, P.foot], 0.16, R.pants);
  // knee pad
  ctx.beginPath(); ctx.arc(P.knee[0], P.knee[1], 0.07, 0, TAU); ctx.fillStyle = shade(R.pants, 0.25); ctx.fill();
  boot(ctx, P.knee, P.foot, '#33343b');
  // torso (jacket)
  const a = Math.atan2(P.shoulder[1] - P.hip[1], P.shoulder[0] - P.hip[0]);
  const len = Math.hypot(P.shoulder[1] - P.hip[1], P.shoulder[0] - P.hip[0]);
  ctx.save(); ctx.translate(P.hip[0], P.hip[1]); ctx.rotate(a);
  ctx.beginPath();
  ctx.moveTo(-0.06, -0.13); ctx.quadraticCurveTo(len * 0.5, -0.18, len + 0.06, -0.14);
  ctx.quadraticCurveTo(len + 0.14, 0, len + 0.06, 0.14);
  ctx.quadraticCurveTo(len * 0.5, 0.2, -0.06, 0.13); ctx.quadraticCurveTo(-0.13, 0, -0.06, -0.13);
  const gr = ctx.createLinearGradient(0, -0.18, 0, 0.18);
  gr.addColorStop(0, shade(R.top, -0.25)); gr.addColorStop(0.55, R.top); gr.addColorStop(1, shade(R.top, 0.25));
  ctx.fillStyle = gr; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
  // jersey stripe + number
  ctx.fillStyle = 'rgba(255,255,255,0.85)'; ctx.fillRect(len * 0.28, -0.155, 0.07, 0.31);
  ctx.fillStyle = 'rgba(0,0,0,0.18)'; ctx.fillRect(len * 0.42, -0.16, 0.03, 0.32);
  ctx.restore();
  if (R.scarf) { limb(ctx, [P.neck, [P.neck[0] - 0.25, P.neck[1] - 0.05 + Math.sin(performance.now() / 90) * 0.04]], 0.07, '#f43f5e'); }
  // arm
  limb(ctx, [P.shoulder, P.elbow, P.hand], 0.12, R.top);
  ctx.beginPath(); ctx.arc(P.elbow[0], P.elbow[1], 0.05, 0, TAU); ctx.fillStyle = shade(R.top, 0.3); ctx.fill();
  glove(ctx, P.hand, '#2b2c33');
  drawHead(ctx, P, R);
}

function drawHead(ctx, P, R) {
  ctx.save(); ctx.translate(P.head[0], P.head[1]); ctx.rotate(P.headAng);
  if (R.chicken) {
    // comb
    ctx.fillStyle = '#ef4444'; ctx.strokeStyle = INK; ctx.lineWidth = OUT;
    ctx.beginPath(); ctx.moveTo(-0.12, 0.14); ctx.arc(-0.1, 0.2, 0.06, Math.PI, 0); ctx.arc(0, 0.23, 0.06, Math.PI, 0); ctx.arc(0.1, 0.19, 0.05, Math.PI, 0); ctx.lineTo(0.12, 0.12); ctx.fill(); ctx.stroke();
  }
  // helmet shell
  const hg = ctx.createRadialGradient(-0.04, 0.08, 0.02, 0, 0, 0.22);
  hg.addColorStop(0, shade(R.helmet, 0.45)); hg.addColorStop(0.6, R.helmet); hg.addColorStop(1, shade(R.helmet, -0.3));
  ctx.beginPath();
  ctx.moveTo(-0.17, -0.06); ctx.quadraticCurveTo(-0.2, 0.17, 0.0, 0.19); ctx.quadraticCurveTo(0.18, 0.19, 0.2, 0.03);
  ctx.lineTo(0.25, -0.05); ctx.quadraticCurveTo(0.24, -0.15, 0.14, -0.16); ctx.lineTo(-0.08, -0.16); ctx.quadraticCurveTo(-0.17, -0.14, -0.17, -0.06);
  ctx.fillStyle = hg; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
  // helmet stripe
  ctx.beginPath(); ctx.moveTo(-0.15, 0.06); ctx.quadraticCurveTo(0, 0.2, 0.16, 0.1); ctx.strokeStyle = shade(R.top, 0.1); ctx.lineWidth = 0.035; ctx.stroke();
  // peak
  ctx.beginPath(); ctx.moveTo(0.08, 0.15); ctx.lineTo(0.33, 0.1); ctx.lineTo(0.3, 0.05); ctx.lineTo(0.12, 0.07); ctx.closePath();
  ctx.fillStyle = shade(R.helmet, -0.1); ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
  // goggles
  rr(ctx, 0.07, -0.03, 0.17, 0.09, 0.035); ctx.fillStyle = R.visor; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
  ctx.fillStyle = 'rgba(160,220,255,0.55)'; ctx.fillRect(0.1, 0.02, 0.09, 0.02);
  ctx.fillStyle = '#3b3c42'; ctx.fillRect(-0.14, 0.0, 0.21, 0.035);
  // chin guard
  ctx.beginPath(); ctx.moveTo(0.1, -0.06); ctx.lineTo(0.25, -0.06); ctx.quadraticCurveTo(0.24, -0.16, 0.12, -0.16); ctx.closePath();
  ctx.fillStyle = shade(R.helmet, -0.2); ctx.fill(); ctx.stroke();
  if (R.beard) {
    ctx.beginPath(); ctx.moveTo(0.06, -0.08); ctx.quadraticCurveTo(0.12, -0.38, 0.26, -0.12); ctx.closePath();
    ctx.fillStyle = '#f1f5f9'; ctx.fill(); ctx.stroke();
  }
  ctx.restore();
}

// ---- Wheels ----
function drawWheel(ctx, x, y, r, rot, kind, rimCol, speed) {
  ctx.save(); ctx.translate(x, y); ctx.rotate(rot);
  const tire = kind === 'small' ? r * 0.28 : r * 0.24;
  // tyre
  ctx.beginPath(); ctx.arc(0, 0, r, 0, TAU); ctx.fillStyle = '#1c1d22'; ctx.fill();
  ctx.lineWidth = OUT; ctx.strokeStyle = '#0b0b0e'; ctx.stroke();
  if (kind === 'knobby') {
    ctx.fillStyle = '#26272e';
    for (let i = 0; i < 18; i++) {
      ctx.save(); ctx.rotate(i * TAU / 18); ctx.fillRect(r - 0.045, -0.025, 0.06, 0.05); ctx.restore();
    }
  }
  ctx.beginPath(); ctx.arc(0, 0, r - tire * 0.35, 0, TAU); ctx.strokeStyle = 'rgba(255,255,255,0.06)'; ctx.lineWidth = 0.02; ctx.stroke();
  // rim
  const ri = r - tire;
  ctx.beginPath(); ctx.arc(0, 0, ri, 0, TAU); ctx.strokeStyle = rimCol; ctx.lineWidth = 0.035; ctx.stroke();
  const blur = Math.min(1, Math.abs(speed) / 14);
  if (kind === 'spoke' || kind === 'knobby') {
    ctx.strokeStyle = hexA('#c9ced6', 0.9 - blur * 0.55); ctx.lineWidth = 0.008;
    ctx.beginPath();
    for (let i = 0; i < 16; i++) { const a = i * TAU / 16; ctx.moveTo(Math.cos(a) * 0.04, Math.sin(a) * 0.04); ctx.lineTo(Math.cos(a + 0.5) * ri, Math.sin(a + 0.5) * ri); }
    ctx.stroke();
    if (blur > 0.2) { ctx.beginPath(); ctx.arc(0, 0, ri * 0.62, 0, TAU); ctx.fillStyle = `rgba(200,205,215,${blur * 0.18})`; ctx.fill(); }
  } else {
    // mag / disc wheel
    ctx.beginPath(); ctx.arc(0, 0, ri - 0.01, 0, TAU); ctx.fillStyle = shade(rimCol, -0.35); ctx.fill();
    ctx.fillStyle = rimCol;
    for (let i = 0; i < 5; i++) { ctx.save(); ctx.rotate(i * TAU / 5); ctx.fillRect(0, -0.018, ri * 0.92, 0.036); ctx.restore(); }
  }
  ctx.beginPath(); ctx.arc(0, 0, Math.max(0.035, r * 0.16), 0, TAU); ctx.fillStyle = '#8d939e'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = 0.015; ctx.stroke();
  if (kind !== 'small') { ctx.beginPath(); ctx.arc(0, 0, r * 0.42, -0.6, 0.6); ctx.strokeStyle = '#6b7280'; ctx.lineWidth = 0.025; ctx.stroke(); }
  ctx.restore();
}

function shape(ctx, pts, fill, stroke) {
  ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]);
  for (let i = 1; i < pts.length; i++) {
    const p = pts[i];
    if (p.length === 4) ctx.quadraticCurveTo(p[0], p[1], p[2], p[3]); else ctx.lineTo(p[0], p[1]);
  }
  ctx.closePath();
  if (fill) { ctx.fillStyle = fill; ctx.fill(); }
  if (stroke !== false) { ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.lineJoin = 'round'; ctx.stroke(); }
}
function tube(ctx, a, b, w, col) { limb(ctx, [a, b], w, col); }
function gloss(ctx, x0, y0, x1, y1, col) {
  const g = ctx.createLinearGradient(x0, y0, x1, y1);
  g.addColorStop(0, shade(col, 0.35)); g.addColorStop(0.45, col); g.addColorStop(1, shade(col, -0.3));
  return g;
}

// Draws the vehicle body in chassis-local coordinates. rl/fl are wheel centres (local).
function drawVehicleBody(ctx, cls, col, acc, rl, fl, t) {
  const metal = '#9aa1ac', dark = '#2a2c33', chrome = '#d7dce3';
  if (cls === 'pit' || cls === 'police' && false) {
    tube(ctx, rl, [-0.04, 0.3], 0.07, metal); // swingarm
    tube(ctx, [-0.35, 0.62], [-0.12, 0.32], 0.05, '#e9b949'); // shock
    // engine
    rr(ctx, -0.16, 0.12, 0.34, 0.27, 0.05); ctx.fillStyle = gloss(ctx, 0, 0.4, 0, 0.1, '#5b6170'); ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    ctx.strokeStyle = '#3c414c'; ctx.lineWidth = 0.015; for (let i = 0; i < 4; i++) { ctx.beginPath(); ctx.moveTo(-0.12, 0.17 + i * 0.05); ctx.lineTo(0.14, 0.17 + i * 0.05); ctx.stroke(); }
    // exhaust
    limb(ctx, [[0.12, 0.25], [0.0, 0.1], [-0.3, 0.38], [-0.55, 0.52]], 0.05, chrome);
    rr(ctx, -0.72, 0.46, 0.26, 0.1, 0.04); ctx.fillStyle = '#b8bec8'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    // frame
    tube(ctx, [0.4, 0.8], [0.0, 0.36], 0.06, dark);
    tube(ctx, [0.4, 0.8], [-0.2, 0.62], 0.05, dark);
    // rear fender + side panel
    shape(ctx, [[-0.05, 0.62], [-0.38, 0.6], [-0.95, 0.76], [-0.88, 0.8], [-0.4, 0.74, -0.1, 0.72]], gloss(ctx, 0, 0.8, 0, 0.6, col));
    shape(ctx, [[-0.42, 0.58], [-0.12, 0.42], [0.02, 0.62]], gloss(ctx, 0, 0.62, 0, 0.42, acc));
    // seat
    shape(ctx, [[-0.55, 0.72], [-0.52, 0.8, -0.3, 0.8], [0.12, 0.8], [0.14, 0.72]], '#23242a');
    // tank / shroud
    shape(ctx, [[0.0, 0.7], [0.08, 0.86, 0.32, 0.86], [0.46, 0.8], [0.38, 0.6], [0.16, 0.52]], gloss(ctx, 0, 0.88, 0, 0.5, col));
    ctx.fillStyle = 'rgba(255,255,255,0.85)'; ctx.font = 'bold 0.14px Russo One, sans-serif';
    ctx.save(); ctx.scale(1, -1); ctx.fillText('77', 0.14, -0.64); ctx.restore();
    // fork
    const top = [0.44, 0.92];
    tube(ctx, fl, top, 0.075, '#d4a52c'); tube(ctx, [fl[0] - 0.02, fl[1] + 0.02], [lerp(fl[0], top[0], 0.45), lerp(fl[1], top[1], 0.45)], 0.09, '#2f3137');
    // front fender + number plate
    shape(ctx, [[fl[0] - 0.25, fl[1] + 0.42], [fl[0] + 0.1, fl[1] + 0.5, fl[0] + 0.42, fl[1] + 0.36], [fl[0] + 0.38, fl[1] + 0.32], [fl[0] + 0.05, fl[1] + 0.42, fl[0] - 0.22, fl[1] + 0.37]], gloss(ctx, 0, 0.6, 0, 0.3, col));
    shape(ctx, [[0.42, 0.75], [0.6, 0.85], [0.56, 1.0], [0.4, 0.94]], acc);
    // bars
    tube(ctx, [0.43, 0.95], [0.4, 1.02], 0.04, '#111');
  } else if (cls === 'moped' || cls === 'police') {
    const pol = cls === 'police';
    tube(ctx, rl, [-0.02, 0.32], 0.065, metal);
    tube(ctx, [-0.36, 0.62], [-0.16, 0.34], 0.05, chrome);
    rr(ctx, -0.16, 0.14, 0.32, 0.24, 0.06); ctx.fillStyle = gloss(ctx, 0, 0.38, 0, 0.14, '#6b7280'); ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    limb(ctx, [[0.1, 0.2], [-0.2, 0.18], [-0.62, 0.28]], 0.06, chrome);
    rr(ctx, -0.8, 0.22, 0.3, 0.1, 0.05); ctx.fillStyle = chrome; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    tube(ctx, [0.38, 0.82], [0.02, 0.34], 0.07, dark);
    // rear fender (chrome) + rack
    shape(ctx, [[rl[0] - 0.32, rl[1] + 0.18], [rl[0] - 0.1, rl[1] + 0.48, rl[0] + 0.3, rl[1] + 0.42], [rl[0] + 0.28, rl[1] + 0.36], [rl[0] - 0.08, rl[1] + 0.4, rl[0] - 0.26, rl[1] + 0.14]], pol ? '#e5e7eb' : chrome);
    if (pol) { rr(ctx, -0.92, 0.55, 0.42, 0.34, 0.05); ctx.fillStyle = '#f8fafc'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke(); ctx.fillStyle = '#1d4ed8'; ctx.fillRect(-0.92, 0.66, 0.42, 0.08); }
    // seat
    shape(ctx, [[-0.6, 0.66], [-0.58, 0.76, -0.4, 0.76], [-0.02, 0.74], [0.02, 0.66]], '#202127');
    // tank
    shape(ctx, [[-0.02, 0.66], [0.04, 0.84, 0.26, 0.82], [0.4, 0.76], [0.34, 0.6], [0.1, 0.58]], gloss(ctx, 0, 0.84, 0, 0.56, col));
    ctx.beginPath(); ctx.moveTo(0.04, 0.72); ctx.lineTo(0.3, 0.76); ctx.strokeStyle = acc; ctx.lineWidth = 0.035; ctx.stroke();
    if (pol) { ctx.fillStyle = '#1d4ed8'; ctx.font = 'bold 0.11px Russo One, sans-serif'; ctx.save(); ctx.scale(1, -1); ctx.fillText('ДПС', 0.04, -0.66); ctx.restore(); }
    const top = [0.42, 0.9];
    tube(ctx, fl, top, 0.065, chrome);
    shape(ctx, [[fl[0] - 0.22, fl[1] + 0.33], [fl[0] + 0.05, fl[1] + 0.44, fl[0] + 0.34, fl[1] + 0.26], [fl[0] + 0.3, fl[1] + 0.22], [fl[0] + 0.02, fl[1] + 0.36, fl[0] - 0.2, fl[1] + 0.28]], pol ? '#f8fafc' : chrome);
    // headlight
    ctx.beginPath(); ctx.arc(0.5, 0.82, 0.09, 0, TAU); ctx.fillStyle = chrome; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    ctx.beginPath(); ctx.arc(0.53, 0.82, 0.055, 0, TAU); ctx.fillStyle = '#fff7cc'; ctx.fill();
    if (pol) {
      ctx.save(); ctx.translate(0.36, 1.2);
      rr(ctx, -0.04, 0, 0.18, 0.28, 0.03); ctx.fillStyle = 'rgba(200,230,255,0.5)'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = 0.02; ctx.stroke();
      ctx.restore();
      const on = Math.floor(t * 6) % 2;
      ctx.beginPath(); ctx.arc(-0.78, 0.98, 0.06, 0, TAU); ctx.fillStyle = on ? '#3b82f6' : '#ef4444'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = 0.02; ctx.stroke();
    }
    tube(ctx, [0.42, 0.95], [0.36, 1.0], 0.04, '#111');
  } else if (cls === 'kick' || cls === 'escooter') {
    const e = cls === 'escooter';
    // deck
    rr(ctx, rl[0] - 0.02, 0.03, fl[0] - rl[0] - 0.12, e ? 0.12 : 0.07, 0.03);
    ctx.fillStyle = gloss(ctx, 0, 0.15, 0, 0.03, e ? '#2b2d34' : col); ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    if (e) { ctx.fillStyle = col; ctx.fillRect(rl[0] + 0.12, 0.07, 0.5, 0.03); }
    // rear guard
    shape(ctx, [[rl[0] - 0.2, rl[1] + 0.05], [rl[0] - 0.05, rl[1] + 0.22, rl[0] + 0.12, rl[1] + 0.17], [rl[0] + 0.12, rl[1] + 0.13], [rl[0] - 0.04, rl[1] + 0.16, rl[0] - 0.18, rl[1] + 0.02]], e ? col : '#2b2d34');
    // neck + stem
    tube(ctx, fl, [fl[0] - 0.07, 0.25], 0.06, '#9aa1ac');
    tube(ctx, [fl[0] - 0.07, 0.2], [0.44, 1.08], 0.06, gloss(ctx, 0.3, 0, 0.5, 0, col));
    tube(ctx, [fl[0] - 0.12, 0.1], [fl[0] - 0.05, 0.28], 0.09, e ? '#3a3c44' : col);
    if (e) { rr(ctx, 0.36, 0.86, 0.12, 0.08, 0.02); ctx.fillStyle = '#0f172a'; ctx.fill(); ctx.fillStyle = '#22d3ee'; ctx.fillRect(0.38, 0.88, 0.07, 0.03); }
    tube(ctx, [0.44, 1.1], [0.36, 1.12], 0.045, '#15161b');
  } else if (cls === 'maxi') {
    tube(ctx, rl, [0.0, 0.28], 0.07, metal);
    limb(ctx, [[-0.1, 0.22], [-0.5, 0.2], [-0.85, 0.32]], 0.06, '#6b7280');
    rr(ctx, -1.02, 0.26, 0.3, 0.12, 0.05); ctx.fillStyle = '#9ca3af'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    // body shell
    shape(ctx, [[-0.95, 0.42], [-0.98, 0.72, -0.62, 0.7], [-0.1, 0.62], [0.1, 0.32], [0.38, 0.4], [0.52, 0.7], [0.64, 0.74], [0.62, 0.3, 0.3, 0.18], [-0.2, 0.2], [-0.6, 0.28, -0.95, 0.42]], gloss(ctx, 0, 0.8, 0, 0.2, col));
    ctx.beginPath(); ctx.moveTo(-0.85, 0.48); ctx.quadraticCurveTo(-0.5, 0.42, -0.25, 0.32); ctx.strokeStyle = acc; ctx.lineWidth = 0.035; ctx.stroke();
    // seat with backrest
    shape(ctx, [[-0.7, 0.7], [-0.72, 0.92, -0.55, 0.9], [-0.5, 0.78], [-0.1, 0.72], [-0.08, 0.63]], '#1f2026');
    // windscreen + fork
    tube(ctx, fl, [0.5, 0.72], 0.06, metal);
    shape(ctx, [[0.56, 0.78], [0.5, 1.32], [0.62, 1.32], [0.7, 0.8]], 'rgba(190,225,255,0.5)');
    ctx.beginPath(); ctx.arc(0.66, 0.62, 0.06, 0, TAU); ctx.fillStyle = '#fff7cc'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    shape(ctx, [[fl[0] - 0.24, fl[1] + 0.3], [fl[0] + 0.05, fl[1] + 0.42, fl[0] + 0.3, fl[1] + 0.24], [fl[0] + 0.26, fl[1] + 0.2], [fl[0] + 0.02, fl[1] + 0.34, fl[0] - 0.2, fl[1] + 0.24]], col);
    tube(ctx, [0.42, 0.95], [0.36, 1.0], 0.04, '#111');
  } else if (cls === 'bmx') {
    const fr = gloss(ctx, 0, 0.6, 0, 0, col);
    const bb = [-0.02, 0.18], head = [0.32, 0.62], seat = [-0.24, 0.58];
    tube(ctx, rl, bb, 0.045, col); tube(ctx, rl, seat, 0.04, col);
    tube(ctx, bb, seat, 0.05, fr); tube(ctx, bb, head, 0.055, fr); tube(ctx, seat, head, 0.05, fr);
    shape(ctx, [[-0.4, 0.62], [-0.38, 0.68, -0.18, 0.67], [-0.12, 0.62]], '#1e1f25');
    tube(ctx, seat, [-0.28, 0.62], 0.035, '#9aa1ac');
    // crank
    const ca = -t * 8;
    const p1 = [bb[0] + Math.cos(ca) * 0.15, bb[1] + Math.sin(ca) * 0.15];
    ctx.beginPath(); ctx.arc(bb[0], bb[1], 0.09, 0, TAU); ctx.fillStyle = '#9aa1ac'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    tube(ctx, bb, p1, 0.035, '#30323a');
    ctx.beginPath(); ctx.moveTo(rl[0], rl[1] + 0.05); ctx.lineTo(bb[0], bb[1] + 0.09); ctx.moveTo(rl[0], rl[1] - 0.05); ctx.lineTo(bb[0], bb[1] - 0.09); ctx.strokeStyle = '#3a3c44'; ctx.lineWidth = 0.015; ctx.stroke();
    tube(ctx, fl, head, 0.05, '#9aa1ac');
    tube(ctx, head, [0.36, 0.92], 0.045, '#2b2d33');
    tube(ctx, [rl[0] + 0.02, rl[1]], [rl[0] + 0.16, rl[1] - 0.01], 0.05, '#c0c5cd'); // peg
    tube(ctx, [0.36, 0.94], [0.3, 0.97], 0.04, '#111');
  } else if (cls === 'quad') {
    tube(ctx, rl, [0.0, 0.32], 0.08, metal);
    rr(ctx, -0.2, 0.14, 0.4, 0.28, 0.06); ctx.fillStyle = '#4b5563'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    // rear fender
    shape(ctx, [[rl[0] - 0.5, rl[1] + 0.3], [rl[0] - 0.4, rl[1] + 0.58, rl[0], rl[1] + 0.6], [rl[0] + 0.48, rl[1] + 0.58], [rl[0] + 0.5, rl[1] + 0.44], [rl[0] + 0.05, rl[1] + 0.48, rl[0] - 0.44, rl[1] + 0.26]], gloss(ctx, 0, 0.7, 0, 0.3, col));
    // front fender + nose
    shape(ctx, [[fl[0] - 0.5, fl[1] + 0.5], [fl[0], fl[1] + 0.66, fl[0] + 0.5, fl[1] + 0.38], [fl[0] + 0.48, fl[1] + 0.28], [fl[0] + 0.05, fl[1] + 0.46, fl[0] - 0.44, fl[1] + 0.42]], gloss(ctx, 0, 0.7, 0, 0.3, col));
    rr(ctx, fl[0] + 0.28, fl[1] + 0.3, 0.12, 0.08, 0.03); ctx.fillStyle = '#fff7cc'; ctx.fill(); ctx.strokeStyle = INK; ctx.lineWidth = OUT; ctx.stroke();
    shape(ctx, [[-0.6, 0.72], [-0.58, 0.84, -0.4, 0.84], [0.05, 0.8], [0.08, 0.7]], '#1f2026');
    shape(ctx, [[0.0, 0.7], [0.1, 0.85, 0.3, 0.82], [0.36, 0.68]], acc);
    tube(ctx, [0.18, 0.64], [0.32, 0.98], 0.05, '#2b2d33');
    tube(ctx, fl, [fl[0] - 0.2, fl[1] + 0.35], 0.05, metal);
    tube(ctx, [0.32, 0.98], [0.28, 1.02], 0.04, '#111');
    // bull bar
    tube(ctx, [fl[0] + 0.36, fl[1] + 0.2], [fl[0] + 0.48, fl[1] + 0.05], 0.035, '#30323a');
  }
}

const WHEEL_STYLE = { pit: 'knobby', moped: 'spoke', police: 'mag', kick: 'small', escooter: 'small', maxi: 'mag', bmx: 'spoke', quad: 'knobby' };

// Full vehicle + rider render given a "view" object (works for the player, rivals and showroom).
// view: { x, y, a, rl:[x,y] local, fl, rot, cls, col, acc, rider, pose(local), speed, t }
function drawRig(ctx, v) {
  const g = CLASS_GEOM[v.cls];
  ctx.save(); ctx.translate(v.x, v.y); ctx.rotate(v.a);
  const P = v.pose;
  if (P && v.rider) drawRiderBack(ctx, P, v.rider);
  const ws = WHEEL_STYLE[v.cls], rimCol = v.cls === 'pit' || v.cls === 'quad' ? '#c9ced6' : v.acc === '#e8c36a' ? '#e8c36a' : '#b9bec7';
  drawWheel(ctx, v.rl[0], v.rl[1], g.r, v.rotR, ws, rimCol, v.speed);
  if (v.cls === 'quad') drawWheel(ctx, v.rl[0] + 0.06, v.rl[1] + 0.02, g.r * 0.96, v.rotR, ws, '#8b9099', v.speed);
  drawWheel(ctx, v.fl[0], v.fl[1], g.r, v.rotF, ws, rimCol, v.speed);
  drawVehicleBody(ctx, v.cls, v.col, v.acc, v.rl, v.fl, v.t || 0);
  if (P && v.rider) drawRiderFront(ctx, P, v.rider);
  ctx.restore();
}
