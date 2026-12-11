'use strict';
// Menus, touch controls, pause and results around the canvas Game.
const $ui = document.getElementById('ui'), cv = document.getElementById('c');
let G = null, lastT = 0, menuTab = 'loc', menuBg = null;
Save.load();

const h = (html) => { const d = document.createElement('div'); d.innerHTML = html.trim(); return d.firstChild; };
const fmt = (n) => Math.round(n).toLocaleString('ru-RU');
const coinsHtml = () => `<div class="coins"><i></i>${fmt(Save.d.coins)}</div>`;
const STAR = (on) => `<svg class="st${on ? ' on' : ''}" viewBox="0 0 24 24"><path d="M12 2l3 6.6 7.2.8-5.4 4.9 1.5 7.1L12 17.8 5.7 21.4l1.5-7.1L1.8 9.4 9 8.6z"/></svg>`;
const starsHtml = (n) => [0, 1, 2].map((i) => STAR(i < n)).join('');
const tap = (el, fn) => el.addEventListener('click', (e) => { Sfx.unlock(); Sfx.click(); Native.haptic('light'); fn(e); });

// ---------- previews ----------
function bikePreview(canvas, veh, rider) {
  const d = Math.min(window.devicePixelRatio || 1, 3), W = canvas.clientWidth || 180, H = canvas.clientHeight || 96;
  canvas.width = W * d; canvas.height = H * d;
  const ctx = canvas.getContext('2d'), s = H / 2.6;
  ctx.setTransform(d, 0, 0, d, 0, 0);
  ctx.fillStyle = 'rgba(0,0,0,0.18)'; ctx.beginPath(); ctx.ellipse(W / 2, H * 0.86, W * 0.32, 5, 0, 0, Math.PI * 2); ctx.fill();
  ctx.setTransform(s * d, 0, 0, -s * d, W / 2 * d, H * 0.86 * d);
  try { drawRunnerBike(ctx, { x: 0, y: 0, a: 0, rot: 0, v: 0 }, veh.cls, Save.paintOf(veh), veh.accent, rider, { lean: 0, crouch: 0.2 }, 0); } catch (e) {}
}
function locPreview(canvas, loc) {
  const d = Math.min(window.devicePixelRatio || 1, 3), W = canvas.clientWidth || 180, H = canvas.clientHeight || 96;
  canvas.width = W * d; canvas.height = H * d;
  const ctx = canvas.getContext('2d'), p = PALETTES[loc.key];
  ctx.setTransform(d, 0, 0, d, 0, 0);
  const gr = ctx.createLinearGradient(0, 0, 0, H); gr.addColorStop(0, p.sky[0]); gr.addColorStop(0.6, p.sky[1]); gr.addColorStop(1, p.sky[2]);
  ctx.fillStyle = gr; ctx.fillRect(0, 0, W, H);
  ctx.fillStyle = p.moon || p.sun; ctx.beginPath(); ctx.arc(W * 0.78, H * (p.sunY + 0.1), 11, 0, Math.PI * 2); ctx.fill();
  const hills = (col, base, amp, seed, blocky) => {
    ctx.fillStyle = col; ctx.beginPath(); ctx.moveTo(0, H);
    for (let x = 0; x <= W; x += blocky ? 14 : 6) {
      const y = H * base - amp * (blocky ? (Math.abs(Math.sin(Math.floor(x / 14) * 12.9898 + seed)) * 1.2) : (0.5 + 0.5 * Math.sin(x / 23 + seed) * Math.cos(x / 41 + seed * 2)));
      ctx.lineTo(x, y); if (blocky) ctx.lineTo(x + 14, y);
    }
    ctx.lineTo(W, H); ctx.fill();
  };
  const city = loc.key === 'night' || loc.key === 'winter' || loc.key === 'port' || loc.key === 'build';
  hills(p.far, 0.62, 26, loc.id + 1, city); hills(p.mid, 0.74, 18, loc.id + 3, city); hills(p.near, 0.84, 10, loc.id + 5, false);
  ctx.fillStyle = p.cap; ctx.fillRect(0, H * 0.86, W, 3); ctx.fillStyle = p.ground[0]; ctx.fillRect(0, H * 0.86 + 3, W, H);
  if (p.light > 0.5) { ctx.fillStyle = p.win; for (let i = 0; i < 14; i++) ctx.fillRect((i * 37) % W, H * 0.55 + ((i * 13) % 20), 3, 4); }
}

// ---------- menu ----------
function showMenu() {
  stopGame();
  const D = Save.d;
  const scr = h(`<div class="scr">
    <div class="top"><div class="title">СТАНТ РАЙОН</div>
      <div class="tabs"><button class="tab" data-t="loc">Районы</button><button class="tab" data-t="boss">Боссы</button><button class="tab" data-t="veh">Гараж</button><button class="tab" data-t="rid">Райдер</button></div>
      <button class="btn gray sm" id="snd">${D.sound ? '🔊' : '🔇'}</button>${coinsHtml()}</div>
    <div class="cards" id="cards"></div>
  </div>`);
  $ui.innerHTML = ''; $ui.appendChild(scr);
  scr.querySelectorAll('.tab').forEach((b) => { b.classList.toggle('on', b.dataset.t === menuTab); tap(b, () => { menuTab = b.dataset.t; showMenu(); }); });
  tap(scr.querySelector('#snd'), () => { D.sound = !D.sound; Save.save(); showMenu(); });
  const box = scr.querySelector('#cards');
  const draws = [];
  if (menuTab === 'loc') LOCATIONS.forEach((L, i) => {
    const lock = i >= D.unlocked, st = D.stars[L.id] || 0;
    const c = h(`<div class="card ${lock ? 'lock' : ''}">${lock ? '<div class="tag">🔒</div>' : ''}<canvas></canvas>
      <h3>${i + 1}. ${L.name}</h3><p>${L.sub}</p>
      <div class="row" style="justify-content:space-between"><span class="stars">${starsHtml(st)}</span>
      <button class="btn sm ${lock ? 'gray' : ''}">${lock ? 'Закрыто' : 'Погнали'}</button></div></div>`);
    draws.push(() => locPreview(c.querySelector('canvas'), L));
    if (!lock) tap(c.querySelector('button'), () => startGame(i, null));
    else tap(c.querySelector('button'), () => toast('Пройди предыдущий район, чтобы открыть'));
    box.appendChild(c);
  });
  if (menuTab === 'boss') BOSSES.forEach((B, i) => {
    const L = LOCATIONS[i % LOCATIONS.length], lock = (D.stars[L.id] || 0) < 1, won = D.bosses.includes(B.id), v = vehicleById(B.vehicle);
    const rider = RIDERS.find((r) => r.id === B.rider) || RIDERS[0];
    const c = h(`<div class="card ${lock ? 'lock' : ''}">${won ? '<div class="tag" style="background:#16a34a">Побеждён</div>' : lock ? '<div class="tag">🔒</div>' : ''}<canvas></canvas>
      <h3>${B.name}</h3><p>«${B.title}». ${lock ? 'Открой: пройди «' + L.name + '»' : L.name + '.'}<br>Приз: ${fmt(B.reward)} 🪙${won ? '' : ' + ' + v.name}</p>
      <button class="btn sm ${lock ? 'gray' : 'blue'}">${lock ? 'Закрыто' : 'Бросить вызов'}</button></div>`);
    draws.push(() => bikePreview(c.querySelector('canvas'), v, rider));
    if (!lock) tap(c.querySelector('button'), () => bossIntro(i));
    box.appendChild(c);
  });
  if (menuTab === 'veh') VEHICLES.filter((v) => !v.id.startsWith('boss_') || D.owned.includes(v.id)).forEach((v) => {
    const own = D.owned.includes(v.id), sel = D.vehicle === v.id;
    const bar = (lab, val, max) => `<div class="stat"><b>${lab}</b><u><i style="width:${Math.min(100, val / max * 100)}%"></i></u></div>`;
    const c = h(`<div class="card ${sel ? 'sel' : ''}"><canvas></canvas><h3>${v.name}</h3>
      ${bar('Мотор', v.engine, 120)}${bar('Скорость', v.speed, 34)}${bar('Вилли', v.lift, 1.5)}${bar('Сальто', v.spin, 1.5)}
      <button class="btn sm ${own ? (sel ? 'gray' : 'blue') : 'green'}" ${!own && D.coins < v.price ? 'disabled' : ''}>${own ? (sel ? 'Выбран' : 'Выбрать') : fmt(v.price) + ' 🪙'}</button></div>`);
    draws.push(() => bikePreview(c.querySelector('canvas'), v, RIDERS.find((r) => r.id === D.rider)));
    tap(c.querySelector('button'), () => {
      if (!own) { if (D.coins < v.price) return; D.coins -= v.price; D.owned.push(v.id); Sfx.win(); }
      D.vehicle = v.id; Save.save(); showMenu();
    });
    box.appendChild(c);
  });
  if (menuTab === 'rid') RIDERS.forEach((r) => {
    const own = D.ownedRiders.includes(r.id), sel = D.rider === r.id;
    const c = h(`<div class="card ${sel ? 'sel' : ''}"><canvas></canvas><h3>${r.name}</h3><p></p>
      <button class="btn sm ${own ? (sel ? 'gray' : 'blue') : 'green'}" ${!own && D.coins < r.price ? 'disabled' : ''}>${own ? (sel ? 'Выбран' : 'Выбрать') : fmt(r.price) + ' 🪙'}</button></div>`);
    draws.push(() => bikePreview(c.querySelector('canvas'), vehicleById(D.vehicle), r));
    tap(c.querySelector('button'), () => {
      if (!own) { if (D.coins < r.price) return; D.coins -= r.price; D.ownedRiders.push(r.id); Sfx.win(); }
      D.rider = r.id; Save.save(); showMenu();
    });
    box.appendChild(c);
  });
  requestAnimationFrame(() => draws.forEach((f) => f()));
}

function toast(msg) {
  const t = h(`<div class="hint">${msg}</div>`); $ui.appendChild(t);
  setTimeout(() => { t.style.opacity = 0; setTimeout(() => t.remove(), 600); }, 1800);
}

function bossIntro(i) {
  const B = BOSSES[i], L = LOCATIONS[i % LOCATIONS.length];
  const scr = h(`<div class="scr dim"><div class="panel"><h2>${B.name}</h2><div style="opacity:.8;margin-bottom:8px">«${B.title}» · ${L.name}</div>
    <p style="font-size:18px;font-style:italic">«${B.line}»</p><p>Обгони босса до финиша. Приз: <b style="color:#ffd23f">${fmt(B.reward)} 🪙</b> и его транспорт.</p>
    <div class="row" style="justify-content:center"><button class="btn gray" id="b">Назад</button><button class="btn" id="go">В гонку!</button></div></div></div>`);
  $ui.innerHTML = ''; $ui.appendChild(scr);
  tap(scr.querySelector('#b'), showMenu); tap(scr.querySelector('#go'), () => startGame(L.id, i));
}

// ---------- game ----------
const ICON = {
  back: '<svg viewBox="0 0 24 24"><path d="M12 4a8 8 0 1 0 8 8h-2.5A5.5 5.5 0 1 1 12 6.5V10l5-5-5-5z" transform="scale(-1,1) translate(-24,0)"/></svg>',
  fwd: '<svg viewBox="0 0 24 24"><path d="M12 4a8 8 0 1 0 8 8h-2.5A5.5 5.5 0 1 1 12 6.5V10l5-5-5-5z"/></svg>',
  gas: '<svg viewBox="0 0 24 24"><path d="M5 4l14 8-14 8z"/></svg>',
  brk: '<svg viewBox="0 0 24 24"><rect x="5" y="5" width="14" height="14" rx="2"/></svg>',
};
let curLoc = 0, curBoss = null;
function startGame(li, boss) {
  curLoc = li; curBoss = boss;
  $ui.innerHTML = '';
  const ctl = h(`<div id="ctl">
    <div class="pad l"><div class="k brk" data-k="brake">${ICON.brk}ТОРМОЗ</div><div class="k" data-k="back">${ICON.back}НАЗАД</div></div>
    <div class="pad r"><div class="k" data-k="fwd">${ICON.fwd}ВПЕРЁД</div><div class="k gas" data-k="gas">${ICON.gas}ГАЗ</div></div>
    <button id="pause">II</button></div>`);
  $ui.appendChild(ctl);
  G = new Game(cv, { loc: LOCATIONS[li], boss, onEnd: (r) => setTimeout(() => showResult(r), 900), onEvent: (k) => { if (k === 'crash') Sfx.crash(); } });
  window.G = G; Sfx.reset();
  bindControls(ctl);
  tap(ctl.querySelector('#pause'), showPause);
  if ((Save.d.tutorial | 0) < 2) {
    const t = h(`<div class="hint">Справа <b>ГАЗ</b>, слева <b>ТОРМОЗ</b>. <b>НАЗАД</b>/<b>ВПЕРЁД</b> наклоняют байк и крутят сальто.<br>В прыжке <b>газ задирает нос</b> — отпусти его и выровняй байк под склон, иначе разобьёшься. Звёзды — за чистый заезд и сальто.</div>`);
    ctl.appendChild(t); setTimeout(() => { t.style.opacity = 0; setTimeout(() => t.remove(), 600); }, 8000);
    Save.d.tutorial = 2; Save.save();
  }
  lastT = performance.now();
}
function stopGame() { if (G) { G.over = true; G = null; window.G = null; } Sfx.update(null); }

function bindControls(root) {
  const keys = [...root.querySelectorAll('.k')];
  const active = new Map(); // touch id -> key name
  const setFrom = () => {
    if (!G) return;
    const on = new Set(active.values());
    for (const k of ['gas', 'brake', 'back', 'fwd']) G.input[k] = on.has(k);
    keys.forEach((el) => el.classList.toggle('on', on.has(el.dataset.k)));
  };
  const hit = (x, y) => {
    let best = null, bd = 1e9;
    for (const el of keys) {
      const r = el.getBoundingClientRect(), cx = r.left + r.width / 2, cy = r.top + r.height / 2, dd = Math.hypot(x - cx, y - cy);
      if (dd < r.width * 0.75 && dd < bd) { bd = dd; best = el.dataset.k; }
    }
    return best;
  };
  const onT = (e) => {
    e.preventDefault(); Sfx.unlock();
    for (const t of e.changedTouches) {
      if (e.type === 'touchend' || e.type === 'touchcancel') active.delete(t.identifier);
      else {
        const k = hit(t.clientX, t.clientY);
        const prev = active.get(t.identifier);
        if (k) { if (k !== prev) Native.haptic('light'); active.set(t.identifier, k); } else active.delete(t.identifier);
      }
    }
    setFrom();
  };
  for (const ev of ['touchstart', 'touchmove', 'touchend', 'touchcancel']) root.querySelectorAll('.pad').forEach((p) => p.addEventListener(ev, onT, { passive: false }));
  // mouse fallback for desktop testing
  keys.forEach((el) => {
    el.addEventListener('mousedown', () => { Sfx.unlock(); active.set('m' + el.dataset.k, el.dataset.k); setFrom(); });
    el.addEventListener('mouseup', () => { active.delete('m' + el.dataset.k); setFrom(); });
    el.addEventListener('mouseleave', () => { active.delete('m' + el.dataset.k); setFrom(); });
  });
}
const KEYMAP = { ArrowRight: 'gas', KeyD: 'gas', ArrowLeft: 'brake', KeyA: 'brake', ArrowUp: 'back', KeyW: 'back', ArrowDown: 'fwd', KeyS: 'fwd' };
addEventListener('keydown', (e) => { if (G && KEYMAP[e.code]) G.input[KEYMAP[e.code]] = true; if (e.code === 'Escape' && G && !G.over) showPause(); });
addEventListener('keyup', (e) => { if (G && KEYMAP[e.code]) G.input[KEYMAP[e.code]] = false; });

function showPause() {
  if (!G || G.over) return;
  G.paused = true; for (const k in G.input) G.input[k] = false;
  const p = h(`<div class="scr dim" id="pp"><div class="panel"><h2>Пауза</h2><p style="opacity:.8">${LOCATIONS[curLoc].name}</p>
    <div class="row" style="justify-content:center;flex-wrap:wrap"><button class="btn gray" id="m">В меню</button><button class="btn blue" id="r">Заново</button><button class="btn green" id="c">Продолжить</button></div>
    <div style="margin-top:14px"><button class="btn gray sm" id="s">Звук: ${Save.d.sound ? 'вкл' : 'выкл'}</button></div></div></div>`);
  $ui.appendChild(p);
  tap(p.querySelector('#c'), () => { p.remove(); G.paused = false; lastT = performance.now(); });
  tap(p.querySelector('#r'), () => startGame(curLoc, curBoss));
  tap(p.querySelector('#m'), showMenu);
  tap(p.querySelector('#s'), (e) => { Save.d.sound = !Save.d.sound; Save.save(); e.target.textContent = 'Звук: ' + (Save.d.sound ? 'вкл' : 'выкл'); });
}
document.addEventListener('visibilitychange', () => { if (document.hidden) showPause(); });

function showResult(r) {
  if (!G) return;
  const D = Save.d, L = r.loc, total = G.L.coins.length || 1;
  let stars = 0;
  // stars are earned by riding well, not just by reaching the finish
  const needTricks = 3 + L.id;
  const goals = [['Доехать до финиша', r.ok], ['Ни одного падения', r.ok && r.crashes === 0], [`Трюков в воздухе: ${r.airTricks}/${needTricks}`, r.ok && r.airTricks >= needTricks]];
  if (r.ok) stars = goals.filter((g) => g[1]).length;
  const prevStars = D.stars[L.id] || 0, newBest = r.score > (D.best[L.id] || 0);
  D.coins += r.coins; D.stars[L.id] = Math.max(prevStars, stars);
  if (newBest) D.best[L.id] = r.score;
  let unlockMsg = '';
  if (r.ok && L.id + 2 > D.unlocked && L.id + 1 < LOCATIONS.length) { D.unlocked = L.id + 2; unlockMsg = `Открыт район «${LOCATIONS[L.id + 1].name}»!`; }
  let bossMsg = '';
  if (r.boss) {
    const B = BOSSES[r.boss.id];
    if (r.boss.won && r.ok) {
      if (!D.bosses.includes(B.id)) { D.bosses.push(B.id); if (!D.owned.includes(B.vehicle)) D.owned.push(B.vehicle); bossMsg = `Босс побеждён! Твой трофей: ${vehicleById(B.vehicle).name}`; }
      else bossMsg = 'Босс снова повержен!';
    } else bossMsg = `${B.name} оказался быстрее…`;
  }
  D.stats.runs++; D.stats.flips += r.flips; D.stats.escapes += r.escapes;
  Save.save();
  if (r.ok) { Sfx.win(); Native.haptic('success'); } else Native.haptic('error');
  const p = h(`<div class="scr dim"><div class="panel">
    <h2>${r.ok ? (r.boss && !r.boss.won ? 'Финиш' : 'Финиш!') : 'Заезд окончен'}</h2>
    <div class="stars" style="font-size:34px">${starsHtml(stars)}</div>
    <div class="big">+${fmt(r.coins)} 🪙</div>
    <div style="display:flex;flex-wrap:wrap;justify-content:center;gap:6px;margin:2px 0 6px;font-size:13px">${goals.map((g) => `<span style="padding:3px 9px;border-radius:10px;border:1px solid ${g[1] ? '#3ee08a' : 'rgba(255,255,255,.2)'};color:${g[1] ? '#3ee08a' : '#9aa3b2'}"><i style="display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:5px;background:${g[1] ? '#3ee08a' : 'transparent'};border:1px solid currentColor"></i>${g[0]}</span>`).join('')}</div>
    ${bossMsg ? `<p style="font-family:'Russo One';color:${r.boss.won ? '#3ee08a' : '#ff8a6b'}">${bossMsg}</p>` : ''}
    ${unlockMsg ? `<p style="font-family:'Russo One';color:#ffd23f">${unlockMsg}</p>` : ''}
    <div class="grid2">
      <div>Очки <b>${fmt(r.score)}${newBest ? ' 🏆' : ''}</b></div><div>Сальто <b>${r.flips}</b></div>
      <div>Монеты <b>${r.coinCount}/${total}</b></div><div>Лучшее вилли <b>${r.wheelie.toFixed(1)} с</b></div>
      <div>Макс. комбо <b>x${r.maxCombo}</b></div><div>Ушёл от полиции <b>${r.escapes}</b></div>
      <div>Падения <b>${r.crashes}</b></div><div>Штрафы <b>${fmt(r.fines)}</b></div>
    </div>
    <div class="row" style="justify-content:center;flex-wrap:wrap"><button class="btn gray" id="m">В меню</button><button class="btn blue" id="r">Ещё раз</button>
    ${r.ok && L.id + 1 < LOCATIONS.length && !r.boss ? '<button class="btn green" id="n">Дальше</button>' : ''}</div></div></div>`);
  $ui.querySelectorAll('#ctl .pad,#pause').forEach((e) => e.style.display = 'none');
  $ui.appendChild(p);
  tap(p.querySelector('#m'), showMenu);
  tap(p.querySelector('#r'), () => startGame(curLoc, curBoss));
  const n = p.querySelector('#n'); if (n) tap(n, () => startGame(L.id + 1, null));
}

// ---------- loop ----------
function loop(now) {
  const dt = Math.min(0.1, (now - lastT) / 1000); lastT = now;
  if (G) { try { G.frame(dt); } catch (e) { console.error(e); } }
  Sfx.update(G);
  requestAnimationFrame(loop);
}
addEventListener('resize', () => { if (G) G.resize(); });
document.addEventListener('gesturestart', (e) => e.preventDefault());
document.fonts && document.fonts.load('20px "Russo One"');
showMenu();
requestAnimationFrame((t) => { lastT = t; loop(t); });
