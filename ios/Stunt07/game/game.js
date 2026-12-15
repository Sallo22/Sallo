import * as T from "three";
import { world, V, dispose } from "./world.js";
import { model } from "./model.js";
import {
  bikes,
  names,
  speed,
  fresh,
  choose,
  reason,
  step,
  clock,
  sweep,
} from "./ride.js";
import { bind, input, clear } from "./input.js";
import { unlock, audio } from "./sound.js";
const $ = (id) => document.getElementById(id);
import { surfaces } from "./materials.js";
const defaults = {
  pavement: 0,
  id: "pit125",
  park: 0,
  time: 0,
  rider: 0,
  top: "#17181d",
  pants: "#191a20",
  helmet: "#faf9f4",
  shoes: "#303135",
  gloves: "#25262b",
  body: "#e22b18",
  rims: "#eb3917",
  number: "07",
  scale: 1,
  pad: 0,
  height: 1.28,
  distance: 2.85,
  fav: 4,
  eco: 0,
};
function read(key) {
  try {
    return JSON.parse(localStorage.getItem("city." + key));
  } catch {
    return null;
  }
}
function save(key, v) {
  try {
    localStorage.setItem("city." + key, JSON.stringify(v));
  } catch {
    hint("Нет места для сохранения");
  }
}
let o = { ...defaults, ...read("options") },
  records = read("records") || {},
  replay = read("film");
const scene = new T.Scene(),
  camera = new T.PerspectiveCamera(48, 1, 0.025, 420),
  renderer = new T.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
document.body.append(renderer.domElement);
renderer.outputColorSpace = T.SRGBColorSpace;
renderer.toneMapping = T.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.15;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = T.PCFSoftShadowMap;
let mode = "",
  paused = false,
  eye = false,
  s,
  rig,
  city,
  angle = 1.94,
  follow = 0,
  before,
  tick = clock(),
  frames = [],
  last = 0,
  timer,
  quality = 1.5,
  ctr = 0,
  avg = 0;
function resize() {
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  renderer.setPixelRatio(o.eco ? 1 : Math.min(devicePixelRatio, quality, 2));
  renderer.setSize(innerWidth, innerHeight);
}
window.onresize = resize;
function hint(str) {
  $("tip").hidden = false;
  $("tip").textContent = str;
  clearTimeout(timer);
  timer = setTimeout(() => ($("tip").hidden = true), 1300);
}
function setup(reload = true) {
  if (rig) {
    dispose(rig.root);
    dispose(rig.contact);
  }
  if (reload && city?.key !== [o.park, o.time, o.pavement, o.eco].join("-")) {
    if (city) {
      city.root.traverse((m) => m.shadow?.dispose());
      dispose(city.root);
    }
    city = world(scene, o.park, o.time, o.pavement, o.eco);
    city.key = [o.park, o.time, o.pavement, o.eco].join("-");
  }
  let b = bikes.find((b) => b.id === o.id) || bikes[1];
  s = fresh(b, o.park);
  s.traction = surfaces[o.pavement]?.[2] ?? 1;
  before = { ...s };
  rig = model(scene, b, o);
  $("spec").textContent =
    b.max +
    " км/ч　·　" +
    (b.ev ? "Электро" : "Бензин") +
    "　·　★ " +
    (records[b.id] || 0);
  $("fav").textContent = "★ " + names[o.fav];
  document.body.style.setProperty("--pad", o.pad + "px");
  document.body.style.setProperty("--scale", o.scale);
  $("play").hidden = !replay;
  resize();
}
let palette = [
  "#17181d",
  "#191a20",
  "#faf9f4",
  "#303135",
  "#25262b",
  "#e22b18",
  "#eb3917",
  "#345aba",
  "#987950",
  "#29907a",
  "#57388c",
];
let colors = [
  "Чёрный",
  "Графит",
  "Белый",
  "Асфальт",
  "Уголь",
  "Алый",
  "Огонь",
  "Кобальт",
  "Песок",
  "Мята",
  "Индиго",
];
function field(key, title, values, labels, target = "fields") {
  let label = document.createElement("label"),
    el = document.createElement("select");
  if (target === "choices")
    title = { id: "Мотоцикл", park: "Площадка", time: "Свет" }[key];
  label.textContent = title;
  el.id = "opt-" + key;
  el.ariaLabel = title;
  values.forEach((v, n) =>
    el.add(new Option(labels?.[n] ?? v, v, false, v === o[key])),
  );
  el.onchange = () => {
    o[key] = values[el.selectedIndex];
    setup(["park", "time", "pavement", "eco"].includes(key));
    if (target === "choices") save("options", o);
  };
  label.append(el);
  $(target).append(label);
}
function fields() {
  $("choices").replaceChildren();
  $("fields").replaceChildren();
  field(
    "id",
    "",
    bikes.map((b) => b.id),
    bikes.map((b) => b.name),
    "choices",
  );
  let spec = document.createElement("span");
  spec.id = "spec";
  $("choices").append(spec);
  field(
    "park",
    "",
    [0, 1, 2],
    ["Набережная", "Рампы", "Полигон · 2 км"],
    "choices",
  );
  field("time", "", [0, 1, 2], ["День", "Закат", "Вечер"], "choices");
  if (surfaces.length)
    field(
      "pavement",
      "Покрытие",
      surfaces.map((_, i) => i),
      surfaces.map(([, name, g]) => name + " · " + Math.round(g * 100) + "%"),
    );
  field("rider", "Райдер", [0, 1], ["Макс · 178", "Дэн · 189"]);
  for (let [k, v] of Object.entries({
    top: "Худи",
    pants: "Брюки",
    helmet: "Шлем",
    shoes: "Обувь",
    gloves: "Перчатки",
    body: "Пластик",
    rims: "Диски",
  }))
    field(k, v, palette, colors);
  field(
    "number",
    "Номер",
    Array.from({ length: 100 }, (_, i) => String(i).padStart(2, "0")),
  );
  field("height", "Высота", [1.28, 1.45, 1.65]);
  field("distance", "Дистанция", [2.8, 2.85, 3.4]);
  field("scale", "Кнопки", [0.9, 1, 1.1]);
  field("pad", "Отступ", [0, 8, 16]);
  field(
    "fav",
    "Избранное",
    names.slice(1).map((_, i) => i + 1),
    names.slice(1),
  );
  field("eco", "Графика", [0, 1], ["Авто", "Эконом"]);
}
fields();
setup();
$("settings").onclick = () => ($("custom").hidden = false);
$("apply").onclick = () => {
  save("options", o);
  $("custom").hidden = true;
};
$("reset").onclick = () => {
  o = { ...defaults };
  fields();
  setup();
};
let drag;
$("garage").onpointerdown = (e) => {
  if (!e.target.closest("button,select")) {
    drag = e.clientX;
    $("garage").setPointerCapture(e.pointerId);
  }
};
$("garage").onpointermove = (e) => {
  if (drag != null) {
    angle += (e.clientX - drag) * 0.012;
    drag = e.clientX;
  }
};
$("garage").onlostpointercapture = () => (drag = null);
function start(m) {
  unlock();
  clear();
  ctr = 0;
  mode = m;
  paused = eye = false;
  follow = 0;
  frames = [];
  tick = clock();
  if (m === "play") o = { ...defaults, ...replay.options };
  setup(m === "play");
  $("garage").hidden =
    $("stop").hidden =
    $("grid").hidden =
    $("tip").hidden =
      true;
  $("hud").hidden = false;
  for (let k of ["left", "right", "extra"]) $(k).hidden = m === "play";
  if (m === "train") hint("Газ ↑ подъём　·　Потяни вниз, чтобы ослабить газ");
  if (m === "free" && !read("learned"))
    hint("Удерживай газ　·　Коснись «Подъём»");
}
for (let m of ["free", "timed", "train", "play"]) $(m).onclick = () => start(m);
function stop(done = false) {
  clear();
  audio(null);
  paused = true;
  $("stop").hidden = false;
  $("grid").hidden = true;
  $("resume").hidden = done;
  $("result").textContent =
    (done ? "Финиш" : "Пауза") + "　·　" + s.score + " очк.";
}
$("pause").onclick = () => stop();
$("resume").onclick = () => {
  unlock();
  last = performance.now();
  paused = false;
  $("stop").hidden = true;
};
$("home").onclick = () => {
  o = { ...defaults, ...read("options") };
  mode = "";
  paused = eye = false;
  $("hud").hidden = $("stop").hidden = true;
  $("garage").hidden = false;
  setup();
};
$("restart").onclick = () => start(mode);
$("cam").onclick = () => (eye = !eye);
function blur() {
  clear();
  if (mode && !paused) stop();
  last = 0;
}
window.onblur = blur;
document.onvisibilitychange = () => {
  if (document.hidden) blur();
};
renderer.domElement.addEventListener("webglcontextlost", (e) => {
  e.preventDefault();
  blur();
});
renderer.domElement.addEventListener("webglcontextrestored", resize);
function select(n) {
  if (!mode || paused || mode === "play") return;
  if (!choose(s, n)) hint(reason(s, n));
  else if (n === 1) save("learned", true);
  $("grid").hidden = true;
}
for (let [id, k] of Object.entries({
  lt: "left",
  rt: "right",
  brake: "brake",
  gas: "gas",
}))
  bind($(id), k, null, null, () => select(1));
bind($("lift"), "lift", () => select(1));
$("sit").onclick = () => select(0);
$("fav").onclick = () => select(o.fav);
names.forEach((name, n) => {
  let btn = document.createElement("button");
  btn.textContent = name;
  btn.dataset.n = n;
  btn.onclick = () => select(n);
  $("grid").append(btn);
});
let close = document.createElement("button");
close.textContent = "×";
close.onclick = () => ($("grid").hidden = true);
$("grid").append(close);
bind(
  $("tricks"),
  "tricks",
  () => {
    $("grid").hidden = !$("grid").hidden;
    $("tip").hidden = true;
  },
  (el) => {
    if (el?.dataset.n) select(+el.dataset.n);
  },
);
document.addEventListener(
  "pointerdown",
  (e) => {
    if (!e.target.closest("#grid,#tricks")) $("grid").hidden = true;
  },
  true,
);
function advance() {
  if (paused) return;
  before = { ...s };
  if (mode === "play") {
    let n = Math.floor(ctr++ / 6);
    if (n >= replay.frames.length) {
      stop(true);
      return;
    }
    const current = replay.frames[n],
      next = replay.frames[n + 1] || current;
    const alpha = ((ctr - 1) % 6) / 6;
    s = {
      ...current,
      b: s.b,
      pose: current.pose.map((v, k) => v + (next.pose[k] - v) * alpha),
    };
    for (let k of [
      "x",
      "y",
      "z",
      "dir",
      "front",
      "rear",
      "steer",
      "pitch",
      "lean",
      "fork",
      "shock",
      "slope",
    ])
      s[k] = current[k] + (next[k] - current[k]) * alpha;
    if (n === 0) before = { ...s };
    return;
  }
  ctr = 0;
  step(s, input);
  if (s.fall) {
    clear();
    frames = [];
  } else if (Math.round(s.t * 120) % 6 === 0) {
    let { b, used, mark, ...snapshot } = s;
    frames.push({ ...snapshot, pose: s.pose.slice() });
    if (frames.length > 400) frames.shift();
  }
  if (s.score > before.score) {
    hint("Чисто!  +" + (s.score - before.score));
    if (frames.at(-1)?.score !== s.score) {
      const { b, used, mark, ...rest } = s;
      frames.push({ ...rest, pose: s.pose.slice() });
    }
    if (mode !== "train") {
      records[o.id] = Math.max(records[o.id] || 0, s.score);
      save("records", records);
    }
    replay = { frames: frames.slice(), options: { ...o } };
    save("film", replay);
  }
  if (mode === "timed" && s.t >= 60) stop(true);
}
function render(t) {
  let d = last ? Math.max(0, (t - last) / 1000) : 0;
  last = t;
  if (d > 0 && d < 0.2) avg = avg * 0.96 + d * 0.04;
  if (t % 1500 < 20 && avg > 0.024 && quality > 1) {
    quality -= 0.25;
    resize();
  }
  let a = mode && !paused ? tick(d, advance) : 1;
  let state = { impact: 0, slip: 0, ...s };
  if (mode && !paused && !before.fall && !s.fall)
    for (let k of ["x", "y", "z", "dir", "pitch", "lean", "front", "rear"])
      state[k] = before[k] + (s[k] - before[k]) * a;
  let { x, y, z, dir, pose: p } = state;
  rig.update(state, eye);
  city.update(state, !mode);
  camera.fov = eye ? 78 : mode ? 47 + 4 * Math.min(1, s.v / 36) : 39;
  camera.updateProjectionMatrix();
  if (!mode) {
    let center = V(x, 0.86, -z - 0.52);
    camera.position
      .copy(center)
      .add(V(3.72 * Math.sin(angle), 0.265, 3.72 * Math.cos(angle)));
    camera.lookAt(center);
    camera.setViewOffset(
      innerWidth,
      innerHeight,
      -innerWidth * 0.098,
      0,
      innerWidth,
      innerHeight,
    );
  } else {
    camera.clearViewOffset();
    follow += (dir - follow) * Math.min(1, d * 10);
    if (eye) {
      camera.position.copy(rig.head.localToWorld(V(0, -0.045, 0.012)));
      let handle = rig.bars.localToWorld(V(0, 0.07, 0)),
        delta = handle.sub(camera.position);
      let down = Math.atan2(-delta.y, Math.hypot(delta.x, delta.z));
      camera.rotation.set(
        -Math.max(-0.1, down - 0.425),
        -dir,
        -s.lean * 0.12,
        "YXZ",
      );
    } else {
      let D =
        o.distance +
        0.42 * p[5] +
        0.57 * p[11] +
        s.pitch * 0.54 +
        Math.min(0.16, s.v * 0.004);
      if (before.fall && !s.fall) follow = dir;
      let dx = -Math.sin(follow) * D,
        dz = Math.cos(follow) * D;
      let fraction = sweep(o.park, x, z, x + dx, z - dz, 0.19);
      camera.position.set(
        x + dx * fraction,
        y + o.height + (1 - fraction) * 1.6 - 0.074 * state.impact,
        -z + dz * fraction,
      );
      camera.lookAt(x, y + 0.87 + p[5] * 0.105 + s.pitch * 0.137, -z);
    }
    audio(paused || mode === "play" ? null : s);
    let title = s.fall
      ? "Восстановление"
      : s.combo
          .split("+")
          .filter(Boolean)
          .map((n) => names[n])
          .join(" + ") || ["Набережная", "Рампы", "Полигон"][o.park];
    $("name").textContent = title;
    $("marker").style.left = Math.min(98, s.pitch * 84) + "%";
    $("balance").classList.toggle("idle", !s.combo && !s.fall && !s.air);
    $("track").hidden = !s.pitch;
    if (s.air && !s.combo) $("name").textContent = "В воздухе";
    if (s.pitch > 0.1 && !s.fall)
      $("name").textContent = title + "  " + s.wheelie.toFixed(1) + " м";
    $("gas").style.setProperty("--pedal", s.gas * 100 + "%");
    $("gas").classList.toggle("warn", s.pitch > 0.94);
    $("fav").classList.toggle(
      "selected",
      o.fav === s.arm || o.fav === s.leg || (o.fav === 1 && s.pitch > 0.1),
    );
    const panel = s.b.ev
      ? "S · " + Math.round(s.battery) + "%"
      : "G" + Math.min(5, 1 + Math.floor((s.v * 18) / s.b.max));
    const mission =
      s.wheelie < 20
        ? "Вили　" + Math.floor(s.wheelie) + " / 20 м"
        : s.jumps < 3
          ? "Прыжки　" + s.jumps + " / 3"
          : "✓ Задания";
    const info =
      (eye ? "" : "<b>" + speed(s) + "</b> км/ч<i>" + panel + "</i>") +
      "<span>" +
      (mode === "timed"
        ? Math.ceil(60 - s.t) + " с　"
        : mode === "play"
          ? "Повтор　"
          : "") +
      "★ " +
      s.score +
      (s.bank ? "　+" + Math.round(s.bank) : "") +
      "</span><small>" +
      mission +
      "</small>";
    if ($("readout").innerHTML !== info) $("readout").innerHTML = info;
    if (!$("grid").hidden)
      names.forEach((_, n) => {
        let el = $("grid").children[n];
        el.classList.toggle(
          "selected",
          n === 1 ? s.pitch > 0 : n === s.leg || n === s.arm,
        );
        el.dataset.reason = reason(s, n);
      });
  }
  renderer.render(scene, camera);
  requestAnimationFrame(render);
}
requestAnimationFrame(render);
