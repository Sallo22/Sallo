export const bikes = [
  ["mini", "Mini 85", 66, 58, 1.04, 0.245, 0.26, 0.7, 4.4, 6.8, 0.87, 94],
  ["pit125", "Pit 125", 88, 72, 1.18, 0.27, 0.29, 0.78, 5, 7.3, 0.96, 77],
  ["pit140", "Pit 140", 99, 76, 1.21, 0.28, 0.3, 0.81, 5.6, 7.7, 0.98, 73],
  ["pit160", "Pit 160", 108, 74, 1.23, 0.29, 0.31, 0.83, 6.1, 8, 1, 80],
  ["pit190", "Pit 190 R", 118, 85, 1.27, 0.3, 0.32, 0.86, 6.7, 8.4, 1.04, 62],
  [
    "light",
    "Sur-Ron Light Bee X",
    76,
    56,
    1.25,
    0.285,
    0.3,
    0.82,
    6.4,
    7.4,
    0.94,
    340,
    true,
  ],
  [
    "ultra",
    "Sur-Ron Ultra Bee",
    94,
    87,
    1.38,
    0.32,
    0.34,
    0.9,
    7.1,
    8.3,
    1.02,
    290,
    true,
  ],
  ["sm", "Supermoto 450", 145, 112, 1.47, 0.31, 0.31, 0.91, 7.8, 9, 1.14, 53],
].map(([id, name, max, m, l, r, f, h, a, brake, grip, hz, ev = false]) => ({
  id,
  name,
  max,
  m,
  l,
  r,
  f,
  h,
  a,
  brake,
  grip,
  hz,
  ev,
  I: ((m + 75) * l * l) / 5,
  weight: ev ? 0.46 : 0.49 + (l - 1.2) * 0.08,
  k: 14500 + m * 70,
  d: 940 + m * 6,
  drag: 0.31 + h * 0.09,
}));
export const names = [
  "Сесть",
  "Вили",
  "Одна левая",
  "Одна правая",
  "Без рук",
  "Стойка",
  "На колене",
  "Шпагат",
  "Кан-кан ←",
  "Кан-кан →",
  "Ноги вперёд",
  "Супермен",
];
export const dt = 1 / 120;
export function fresh(b, park = 0) {
  return {
    b,
    park,
    x: park === 1 ? 10 : 0,
    z: 0,
    y: 0,
    vy: 0,
    v: 0,
    dir: 0,
    lean: 0,
    steer: 0,
    rollRate: 0,
    slip: 0,
    mark: null,
    impact: 0,
    balanceTime: 0,
    air: false,
    pitch: 0,
    w: 0,
    slope: 0,
    t: 0,
    gas: 0,
    pressure: 0,
    battery: 100,
    voltage: 1,
    heat: 22,
    controller: 22,
    winding: 22,
    rotor: 0,
    regen: 0,
    front: 0,
    rear: 0,
    spin: 0,
    omega: 0,
    fork: 0,
    shock: 0,
    df: 0,
    ds: 0,
    arm: 0,
    leg: 0,
    pose: names.map(() => 0),
    wheelie: 0,
    score: 0,
    bank: 0,
    fall: 0,
    used: {},
    combo: "",
    hold: 0,
    dist: 0,
    jumps: 0,
  };
}
export function reason(s, n) {
  if (s.fall) return "Восстановление";
  if (n && s.v < 2) return "Сначала разгонись";
  if (n === 1 && (s.air || s.pitch || s.w)) return "Оба колеса на земле";
  if (n === 11 && (!s.air || s.vy < -3)) return "Только в прыжке";
  return "";
}
export function choose(s, n) {
  if (reason(s, n)) return false;
  if (!n && s.pitch) s.lowering = true;
  if (n === 1) s.w = 1.94 + Math.min(0.38, s.v * 0.036) + 0.13 / s.b.l;
  else if (!n) s.arm = s.leg = 0;
  else if (n <= 4) {
    s.arm = n;
    if (s.leg === 11 || (n === 4 && s.leg)) s.leg = 0;
  } else {
    s.leg = n;
    if (n === 11 || s.arm === 4) s.arm = 0;
  }
  return true;
}
export function obstacles(park) {
  let list = [
    [0, -40, 112, 0.15],
    [0, 2100, 112, 0.15],
    [park === 2 ? -56 : -9, 1030, park === 2 ? 0.15 : 0.6, 2140],
    [56, 1030, 0.15, 2140],
  ];
  if (park !== 2)
    for (let z = 9; z < 2050; z += 36)
      list.push([5.5, z, 2, 3], [24, z, 2, 3], [32, z + 6, 3, 12]);
  return list;
}
const maps = [0, 1, 2].map(obstacles);
// Segment versus expanded horizontal rectangles
export function sweep(park, x, z, X, Z, r) {
  let limit = 1;
  for (let [cx, cz, w, d] of maps[park]) {
    let a = w / 2 + r,
      b = d / 2 + r;
    if (
      Math.abs(cz - z) > b + Math.abs(Z - z) ||
      Math.abs(cx - x) > a + Math.abs(X - x)
    )
      continue;
    let dx = X - x || 1e-12,
      dz = Z - z || 1e-12;
    let p = (cx - a - x) / dx,
      q = (cx + a - x) / dx,
      u = (cz - b - z) / dz,
      v = (cz + b - z) / dz;
    let near = Math.max(0, Math.min(p, q), Math.min(u, v));
    if (near <= Math.min(Math.max(p, q), Math.max(u, v)))
      limit = Math.min(limit, near);
  }
  return limit;
}
export function ground(x, z, park) {
  let u = (z + 100) % 100;
  return park !== 2 && Math.abs(x - 10) <= 3 && u >= 35 && u < 45
    ? (u - 35) * 0.32
    : 0;
}
function spring(s, key, vel, load, k, d, m) {
  let a = s[key],
    v = s[vel];
  s[vel] +=
    (dt * (load - k * a * (1 + 35 * a * a) - d * v * (v < 0 ? 1.18 : 1))) / m;
  s[key] = Math.max(0, Math.min(0.095, a + dt * s[vel]));
}
export function step(s, i = {}) {
  let { b, park } = s;
  if (
    !Number.isFinite(
      s.x +
        s.z +
        s.v +
        s.y +
        s.dir +
        s.pitch +
        s.w +
        s.vy +
        s.lean +
        s.fork +
        s.shock +
        s.df +
        s.ds +
        s.gas +
        s.pressure +
        s.slope +
        s.heat +
        s.battery +
        s.steer +
        s.spin +
        s.slip +
        s.rollRate +
        s.impact +
        s.omega +
        s.rotor,
    ) ||
    !s.pose.every(Number.isFinite)
  )
    Object.assign(s, fresh(b, park));
  s.t += dt;
  if (s.fall) {
    if ((s.fall -= dt) <= 0)
      Object.assign(s, fresh(b, park), {
        t: s.t,
        ...(s.mark || {}),
        mark: s.mark,
        score: s.score,
        dist: s.dist,
        wheelie: s.wheelie,
        jumps: s.jumps,
        used: s.used,
        battery: s.battery,
      });
    return;
  }
  s.impact = Math.max(0, s.impact - dt * 3);
  // Reserve only flat sections with a clear path for the first few metres.
  if (!s.air && !s.pitch && s.v > 4 && Math.round(s.t * 120) % 120 === 0) {
    const sn = Math.sin(s.dir),
      cs = Math.cos(s.dir);
    if (
      sweep(park, s.x, s.z, s.x + sn * 8, s.z + cs * 8, 1) === 1 &&
      ground(s.x, s.z, park) === 0 &&
      ground(s.x + sn * b.l, s.z + cs * b.l, park) === 0 &&
      Math.abs(s.x - 10) > 3.6
    )
      s.mark = { x: s.x, z: s.z, dir: s.dir };
  }
  if (s.v < 1 || (s.leg === 11 && (!s.air || s.vy < -4))) choose(s, 0);
  const p = s.pose;
  let releasing = p.some((a, n) => a > 0.03 && n !== s.arm && n !== s.leg);
  for (let n = 2; n < p.length; n++) {
    if (n === s.arm || n === s.leg) {
      if (!releasing) p[n] = Math.min(1, p[n] + dt * 3.8);
    } else p[n] = Math.max(0, p[n] - dt * 5);
  }
  const m = b.m + 75,
    cm =
      (b.m * b.weight +
        75 * (0.48 - 0.22 * p[11] - 0.07 * p[6] + 0.09 * p[10])) /
      m;
  let height = (b.m * 0.44 + 75 * (b.h + 0.19 + 0.22 * p[5])) / m;
  let grip = (s.traction ?? 1) * b.grip * (park !== 2 && s.x > 28 ? 0.59 : 1);
  s.gas +=
    ((i.gas && !i.brake ? Math.min(1, Math.max(0, i.throttle ?? 1)) : 0) -
      s.gas) *
    dt *
    (b.ev ? 18 : 8);
  s.pressure += ((i.brake ? 1 : 0) - s.pressure) * dt * 18;
  let top = b.max / 3.6,
    k = s.v / top,
    c = b.drag / m,
    drag =
      c *
      s.v *
      s.v *
      (1 +
        0.14 * Math.abs(s.slip) +
        0.22 * p[4] +
        0.16 * p[5] +
        0.1 * p[7] +
        0.05 * (p[2] + p[3]));
  // Normalized open circuit voltage, thermal states in Celsius.
  let power = 1;
  if (b.ev) {
    let demand = s.gas * (1 - 0.5 * Math.min(1, k));
    s.voltage +=
      (0.84 + (0.16 * s.battery) / 100 - 0.09 * demand - s.voltage) * dt * 6;
    s.heat +=
      dt * (0.34 * demand * demand - (0.004 + 0.00023 * s.v) * (s.heat - 22));
    s.winding +=
      dt * (2.5 * demand * demand - (0.012 + 0.0005 * s.v) * (s.winding - 22));
    s.controller +=
      dt * (1.12 * demand - (0.011 + 0.0004 * s.v) * (s.controller - 22));
    power = Math.max(
      0.4,
      Math.min(
        1,
        (s.voltage - 0.65) * 4,
        (80 - s.heat) / 15,
        (135 - s.winding) / 25,
        (105 - s.controller) / 20,
      ),
    );
  } else {
    s.heat +=
      dt * (2.1 * s.gas + 0.24 - (0.012 + 0.00075 * s.v) * (s.heat - 22));
    power = Math.max(0.56, Math.min(1, (155 - s.heat) / 30));
  }
  s.rotor +=
    dt *
    ((b.ev ? k : 0.7 + k * 1.6 + ((k * 5) % 1) * 0.52) - s.rotor) *
    (b.ev ? 18 : 9);
  let drive =
    power *
    (b.a * (1 - k * k) + 0.21 + c * s.v * s.v) *
    s.gas *
    (b.ev ? Math.min(1, s.battery / 10) : 1);
  let regen =
    b.ev && !i.gas && !s.air
      ? Math.min(0.8, s.v * 0.2, (100 - s.battery) * 2)
      : 0;
  s.regen = regen;
  let accel = s.air
    ? 0
    : Math.min(grip * 8, i.brake ? 0 : drive) -
      0.21 -
      Math.max(0, 1 - (s.traction ?? 1)) * 0.84 -
      drag -
      regen -
      b.brake * s.pressure * grip -
      9.81 * Math.sin(s.slope);
  if (b.ev)
    s.battery = Math.max(
      0,
      Math.min(100, s.battery + dt * s.v * (regen * 0.004 - s.gas * 0.009)),
    );
  s.v = Math.max(0, s.v + accel * dt);
  const targetSteer = (Number(!!i.right) - Number(!!i.left)) * (1 - p[4]);
  const response = (12 - 2 * (p[2] + p[3])) / (1 + s.v * 0.024);
  s.steer += (targetSteer - s.steer) * dt * response;
  const yaw =
    s.steer *
    Math.min((s.v * 0.44) / b.l, (15 * grip) / (s.v + 4)) *
    (s.pitch ? 0.64 : 1);
  if (!s.air) {
    const laterality = Math.abs(yaw) * s.v;
    const traction =
      grip * 10.8 * Math.sqrt(Math.max(0.12, 1 - (accel / (12 * grip)) ** 2));
    const skid = Math.max(0, laterality - traction);
    s.slip +=
      (-Math.sign(yaw) * Math.min(0.48, skid * 0.071) - s.slip) *
      dt *
      (skid ? 5 : 7);
    s.dir += yaw * dt;
  }
  const bank =
    Math.atan2(yaw * s.v, 9.81) * 0.78 + 0.07 * (p[8] - p[9] + p[2] - p[3]);
  s.rollRate += ((bank - s.lean) * (10500 / m) - s.rollRate * 13) * dt;
  s.lean += s.rollRate * dt;
  let sn = Math.sin(s.dir + s.slip),
    cs = Math.cos(s.dir + s.slip),
    ds = s.v * dt * (s.air ? 1 : Math.cos(s.slope)),
    X = s.x + sn * ds,
    Z = s.z + cs * ds;
  function crash() {
    s.fall = 1.2;
    s.v = s.bank = s.w = s.gas = 0;
  }
  for (let offset of [0, b.l * 0.5, b.l]) {
    let a = offset * Math.sin(s.dir),
      d = offset * Math.cos(s.dir);
    if (sweep(park, s.x + a, s.z + d, X + a, Z + d, 0.34) < 1) {
      crash();
      return;
    }
  }
  let floor = ground(X, Z, park),
    front = ground(X + sn * b.l, Z + cs * b.l, park);
  if (floor > s.y + 0.13 || (!s.air && front - floor > 0.55)) {
    crash();
    return;
  }
  s.x = X;
  s.z = Z;
  s.dist += ds;
  if (s.air) {
    s.vy -= 9.81 * dt;
    s.y += s.vy * dt;
    s.slope += (Math.atan2(s.vy, s.v || 0.01) * 0.5 - s.slope) * dt * 5;
    if (s.y <= floor) {
      s.air = false;
      s.jumps++;
      s.impact = Math.min(1, -s.vy * 0.1);
      s.ds = s.df = -s.vy * 0.24;
      if (s.vy < -14 || p[11] > 0.6) crash();
      s.vy = 0;
      s.y = floor;
      s.slope = 0;
    }
  } else if (floor < s.y - 0.1) {
    s.air = true;
    s.vy = s.v * Math.sin(s.slope);
    s.v *= Math.cos(s.slope);
  } else {
    s.y = floor;
    s.slope = Math.atan2(
      front < floor
        ? floor - ground(X - sn * 0.1, Z - cs * 0.1, park)
        : front - floor,
      front < floor ? 0.1 : b.l,
    );
  }
  if (!s.air && (s.w || s.pitch)) {
    s.balanceTime += dt;
    const aim = 0.65 + 0.11 * (b.l - 1.2) - p[5] * 0.04;
    const help = Math.max(0, 1 - s.balanceTime / 4);
    let torque =
      (s.lowering ? -4 : 0) +
      2.65 * s.gas +
      help * s.gas * ((aim - s.pitch) * 2.1 - 0.72) -
      2.24 -
      5 * s.pressure +
      0.74 * s.pitch +
      s.slope +
      (0.49 - cm) * 3;
    s.w +=
      dt *
      ((torque * 43) / (b.I + 5 * p[7] + 4 * p[10] + 3 * p[11]) -
        3.5 * s.w +
        0.09 * p[5]);
    s.pitch += s.w * dt;
    if (s.pitch > 1.17) {
      crash();
      return;
    }
    if (s.pitch <= 0 || s.v < 0.7) {
      s.impact = Math.min(0.64, Math.abs(s.w) * 0.34);
      s.df = Math.abs(s.w) * 0.32;
      s.balanceTime = 0;
      s.lowering = false;
      s.pitch = s.w = 0;
    }
    if (!s.air && s.pitch > 0.1) s.wheelie += ds;
  }
  let load = s.pitch
    ? 0
    : Math.max(0, Math.min(1, cm - (accel * height) / (9.81 * b.l)));
  spring(s, "fork", "df", s.air ? 0 : m * 9.81 * load, b.k, b.d, m * 0.45);
  spring(
    s,
    "shock",
    "ds",
    s.air ? 0 : m * 9.81 * (1 - load),
    b.k * 1.22,
    b.d * 1.1,
    m * 0.55,
  );
  s.spin = s.air ? s.spin * 0.999 : s.v / b.r;
  s.omega = s.air || s.pitch ? s.omega * 0.999 : s.v / b.f;
  s.rear += dt * s.spin;
  s.front += dt * s.omega;
  let key = [s.pitch > 0.1 ? 1 : 0, s.arm, s.leg].filter(Boolean).join("+");
  if (key !== s.combo) {
    s.hold = 0;
    s.combo = key;
  }
  if (key && s.v > 2 && !s.fall && !releasing) {
    if ((s.hold += dt) > 0.35) {
      if (s.counted !== key) {
        s.used[key] = (s.used[key] || 0) + 1;
        s.counted = key;
      }
      s.bank +=
        ((dt * 18 + ds) * key.split("+").length) / Math.sqrt(s.used[key] || 1);
    }
  } else if (!s.air && !s.fall && !s.arm && !s.leg && !s.pitch && !releasing) {
    s.score += Math.round(s.bank * 1.2);
    s.bank = 0;
    s.counted = "";
  }
}
export function clock() {
  let acc = 0;
  return (t, fn) => {
    acc += Math.min(0.1, t);
    while (acc >= dt) {
      fn();
      acc -= dt;
    }
    return acc / dt;
  };
}
export const speed = (s) => Math.round(s.v * 3.6);
