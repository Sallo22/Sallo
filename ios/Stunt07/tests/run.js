import {
  bikes,
  fresh,
  choose,
  step,
  clock,
  speed,
  ground,
} from "../game/ride.js";
import assert from "node:assert/strict";
const gas = { gas: true };
function run(s, n, i) {
  for (let j = 0; j < n; j++) step(s, i);
}
console.log("model | km/h | 40 s | 60 s | stop m | 2s coast km/h");
for (let b of bikes) {
  let results = [];
  for (let fps of [30, 60, 120]) {
    let s = fresh(b, 2),
      tick = clock(),
      a,
      c,
      start;
    for (let n = 0; n < 40 * fps; n++) {
      if (n === 35 * fps) start = s.z;
      tick(1 / fps, () => {
        step(s, gas);
        if (s.v >= 40 / 3.6) a ??= s.t;
        if (s.v >= 60 / 3.6) c ??= s.t;
      });
    }
    let v = ((s.z - start) * 3.6) / 5;
    assert(Math.abs(v - b.max) < 2 && Math.abs(speed(s) - v) <= 1 && a < c);
    results.push(s.z);
    let co = fresh(b, 2);
    co.v = s.v;
    run(co, 240);
    assert(co.v < s.v && co.v > 0);
    let z = s.z;
    run(s, 1200, { brake: true, gas: true });
    assert(!s.v && !s.fall);
    if (fps === 60)
      console.log(
        b.name,
        [v, a, c, s.z - z, co.v * 3.6].map((x) => x.toFixed(2)).join(" | "),
      );
  }
  assert(results.every((x) => x === results[0]));
}
let s = fresh(bikes[1]);
assert(!choose(s, 1));
run(s, 240, gas);
assert(choose(s, 1));
let w = s.w;
assert(!choose(s, 1) && w === s.w);
run(s, 45, gas);
let off = structuredClone(s),
  br = structuredClone(s);
run(off, 60);
run(br, 60, { brake: true });
run(s, 60, gas);
assert(s.pitch > off.pitch && off.pitch > br.pitch);
run(off, 180);
assert(!off.pitch);
while (!s.fall && s.t < 10) step(s, gas);
assert(s.fall);
run(s, 150);
assert(!s.fall && !s.pitch && !s.v);
s.v = NaN;
step(s);
assert(Number.isFinite(s.z + s.v));
s = fresh(bikes[7]);
s.v = 145 / 3.6;
s.z = 2098;
run(s, 5, gas);
assert(s.fall);
s = fresh(bikes[1], 1);
while (!s.air && s.t < 8) {
  step(s, gas);
  if (s.z > 36 && s.z < 43) assert(s.y === ground(s.x, s.z, 1) && s.slope > 0);
}
assert(s.air && !choose(s, 1) && choose(s, 11));
run(s, 240, gas);
assert(s.jumps);
for (let n = 0; n < 1000; n++) {
  choose(s, 2 + (n % 9));
  run(s, 6, gas);
  assert(Number.isFinite(s.v + s.pitch + s.x + s.y));
}
s = fresh(bikes[1], 2);
run(s, 180, gas);
assert(choose(s, 5) && choose(s, 2));
run(s, 120, gas);
assert(s.pose[2] === 1 && s.pose[5] === 1 && s.bank > 0);
choose(s, 0);
run(s, 60, gas);
assert(s.score > 0 && s.pose[2] === 0);
for (let n = 2; n <= 10; n++) {
  assert(choose(s, n));
  run(s, 75, gas);
  assert(s.pose[n] === 1);
}
choose(s, 4);
run(s, 100, gas);
assert(s.arm === 4 && !s.leg);
let dl = s.z;
s.v = 0;
s.gas = 0;
run(s, 120);
assert(s.z === dl);
let count = 0;
clock()(60, () => count++);
assert(count === 12);
s = fresh(bikes[5], 2);
run(s, 450, gas);
let voltage = s.voltage,
  charge = s.battery;
assert(
  voltage < 1 &&
    s.heat > 22 &&
    s.controller > 22 &&
    s.winding > 22 &&
    charge < 100,
);
run(s, 120);
assert(s.voltage > voltage && s.battery > charge && s.regen > 0);
s.air = true;
s.y = 10;
let vx = s.v;
run(s, 30, gas);
assert(s.regen === 0 && s.v === vx && s.vy < 0);
s = fresh(bikes[4], 2);
run(s, 1200, gas);
assert(s.heat > 22);
let heat = s.heat;
run(s, 120);
assert(s.heat < heat);
s = fresh(bikes[1], 2);
run(s, 30, gas);
assert(s.gas > 0 && s.gas < 1);
let prev = s.v,
  delta = 0;
for (let n = 0; n < 3600; n++) {
  step(s, gas);
  assert(s.v >= prev && s.v <= s.b.max / 3.6 + 0.00001);
  delta = s.v - prev;
  prev = s.v;
}
assert(delta < 0.00001);
choose(s, 1);
run(s, 90, gas);
assert(s.wheelie > 0 && s.omega < s.v / s.b.f);
choose(s, 0);
run(s, 180, gas);
assert(!s.pitch && s.v > 0);
let withBrake = structuredClone(s),
  both = structuredClone(s);
run(withBrake, 40, { brake: true });
run(both, 40, { gas: true, brake: true });
assert(withBrake.v === both.v && both.pressure > 0 && both.pressure < 1);
run(both, 100);
assert(both.pressure < 0.001);
s = fresh(bikes[5], 2);
s.battery = 4;
let full = fresh(bikes[5], 2);
run(s, 120, gas);
run(full, 120, gas);
assert(s.v < full.v);
s = fresh(bikes[1], 2);
let coast = structuredClone(s);
s.v = coast.v = 15;
choose(s, 4);
run(s, 120);
run(coast, 120);
assert(s.v < coast.v);
let station = fresh(bikes[1]);
run(station, 240);
assert(station.z === 0 && station.x === 0);
// Port checkpoints, analogue input, cornering and clean recovery
let agile = fresh(bikes[1], 0);
run(agile, 360, gas);
assert(agile.mark?.z > 5);
let z0 = agile.mark.z;
agile.x = 5.5;
agile.z = 7;
agile.v = 15;
step(agile, gas);
assert(agile.fall);
run(agile, 150);
assert(!agile.fall && agile.z === z0 && agile.x === 0);
let low = fresh(bikes[1], 2),
  high = structuredClone(low);
run(low, 240, { gas: true, throttle: 0.4 });
run(high, 240, gas);
assert(low.v < high.v && low.v > 0);
high.v = 24;
run(high, 60, { right: true, brake: true });
assert(high.dir > 0 && high.slip < 0 && high.lean > 0);
run(high, 240);
assert(Math.abs(high.slip) < 0.001 && Math.abs(high.lean) < 0.001);

// F0601, F0605 — identical initial speed and braking for every material.
const { readFileSync } = await import('node:fs');
const roads = JSON.parse(readFileSync(new URL('../game/roads.json',import.meta.url)));
const stops = new Map();
for (const [id,,traction] of roads) {
  const bike = fresh(bikes[1], 2);
  Object.assign(bike, {traction, v:60/3.6});
  run(bike, 1200, {brake:true});
  assert.equal(bike.v,0);
  assert(bike.z>0 && bike.z<55);
  stops.set(id,bike.z);
}
assert(stops.get('clean_asphalt') < stops.get('worn_asphalt'));
assert(stops.get('concrete_floor_01') > stops.get('clean_asphalt'));
assert(stops.get('gravel_road') > stops.get('concrete_floor_01'));
assert(stops.get('asphalt_snow') > stops.get('gravel_road'));
if(process.env.STUNT_STOP)console.table(Object.fromEntries(stops));
