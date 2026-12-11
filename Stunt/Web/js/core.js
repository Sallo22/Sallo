'use strict';
// Shared helpers, save data and game content tables.

const TAU = Math.PI * 2;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const smooth = (t) => t * t * (3 - 2 * t);
const damp = (a, b, k, dt) => lerp(a, b, 1 - Math.exp(-k * dt));
const wrapAngle = (a) => Math.atan2(Math.sin(a), Math.cos(a));

class RNG {
  constructor(seed) { this.s = (seed >>> 0) || 1; }
  next() {
    let t = (this.s += 0x6d2b79f5);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  r(a, b) { return a + (b - a) * this.next(); }
  int(n) { return Math.floor(this.next() * n); }
  chance(p) { return this.next() < p; }
  pick(a) { return a[this.int(a.length)]; }
}

function hexA(hex, a) {
  const n = parseInt(hex.slice(1), 16);
  return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${a})`;
}
function shade(hex, t) {
  // t<0 darker, t>0 lighter
  const n = parseInt(hex.slice(1), 16);
  let r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255;
  const to = t < 0 ? 0 : 255, k = Math.abs(t);
  r = Math.round(r + (to - r) * k); g = Math.round(g + (to - g) * k); b = Math.round(b + (to - b) * k);
  return '#' + ((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1);
}
function mixHex(a, b, t) {
  const x = parseInt(a.slice(1), 16), y = parseInt(b.slice(1), 16);
  const c = (s) => Math.round(((x >> s) & 255) + (((y >> s) & 255) - ((x >> s) & 255)) * t);
  return '#' + ((1 << 24) | (c(16) << 16) | (c(8) << 8) | c(0)).toString(16).slice(1);
}

// ---------- Native bridge (WKWebView) with browser fallback ----------
const Native = {
  post(name, body) {
    try { window.webkit.messageHandlers[name].postMessage(body); return true; } catch (e) { return false; }
  },
  haptic(kind) { Native.post('haptic', kind); },
};

// ---------- Content ----------
const SURF = {
  asphalt: { name: 'Асфальт', grip: 1.0, drag: 0.0, brake: 1.0 },
  snow: { name: 'Снег', grip: 0.55, drag: 0.35, brake: 0.45 },
  ice: { name: 'Лёд', grip: 0.12, drag: 0.0, brake: 0.12 },
  mud: { name: 'Грязь', grip: 0.6, drag: 1.1, brake: 0.75 },
  sand: { name: 'Песок', grip: 0.75, drag: 1.4, brake: 0.9 },
  puddle: { name: 'Лужа', grip: 0.35, drag: 0.25, brake: 0.35 },
  gravel: { name: 'Гравий', grip: 0.7, drag: 0.3, brake: 0.7 },
};

// Vehicle classes: pit, moped, scooter, ekick, bmx, quad, police
// engine = motor torque, speed = top speed m/s, lift = wheelie tendency, spin = air spin rate,
// tough = landing tolerance, grip, mass, noise (police heat factor)
const VEHICLES = [
  { id: 'pit_maloy', cls: 'pit', name: 'Питбайк «Малой»', price: 0, color: '#e8442e', accent: '#1d1f27', engine: 62, speed: 19, lift: 1.0, spin: 1.0, tough: 1.0, grip: 1.0, mass: 1.0, noise: 1.0, desc: 'Первый байк. Лёгкий, честный, любит вилли.' },
  { id: 'pit_cross', cls: 'pit', name: 'Питбайк «Кросс 125»', price: 2500, color: '#2f7de5', accent: '#f2f4f7', engine: 74, speed: 22, lift: 1.1, spin: 1.05, tough: 1.15, grip: 1.05, mass: 1.0, noise: 1.1, desc: 'Длинный ход подвески. Мягкие посадки.' },
  { id: 'pit_pro', cls: 'pit', name: 'Питбайк «Про 190»', price: 9000, color: '#f2b632', accent: '#15161c', engine: 92, speed: 26, lift: 1.2, spin: 1.15, tough: 1.3, grip: 1.1, mass: 1.05, noise: 1.25, desc: 'Злой мотор. Вилли от одного касания газа.' },
  { id: 'moped_alfa', cls: 'moped', name: 'Мопед «Альфа»', price: 1200, color: '#3a9b5c', accent: '#d9dde3', engine: 58, speed: 18, lift: 0.75, spin: 0.75, tough: 1.35, grip: 1.0, mass: 1.3, noise: 1.3, desc: 'Тяжёлый трудяга. Почти не переворачивается.' },
  { id: 'moped_delta', cls: 'moped', name: 'Мопед «Дельта Спорт»', price: 4500, color: '#d6336c', accent: '#22242c', engine: 72, speed: 22, lift: 0.85, spin: 0.85, tough: 1.4, grip: 1.05, mass: 1.25, noise: 1.35, desc: 'Спортивный бак и прямототочный выхлоп.' },
  { id: 'scoot_kick', cls: 'kick', name: 'Самокат «Пинок»', price: 600, color: '#8b5cf6', accent: '#e5e7eb', engine: 34, speed: 13, lift: 0.9, spin: 1.45, tough: 0.8, grip: 1.0, mass: 0.6, noise: 0.05, desc: 'Без мотора. Тихий: полиция почти не замечает.' },
  { id: 'scoot_e', cls: 'escooter', name: 'Электросамокат «Вольт»', price: 1800, color: '#10b5c4', accent: '#1a1c22', engine: 66, speed: 20, lift: 0.95, spin: 1.3, tough: 0.8, grip: 0.95, mass: 0.7, noise: 0.25, desc: 'Резкий старт, маленькие колёса.' },
  { id: 'scoot_maxi', cls: 'maxi', name: 'Макси-скутер «Барон»', price: 6000, color: '#1f2937', accent: '#e8c36a', engine: 80, speed: 25, lift: 0.7, spin: 0.7, tough: 1.5, grip: 1.1, mass: 1.45, noise: 0.9, desc: 'Солидный, тяжёлый, мчит по прямой.' },
  { id: 'bmx', cls: 'bmx', name: 'BMX «Двор»', price: 900, color: '#f97316', accent: '#111827', engine: 40, speed: 15, lift: 1.1, spin: 1.6, tough: 0.9, grip: 1.05, mass: 0.6, noise: 0.05, desc: 'Педали и чистая акробатика.' },
  { id: 'bmx_pro', cls: 'bmx', name: 'BMX «Про Стрит»', price: 5000, color: '#22c55e', accent: '#0f172a', engine: 50, speed: 17, lift: 1.2, spin: 1.85, tough: 1.0, grip: 1.1, mass: 0.6, noise: 0.05, desc: 'Самый быстрый на сальто.' },
  { id: 'quad', cls: 'quad', name: 'Квадроцикл «Буйвол»', price: 7500, color: '#65a30d', accent: '#1c1917', engine: 88, speed: 21, lift: 0.6, spin: 0.65, tough: 2.0, grip: 1.3, mass: 1.7, noise: 1.5, desc: 'Танк: грязь, песок и жёсткие посадки не страшны.' },
  // Boss rewards
  { id: 'boss_pchelka', cls: 'moped', name: 'Мопед «Пчёлка» бабы Зины', price: -1, boss: 0, color: '#facc15', accent: '#111111', engine: 70, speed: 21, lift: 0.95, spin: 1.0, tough: 1.6, grip: 1.25, mass: 1.15, noise: 0.8, desc: 'Трофей. Шипованная резина: лёд как асфальт.' },
  { id: 'boss_molniya', cls: 'escooter', name: 'Самокат «Молния»', price: -1, boss: 1, color: '#38bdf8', accent: '#f8fafc', engine: 90, speed: 27, lift: 1.1, spin: 1.5, tough: 0.95, grip: 1.05, mass: 0.75, noise: 0.2, desc: 'Трофей курьера. Самый резкий разгон.' },
  { id: 'boss_yava', cls: 'moped', name: 'Мотоцикл «Ява» Палыча', price: -1, boss: 2, color: '#b91c1c', accent: '#e5e7eb', engine: 100, speed: 28, lift: 1.0, spin: 0.9, tough: 1.6, grip: 1.15, mass: 1.35, noise: 1.6, desc: 'Трофей. Классика, ревёт на весь район.' },
  { id: 'boss_beton', cls: 'pit', name: 'Питбайк «Бетон»', price: -1, boss: 3, color: '#a3a3a3', accent: '#f59e0b', engine: 105, speed: 28, lift: 1.3, spin: 1.25, tough: 1.8, grip: 1.15, mass: 1.1, noise: 1.3, desc: 'Трофей прораба. Неубиваемый.' },
  { id: 'boss_dachnik', cls: 'quad', name: 'Квадро «Дачник»', price: -1, boss: 4, color: '#16a34a', accent: '#fde047', engine: 115, speed: 26, lift: 0.8, spin: 0.85, tough: 2.4, grip: 1.45, mass: 1.6, noise: 1.4, desc: 'Трофей. Песок и грязь его не тормозят.' },
  { id: 'boss_dps', cls: 'police', name: 'ДПС-Мот майора Громова', price: -1, boss: 5, color: '#f8fafc', accent: '#1d4ed8', engine: 120, speed: 31, lift: 1.05, spin: 1.1, tough: 1.9, grip: 1.2, mass: 1.3, noise: 0.0, desc: 'Главный трофей. Полиция думает, что ты свой.' },
];
const vehicleById = (id) => VEHICLES.find((v) => v.id === id) || VEHICLES[0];

const RIDERS = [
  { id: 'kolyan', name: 'Колян', price: 0, skin: '#f2c29b', top: '#e8442e', pants: '#2b3a55', helmet: '#f8fafc', visor: '#1e293b', hair: '#5b3a24' },
  { id: 'tolyan', name: 'Толян', price: 800, skin: '#e9b48a', top: '#2563eb', pants: '#1f2937', helmet: '#facc15', visor: '#0f172a', hair: '#1f1a17' },
  { id: 'zina', name: 'Баба Зина', price: 2000, skin: '#f0c4a4', top: '#a855f7', pants: '#4b5563', helmet: '#fb7185', visor: '#3f3f46', hair: '#d4d4d8', scarf: true },
  { id: 'petuh', name: 'Петух', price: 3500, skin: '#f5f5f4', top: '#f97316', pants: '#facc15', helmet: '#dc2626', visor: '#111827', hair: '#dc2626', chicken: true },
  { id: 'ded', name: 'Дед Мороз', price: 6000, skin: '#f2c29b', top: '#dc2626', pants: '#dc2626', helmet: '#f8fafc', visor: '#334155', hair: '#f8fafc', beard: true },
];

const PAINTS = ['#e8442e', '#2f7de5', '#22c55e', '#f2b632', '#111827', '#f8fafc', '#8b5cf6', '#f97316', '#ec4899', '#14b8a6'];

const UPGRADES = [
  { id: 'engine', name: 'Мотор', hint: 'разгон и скорость' },
  { id: 'susp', name: 'Подвеска', hint: 'жёсткие посадки' },
  { id: 'tires', name: 'Резина', hint: 'сцепление на льду и в грязи' },
  { id: 'spin', name: 'Акробатика', hint: 'быстрее сальто' },
];
const upgradePrice = (lvl) => [300, 700, 1300, 2200, 3500][lvl] || 0;

// Bosses: AI rival per location
const BOSSES = [
  { id: 0, name: 'Баба Зина', title: 'Королева гололёда', vehicle: 'boss_pchelka', rider: 'zina', pace: 0.80, line: 'Внучок, я в твоём возрасте на санках с горки…', reward: 1500 },
  { id: 1, name: 'Курьер Самокатыч', title: 'Доставка за 5 минут', vehicle: 'boss_molniya', rider: 'tolyan', pace: 0.84, line: 'У меня заказ горит. Не мешай!', reward: 2500 },
  { id: 2, name: 'Механик Палыч', title: 'Гроза гаражей', vehicle: 'boss_yava', rider: 'ded', pace: 0.87, line: 'Эту «Яву» я сам собрал. Догони, сынок.', reward: 3500 },
  { id: 3, name: 'Прораб Вася', title: 'Сдаём объект', vehicle: 'boss_beton', rider: 'tolyan', pace: 0.89, line: 'Каску надел? Тогда погнали.', reward: 4500 },
  { id: 4, name: 'Фермер Петрович', title: 'Хозяин карьера', vehicle: 'boss_dachnik', rider: 'kolyan', pace: 0.91, line: 'По песку меня ещё никто не обгонял.', reward: 6000 },
  { id: 5, name: 'Майор Громов', title: 'Финальный босс', vehicle: 'boss_dps', rider: 'kolyan', pace: 0.93, police: true, line: 'Обгонишь меня — забудем про штрафы.', reward: 10000 },
];

// Locations: theme drives art, surfaces and difficulty.
const LOCATIONS = [
  { id: 0, key: 'winter', name: 'Зимний двор', sub: 'Снег и лёд: тормоза хуже, легко перевернуться', len: 620, diff: 1.0, night: false, weather: 'snow', surfaces: ['snow', 'snow', 'ice'], surfChance: 0.45, wind: 0.3, reward: 400 },
  { id: 1, key: 'night', name: 'Ночной город', sub: 'Тёплые фонари, мокрый асфальт, большие трамплины', len: 720, diff: 1.2, night: true, weather: 'none', surfaces: ['puddle'], surfChance: 0.3, wind: 0.2, reward: 600 },
  { id: 2, key: 'garages', name: 'Осенние гаражи', sub: 'Грязь, лужи и сильный ветер', len: 760, diff: 1.35, night: false, weather: 'leaves', surfaces: ['mud', 'puddle', 'mud'], surfChance: 0.45, wind: 0.8, reward: 800 },
  { id: 3, key: 'build', name: 'Стройка', sub: 'Балки, контейнеры и огромные прыжки', len: 800, diff: 1.5, night: false, weather: 'dust', surfaces: ['gravel', 'sand'], surfChance: 0.35, wind: 0.4, reward: 1000 },
  { id: 4, key: 'quarry', name: 'Дачный карьер', sub: 'Песок вязнет, прыжки до неба', len: 860, diff: 1.7, night: false, weather: 'dust', surfaces: ['sand', 'sand', 'puddle'], surfChance: 0.5, wind: 0.6, reward: 1300 },
  { id: 5, key: 'port', name: 'Ночной порт', sub: 'Краны, контейнеры и вся полиция города', len: 900, diff: 1.9, night: true, weather: 'rain', surfaces: ['puddle', 'asphalt'], surfChance: 0.35, wind: 0.5, reward: 1700 },
];

// Missions per location (3 stars). type: finish | score | trick | wheelie | flips | escape | coins | nocrash
const MISSIONS = [
  [{ t: 'finish', txt: 'Доехать до финиша' }, { t: 'score', v: 6000, txt: 'Набрать 6 000 очков' }, { t: 'wheelie', v: 40, txt: 'Вилли 40 метров за раз' }],
  [{ t: 'finish', txt: 'Доехать до финиша' }, { t: 'flips', v: 3, txt: 'Сделать 3 сальто' }, { t: 'score', v: 10000, txt: 'Набрать 10 000 очков' }],
  [{ t: 'finish', txt: 'Доехать до финиша' }, { t: 'escape', v: 1, txt: 'Уйти от полиции' }, { t: 'combo', v: 5, txt: 'Комбо ×5' }],
  [{ t: 'finish', txt: 'Доехать до финиша' }, { t: 'trick', v: 'superman', txt: 'Сделать «Супермена»' }, { t: 'score', v: 16000, txt: 'Набрать 16 000 очков' }],
  [{ t: 'finish', txt: 'Доехать до финиша' }, { t: 'flips', v: 2, single: true, txt: 'Двойное сальто' }, { t: 'coins', v: 120, txt: 'Собрать 120 монет' }],
  [{ t: 'finish', txt: 'Доехать до финиша' }, { t: 'escape', v: 1, stars: 4, txt: 'Уйти от погони на 4★' }, { t: 'score', v: 25000, txt: 'Набрать 25 000 очков' }],
];

// Trick catalogue (air tricks are performed by the A/B buttons; each press does the next one of its family)
const AIR_TRICKS = {
  A: [
    { id: 'nohands', name: 'Без рук', pts: 300 },
    { id: 'superman', name: 'Супермен', pts: 600 },
    { id: 'indian', name: 'Индиан', pts: 800 },
  ],
  B: [
    { id: 'cancan', name: 'Кан-кан', pts: 300 },
    { id: 'heelclick', name: 'Хилклик', pts: 550 },
    { id: 'nofoot', name: 'Ноу-фут', pts: 750 },
  ],
};

// ---------- Save ----------
const SAVE_KEY = 'stunt.v2';
const defaultSave = () => ({
  coins: 300, vehicle: 'pit_maloy', owned: ['pit_maloy'], rider: 'kolyan', ownedRiders: ['kolyan'],
  paint: {}, up: {}, stars: {}, best: {}, unlocked: 1, bosses: [], daily: { day: '', streak: 0 },
  stats: { flips: 0, escapes: 0, runs: 0 }, tutorial: false, sound: true, music: true,
});
const Save = {
  d: defaultSave(),
  load() {
    let raw = window.__STUNT_SAVE__ || null;
    if (!raw) { try { raw = localStorage.getItem(SAVE_KEY); } catch (e) {} }
    if (raw) { try { Object.assign(this.d, JSON.parse(raw)); } catch (e) {} }
  },
  save() {
    const raw = JSON.stringify(this.d);
    try { localStorage.setItem(SAVE_KEY, raw); } catch (e) {}
    Native.post('save', raw);
  },
  up(vid, k) { return ((this.d.up[vid] || {})[k]) || 0; },
  paintOf(v) { return this.d.paint[v.id] || v.color; },
};
