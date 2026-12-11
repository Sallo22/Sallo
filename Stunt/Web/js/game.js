'use strict';
// One run on a location: physics, controls, tricks, scoring, camera and rendering.

const FIXED = 1 / 120;
const KMH = 3.6;
const COMBO_TIME = 2.5;
const FLIP_PTS = 1000;

class Game {
  constructor(canvas, opts) {
    this.cv = canvas; this.ctx = canvas.getContext('2d');
    this.opts = opts; // { loc, boss, onEnd(res), onEvent(kind, data) }
    this.loc = opts.loc;
    this.L = buildLevel(this.loc);
    this.sc = makeScenery(this.L);
    this.pal = PALETTES[this.loc.key];
    this.world = createWorld(this.L);
    this.veh = vehicleById(Save.d.vehicle);
    this.rider = RIDERS.find((r) => r.id === Save.d.rider) || RIDERS[0];
    this.mods = {}; for (const u of UPGRADES) this.mods[u.id] = Save.up(this.veh.id, u.id);
    this.input = { gas: false, brake: false, back: false, fwd: false };
    this.prevGas = false; this.prevBrake = false;
    this.t = 0; this.acc = 0; this.over = false; this.paused = false;
    this.score = 0; this.coins = 0; this.flips = 0; this.bestFlip = 0; this.maxCombo = 0; this.crashes = 0;
    this.tricksDone = new Set(); this.bestWheelie = 0; this.escapes = 0; this.maxEscapeStars = 0;
    this.combo = { bank: 0, mult: 0, timer: 0, names: [] };
    this.popups = []; this.shake = 0; this.flash = 0; this.slowmo = 0;
    this.checkpoint = { x: 8, y: this.L.heightAt(8) };
    this.coinsLeft = this.L.coins.map((c) => Object.assign({ got: false }, c));
    this.particles = [];
    this.spawnBike(this.checkpoint.x, 0);
    const p = this.bike.pos;
    this.cam = { x: p.x, y: p.y + 1.2, z: 40, ref: this.L.heightAt(0), vx: 0, gy: 0 };
    this.police = new Police(this);
    this.rival = opts.boss != null ? new Rival(this, BOSSES[opts.boss]) : null;
    this.world.on('pre-solve', (c) => this.preSolve(c));
    this.resize();
  }

  // ---------- setup ----------
  spawnBike(x, v0) {
    if (this.bike) this.bike.destroy();
    if (this.rag) { this.rag.destroy(); this.rag = null; }
    const y = this.L.heightAt(x);
    this.bike = new Bike(this.world, this.veh, { x, y }, this.mods);
    for (const b of this.bike.parts) b.setLinearVelocity(V2(v0, 0));
    this.st = { lean: 0, crouch: 0, trick: null, tb: 0, wave: 0 };
    this.air = { on: false, time: 0, rot: 0, lastA: this.bike.angle, startY: y, tricks: [], fam: { A: 0, B: 0 }, hold: 0, scored: false };
    this.ground = { t: 0, rear: true, front: true };
    this.wheelie = { d: 0, x: 0, t: 0 }; this.stoppie = { d: 0, x: 0 };
    this.crashed = false; this.crashT = 0;
    this.rotR = 0; this.rotF = 0;
  }
  resize() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2); // 3x Retina canvas is too heavy for 60 fps
    const W = this.cv.clientWidth || window.innerWidth, H = this.cv.clientHeight || window.innerHeight;
    this.cv.width = Math.round(W * dpr); this.cv.height = Math.round(H * dpr);
    this.W = W; this.H = H; this.dpr = dpr;
  }

  preSolve(contact) {
    const fa = contact.getFixtureA(), fb = contact.getFixtureB();
    const ua = fa.getUserData(), ub = fb.getUserData();
    const w = ua && ua.part === 'wheel' ? ua : ub && ub.part === 'wheel' ? ub : null;
    if (!w || !this.bike) return;
    const s = SURF[this.L.surfAt(this.bike.pos.x)] || SURF.asphalt;
    let g = s.grip;
    if (this.veh.id === 'boss_pchelka' || this.veh.cls === 'quad') g = Math.max(g, 0.7); // studs / 4 wheels
    contact.setFriction(clamp(1.15 * this.bike.grip * (0.35 + 0.65 * g), 0.15, 1.6));
  }

  // ---------- main step ----------
  frame(dtReal) {
    if (this.paused || this.over) { this.render(0); return; }
    dtReal = Math.min(dtReal, 0.05);
    const scale = this.slowmo > 0 ? 0.45 : 1;
    this.slowmo = Math.max(0, this.slowmo - dtReal);
    this.acc += dtReal * scale;
    while (this.acc >= FIXED) { this.step(FIXED); this.acc -= FIXED; }
    this.update(dtReal * scale);
    this.render(dtReal);
  }

  step(dt) {
    const b = this.bike, I = this.input;
    if (!this.crashed) this.control(dt);
    else { b.rj.setMaxMotorTorque(0); b.fj.setMaxMotorTorque(0); }
    // surface drag
    if (!this.crashed && (this.ground.rear || this.ground.front)) {
      const s = SURF[this.L.surfAt(b.pos.x)] || SURF.asphalt;
      if (s.drag > 0) {
        const d = s.drag / (this.veh.cls === 'quad' || this.veh.id === 'boss_dachnik' ? 2.2 : 1);
        const v = b.vel; b.chassis.applyForceToCenter(V2(-v.x * d * b.chassis.getMass() * 0.9, 0), true);
      }
    }
    this.world.step(dt, 8, 3);
    this.t += dt;
  }

  control(dt) {
    const b = this.bike, I = this.input, ch = b.chassis;
    const rearG = b.touching(b.rear), frontG = b.touching(b.front);
    const onGround = rearG || frontG;
    if (onGround) this.offT = 0;
    this.ground.rear = rearG; this.ground.front = frontG;
    const ang = wrapAngle(b.angle), w = ch.getAngularVelocity();
    const mR = b.rear.getMass(), mF = b.front.getMass();
    const Ieff = ch.getInertia() + (mR + mF) * (b.g.wb * 0.5) ** 2;
    const lean = (I.back ? 1 : 0) - (I.fwd ? 1 : 0);
    this.st.lean = damp(this.st.lean, -lean, 14, dt);
    const r = b.radius, vx = b.vel.x;
    const surf = SURF[this.L.surfAt(b.pos.x)] || SURF.asphalt;
    const boost = this.boostT > 0 ? 1.5 : 1;
    // ----- motor -----
    if (this.air.on) {
      b.rj.setMaxMotorTorque(0); b.fj.setMaxMotorTorque(0);
    } else if (I.gas) {
      const top = b.top * boost;
      b.rj.setMotorSpeed(-top / r);
      b.rj.setMaxMotorTorque(b.engine * 2.3 * b.g.r / 0.34 * (I.brake ? 0 : 1) * boost);
      b.fj.setMaxMotorTorque(this.veh.cls === 'quad' ? b.engine * 0.8 : 0.4);
      b.fj.setMotorSpeed(0);
      if (this.veh.cls === 'quad') b.fj.setMotorSpeed(-top / r);
    } else if (I.brake) {
      if (vx > 1.2) {
        const k = b.engine * 3.2 * surf.brake * b.grip;
        b.rj.setMotorSpeed(0); b.rj.setMaxMotorTorque(k);
        b.fj.setMotorSpeed(0); b.fj.setMaxMotorTorque(k * 0.9);
      } else {
        b.rj.setMotorSpeed(4.5 / r); b.rj.setMaxMotorTorque(b.engine * 1.1); b.fj.setMaxMotorTorque(0.4);
      }
    } else {
      b.rj.setMotorSpeed(0); b.rj.setMaxMotorTorque(1.2); b.fj.setMotorSpeed(0); b.fj.setMaxMotorTorque(0.4);
    }
    // ----- balance -----
    if (!this.air.on) {
      const wheelie = rearG && !frontG;
      if (lean > 0) {
        if (wheelie || ang > 0.12) {
          // assist: hold a comfortable balance point instead of looping out
          const target = 0.5 + 0.12 * this.veh.lift + (I.gas ? 0.05 : 0);
          ch.applyTorque(Ieff * (70 * (target - ang) - 14 * w), true);
        } else {
          ch.applyTorque(Ieff * 26 * this.veh.lift * (I.gas ? 1.15 : 0.8), true);
        }
      } else if (lean < 0) {
        if (frontG && !rearG) ch.applyTorque(Ieff * (30 * (-0.42 - ang) - 7 * w), true); // stoppie
        else ch.applyTorque(-Ieff * 20, true);
      } else if (wheelie && ang > 0.05) {
        // no input: let the front come down smoothly instead of slamming / flipping
        ch.applyTorque(Ieff * (10 * (0.0 - ang) - 4 * w), true);
      }
      // anti-loop guard: a held wheelie never tips over backwards
      this.wlT = wheelie ? (this.wlT || 0) + dt : 0;
      if (this.wlT > 0.35) {
        const px = b.pos.x, gs = clamp(Math.atan2(this.L.heightAt(px + 1.5) - this.L.heightAt(px - 1.5), 3), -0.6, 0.6);
        const rel = ang - gs, lim = lean > 0 ? 1.0 : 0.85;
        if (rel > lim && w > -1) ch.applyTorque(Ieff * clamp(40 * (lim - rel) - 10 * w, -30, 0), true);
      }
      // gas wheelie tendency for powerful bikes
      if (I.gas && rearG && lean >= 0 && Math.abs(vx) < 9) ch.applyTorque(Ieff * 3.5 * (this.veh.lift - 0.7), true);
    } else {
      // air: lean drives rotation speed, ramping in after takeoff so a held
      // wheelie doesn't instantly snap into a flip
      this.offT = (this.offT || 0) + dt;
      const ramp = clamp(0.3 + this.offT / 0.3, 0, 1);
      const spin = 5.2 * b.spin * ramp;
      let wt = lean * spin;
      // no input: the bike keeps the spin it left the ramp with, so the rider
      // has to level it for the landing themselves
      if (lean === 0) wt = w * 0.985;
      // a spinning rear wheel kicks the nose up: holding gas through a jump
      // loops you out, so the rider has to let go or push forward
      if (I.gas && !this.air.cur && this.offT > 0.12) wt += lean === 0 ? 7 * dt : 1.8;
      ch.setAngularVelocity(lean === 0 ? wt : damp(w, wt, 7, dt));
    }
    // ramp assist: full gas on the run-up carries you to the landing;
    // what happens in the air is up to the rider
    if (I.gas && onGround) {
      for (const j of this.L.jumps) {
        if (b.pos.x < j.lip - 2.5 || b.pos.x > j.lip) continue;
        const need = this.needSpeed(j) * 1.06, v = ch.getLinearVelocity(), sp = Math.hypot(v.x, v.y);
        if (need > 0 && sp > 3 && sp < need) {
          const k = Math.min(need / sp, 1 + 6 * dt);
          for (const bd of [ch, b.rear, b.front]) { const u = bd.getLinearVelocity(); bd.setLinearVelocity(V2(u.x * k, u.y * k)); }
        }
        break;
      }
    }
    // wind
    if (this.loc.wind > 0.5 && this.air.on) ch.applyForceToCenter(V2(-this.loc.wind * 18 * (0.6 + 0.4 * Math.sin(this.t * 0.7)), 0), true);
  }

  // ---------- per-frame logic ----------
  update(dt) {
    const b = this.bike, I = this.input;
    this.boostT = Math.max(0, (this.boostT || 0) - dt);
    if (this.crashed) {
      this.crashT += dt;
      if (this.crashT > 1.7) this.respawn();
    } else {
      this.trackAir(dt);
      this.checkCrash();
      this.trackGroundTricks(dt);
      this.pickups();
    }
    // combo timeout
    const c = this.combo;
    if (c.mult > 0) {
      const live = this.air.on || this.wheelie.d > 0.5 || this.stoppie.d > 0.5;
      if (!live) c.timer -= dt;
      if (c.timer <= 0) this.bankCombo();
    }
    this.police.update(dt);
    if (this.rival) this.rival.update(dt);
    // finish
    if (!this.crashed && b.pos.x >= this.L.finish && !this.over) this.finish(true);
    // fx
    for (const p of this.popups) p.t += dt;
    this.popups = this.popups.filter((p) => p.t < p.life);
    for (const p of this.particles) { p.t += dt; p.x += p.vx * dt; p.y += p.vy * dt; p.vy -= 9 * dt; }
    this.particles = this.particles.filter((p) => p.t < p.life);
    this.shake = Math.max(0, this.shake - dt * 3);
    this.flash = Math.max(0, this.flash - dt * 2.5);
    for (const cm of this.L.cams) if (cm.flash > 0) cm.flash = Math.max(0, cm.flash - dt * 2);
    // dust from rear wheel
    if (!this.crashed && this.ground.rear && I.gas && Math.random() < 0.6) {
      const rp = b.rear.getPosition(), s = this.L.surfAt(rp.x);
      const col = s === 'snow' || s === 'ice' ? '#f1f5f9' : s === 'mud' ? '#5b4630' : s === 'puddle' ? '#9ec5e8' : s === 'sand' ? '#e3c58f' : '#b8b2a7';
      this.particles.push({ x: rp.x - 0.3, y: rp.y - b.radius + 0.1, vx: -2 - Math.random() * 2 + b.vel.x * 0.3, vy: 1 + Math.random() * 2, t: 0, life: 0.6, r: 0.12 + Math.random() * 0.12, col });
    }
    // gas edge for trick buttons
    this.prevGas = I.gas; this.prevBrake = I.brake;
  }

  trackAir(dt) {
    const b = this.bike, I = this.input, A = this.air;
    const onGround = this.ground.rear || this.ground.front;
    if (onGround) this.ground.t = 0; else this.ground.t += dt;
    const ang = b.angle;
    if (!A.on && this.ground.t > 0.12) {
      A.on = true; A.time = this.ground.t; A.rot = 0; A.lastA = ang; A.startY = b.pos.y; A.tricks = []; A.fam = { A: 0, B: 0 }; A.peak = b.pos.y; A.cur = null;
      this.st.trick = null; this.st.tb = 0;
      // ending a wheelie by jumping keeps it in the combo
      this.endWheelie(); this.endStoppie();
    }
    if (A.on) {
      A.time += dt; A.peak = Math.max(A.peak, b.pos.y);
      A.rot += wrapAngle(ang - A.lastA); A.lastA = ang;
      // trick buttons: a fresh press while airborne starts the next trick of that family
      const pressA = I.gas && !this.prevGas, pressB = I.brake && !this.prevBrake;
      if (pressA || pressB) {
        const fam = pressA ? 'A' : 'B', list = AIR_TRICKS[fam], tr = list[A.fam[fam] % list.length];
        A.fam[fam]++;
        this.st.trick = tr.id; this.st.tb = 0; A.hold = 0; A.cur = tr; A.curFam = fam; A.scored = false;
        Native.haptic('light');
      }
      const held = A.cur && (A.curFam === 'A' ? I.gas : I.brake);
      if (A.cur && held) {
        this.st.tb = Math.min(1, this.st.tb + dt * 9);
        if (this.st.tb >= 1) A.hold += dt;
        if (!A.scored && A.hold > 0.08) {
          A.scored = true; A.tricks.push(A.cur.id);
          this.airTricks = (this.airTricks || 0) + 1;
          this.addTrick(A.cur.name, A.cur.pts); this.tricksDone.add(A.cur.id);
        }
        if (A.scored && A.hold > 0.6) { this.combo.bank += Math.round(A.cur.pts * dt * 0.8); }
      } else {
        this.st.tb = Math.max(0, this.st.tb - dt * 10);
        if (this.st.tb === 0) this.st.trick = null;
      }
      this.st.wave += dt * 14;
      if (onGround && this.ground.t === 0) this.land();
    }
  }

  land() {
    const b = this.bike, A = this.air;
    A.on = false;
    const ang = wrapAngle(b.angle), x = b.pos.x;
    const slope = Math.atan2(this.L.heightAt(x + 0.8) - this.L.heightAt(x - 0.8), 1.6);
    const rel = Math.abs(wrapAngle(ang - slope));
    if (this.st.tb > 0.85) { this.crash('Не успел вернуться в седло!'); return; }
    // landing must match the slope: nose-down or way past vertical means a crash
    // judge against the flattest-fitting side so a deck edge or pit wall doesn't count as the slope
    const hA = this.L.heightAt(x - 1.2), hB = this.L.heightAt(x), hC = this.L.heightAt(x + 1.2);
    let relS = 9;
    for (const sl of [Math.atan2(hC - hA, 2.4), Math.atan2(hB - hA, 1.2), Math.atan2(hC - hB, 1.2)]) {
      const r = wrapAngle(ang - sl); if (Math.abs(r) < Math.abs(relS)) relS = r;
    }
    if (A.time > 0.55 && (relS < -0.6 || relS > 0.8)) { this.crash('Жёсткая посадка!'); return; }
    this.st.trick = null; this.st.tb = 0;
    const turns = Math.round(Math.abs(A.rot) / TAU - 0.12 + 0.12);
    const full = Math.floor((Math.abs(A.rot) + 0.9) / TAU);
    if (full > 0) {
      const back = A.rot > 0;
      const name = (full === 1 ? '' : full === 2 ? 'Двойное ' : full === 3 ? 'Тройное ' : full + '× ') + (back ? 'сальто назад' : 'сальто вперёд');
      this.addTrick(name[0].toUpperCase() + name.slice(1), FLIP_PTS * full * full * (back ? 1 : 1.3));
      this.flips += full; this.bestFlip = Math.max(this.bestFlip, full);
      Save.d.stats.flips = (Save.d.stats.flips || 0) + full;
    }
    void turns;
    const airH = A.peak - Math.min(A.startY, b.pos.y);
    if (A.time > 1.1) this.addTrick(A.time > 2 ? 'Мега-полёт' : 'Большой полёт', Math.round(A.time * 250 + airH * 60));
    if (A.time > 0.5) {
      if (rel < 0.18) { this.addTrick('Идеальная посадка', 400); Native.haptic('success'); }
      else if (rel < 0.4) this.addTrick('Чистая посадка', 150);
    }
    // jumped over a vehicle?
    for (const s of this.L.solids) {
      if ((s.kind === 'car' || s.kind === 'cop' || s.kind === 'bus') && !s.jumped && x > s.x + s.w && x < s.x + s.w + 25 && A.time > 0.5) {
        s.jumped = true;
        this.addTrick(s.kind === 'bus' ? 'Над автобусом!' : s.kind === 'cop' ? 'Над ДПС!' : 'Над машиной', s.kind === 'bus' ? 1200 : s.kind === 'cop' ? 900 : 500);
        if (s.kind === 'cop') this.police.addHeat(1, 'Прыжок над ДПС');
      }
    }
    if (A.time > 0.9) { this.shake = Math.min(1, A.time * 0.25); Native.haptic('medium'); this.dustBurst(); }
  }

  dustBurst() {
    const b = this.bike;
    for (let i = 0; i < 14; i++) this.particles.push({ x: b.pos.x + (Math.random() - 0.5) * 1.4, y: b.pos.y - 0.3, vx: (Math.random() - 0.5) * 6, vy: Math.random() * 3, t: 0, life: 0.7, r: 0.15 + Math.random() * 0.15, col: '#cfc6b8' });
  }

  trackGroundTricks(dt) {
    const b = this.bike, ang = wrapAngle(b.angle), x = b.pos.x;
    const wh = !this.air.on && this.ground.rear && !this.ground.front && ang > 0.15;
    if (wh) {
      if (!this.wheelie.on) { this.wheelie.on = true; this.wheelie.x = x; }
      this.wheelie.d = Math.max(0, x - this.wheelie.x);
      this.wheelie.t += dt;
    } else if (this.wheelie.on) this.endWheelie();
    const sp = !this.air.on && this.ground.front && !this.ground.rear && ang < -0.15 && b.vel.x > 2;
    if (sp) {
      if (this.stoppie.d === 0) this.stoppie.x = x;
      this.stoppie.d = Math.max(0.01, x - this.stoppie.x);
    } else if (this.stoppie.d > 0) this.endStoppie();
  }
  endWheelie() {
    const d = this.wheelie.d;
    this.wheelie.d = 0; this.wheelie.t = 0; this.wheelie.on = false;
    if (d >= 4) {
      this.addTrick(`Вилли ${Math.round(d)} м`, Math.round(d * 30));
      this.bestWheelie = Math.max(this.bestWheelie, d);
    }
  }
  endStoppie() {
    const d = this.stoppie.d; this.stoppie.d = 0;
    if (d >= 2) this.addTrick(`Стоппи ${Math.round(d)} м`, Math.round(d * 60));
  }

  addTrick(name, pts) {
    const c = this.combo;
    c.bank += Math.round(pts); c.mult += 1; c.timer = COMBO_TIME; c.names.push(name);
    this.maxCombo = Math.max(this.maxCombo, c.mult);
    this.popups.push({ text: name, pts: Math.round(pts), t: 0, life: 1.6, big: pts >= 1000 });
    if (pts >= 1000) this.slowmo = Math.max(this.slowmo, 0.12);
    this.police.onTrick(pts);
  }
  bankCombo() {
    const c = this.combo;
    if (c.mult > 0) {
      const total = c.bank * c.mult;
      this.score += total;
      if (c.mult >= 2) this.popups.push({ text: `КОМБО ×${c.mult}`, pts: total, t: 0, life: 1.8, combo: true });
      // tricks pay coins too: easy money for good riding
      this.coins += Math.round(total / 120);
    }
    c.bank = 0; c.mult = 0; c.timer = 0; c.names = [];
  }

  checkCrash() {
    const b = this.bike;
    const hit = b.sensorHits();
    if (hit) { this.crash(hit === 'head' ? 'Шлем спас!' : 'Упал!'); return; }
    const ang = Math.abs(wrapAngle(b.angle));
    if (ang > 2.2 && (this.ground.rear || this.ground.front || b.touching(b.chassis))) { this.crash('Перевернулся!'); return; }
    if (b.touching(b.chassis) && ang > 1.25) { this.crash('Упал!'); return; }
    for (const p of this.L.pits) if (b.pos.x > p.x0 && b.pos.x < p.x1 && b.pos.y < p.top - 1.5) { this.crash('Не допрыгнул!'); return; }
    if (b.pos.y < this.L.heightAt(b.pos.x) - 8) this.crash('Улетел!');
  }

  crash(msg) {
    if (this.crashed || this.over) return;
    const b = this.bike;
    this.crashed = true; this.crashT = 0; this.crashes++;
    this.combo.bank = 0; this.combo.mult = 0; this.combo.names = []; this.combo.timer = 0;
    this.wheelie.d = 0; this.stoppie.d = 0;
    const lp = riderPose(b, this.st), wp = poseToWorld(lp, b.pos.x, b.pos.y, b.angle);
    this.rag = new Ragdoll(this.world, wp, b.vel, b.chassis.getAngularVelocity());
    this.ragExtra = lp;
    // the rider leaves the bike: remove the rider sensors' effect by stopping motors
    b.rj.setMaxMotorTorque(0); b.fj.setMaxMotorTorque(0);
    this.popups.push({ text: msg, t: 0, life: 1.6, bad: true });
    if (msg === 'Жёсткая посадка!' && (this.hardTips = (this.hardTips || 0) + 1) <= 2)
      this.popups.push({ text: 'В прыжке отпусти газ и выровняй байк под склон', t: 0, life: 2.6, bad: true });
    this.shake = 1; this.flash = 0.6;
    Native.haptic('error');
    this.opts.onEvent && this.opts.onEvent('crash');
  }

  // Take-off speed that carries the bike from a lip to its landing (ballistic, g = 22).
  needSpeed(j) {
    if (!j.clear) return 0;
    const a = j.deg * Math.PI / 180, D = j.clear.x - j.lip, dy = j.clear.y - j.y;
    const den = 2 * Math.cos(a) ** 2 * (D * Math.tan(a) - dy);
    return den > 0 ? Math.sqrt(22 * D * D / den) : 0;
  }
  respawn() {
    const cp = this.checkpoint;
    const j = this.L.jumps.find(j => j.lip > cp.x && j.lip < cp.x + 45);
    this.spawnBike(cp.x, Math.max(9, j ? Math.min(this.needSpeed(j) * 0.9, 20) : 9));
    this.police.onRespawn();
    if (this.rival) this.rival.onRespawn();
  }

  pickups() {
    const b = this.bike, p = b.pos;
    for (const c of this.coinsLeft) {
      if (c.got || Math.abs(c.x - p.x) > 1.4) continue;
      if (Math.hypot(c.x - p.x, c.y - (p.y + 0.8)) < 1.25) {
        c.got = true; this.coins += 5; this.coinCount = (this.coinCount || 0) + 1;
        this.particles.push({ x: c.x, y: c.y, vx: 0, vy: 4, t: 0, life: 0.4, r: 0.3, col: '#ffd23f', ring: true });
      }
    }
    for (const cp of this.L.checkpoints) {
      if (!cp.hit && p.x > cp.x) {
        cp.hit = true; this.checkpoint = { x: cp.x + 1, y: cp.y };
        this.popups.push({ text: 'Чекпоинт', t: 0, life: 1.2, good: true });
        Native.haptic('light');
      }
    }
    for (const bo of this.L.boosts) {
      if (!bo.used && Math.abs(p.x - bo.x) < 1 && !this.air.on) {
        bo.used = true; this.boostT = 2.2;
        for (const body of b.parts) body.setLinearVelocity(V2(Math.max(b.vel.x, 0) + 7, b.vel.y));
        this.popups.push({ text: 'НИТРО!', t: 0, life: 1, good: true });
      }
    }
    for (const cm of this.L.cams) {
      if (!cm.done && p.x > cm.x) {
        cm.done = true;
        const kmh = b.vel.x * KMH;
        if (kmh > 60) { cm.flash = 1; this.flash = 0.35; this.police.addHeat(1, `Камера: ${Math.round(kmh)} км/ч`); }
      }
    }
    for (const po of this.L.posts) {
      if (!po.done && p.x > po.x) {
        po.done = true;
        const kmh = b.vel.x * KMH;
        if (kmh > 40 || this.air.on || this.wheelie.d > 0) this.police.addHeat(1, 'Пролетел мимо поста ДПС');
      }
    }
  }

  finish(ok) {
    if (this.over) return;
    this.bankCombo();
    this.over = true;
    const res = {
      ok, loc: this.loc, score: this.score, coins: this.coins + (ok ? this.loc.reward : 0), runCoins: this.coins, flips: this.flips, airTricks: (this.airTricks || 0) + this.flips, bestFlip: this.bestFlip,
      maxCombo: this.maxCombo, tricks: [...this.tricksDone], wheelie: this.bestWheelie, escapes: this.escapes, escapeStars: this.maxEscapeStars,
      coinCount: this.coinCount || 0, crashes: this.crashes, fines: this.police.fines, boss: this.rival ? this.rival.result() : null, time: this.t,
    };
    if (res.boss && res.boss.won) res.coins += this.rival.boss.reward;
    this.opts.onEnd && this.opts.onEnd(res);
  }

  // ---------- camera & render ----------
  updateCamera(dt) {
    const b = this.rag && this.crashed ? this.rag.pos : this.bike.pos, v = this.bike.vel;
    const H = this.H, cam = this.cam, sp = Math.hypot(v.x, v.y);
    const zt = (H / 9.5) / (1 + clamp((sp - 8) / 30, 0, 0.4) + (this.air.on ? clamp((this.bike.pos.y - this.L.heightAt(b.x)) / 25, 0, 0.35) : 0));
    cam.z = cam.z ? damp(cam.z, zt, 2.5, dt) : zt;
    cam.x = damp(cam.x, b.x + clamp(v.x, -5, 30) * 0.28, 6, dt);
    cam.y = damp(cam.y, b.y + 1.0, this.air.on ? 3.5 : 6, dt);
    cam.vx = v.x;
    cam.ref = this.L.heightAt(0);
    cam.gy = H * 0.62 + (cam.y - this.L.heightAt(cam.x)) * cam.z;
  }

  render(dt) {
    const ctx = this.ctx, W = this.W, H = this.H, cam = this.cam, L = this.L, pal = this.pal, t = this.t;
    if (dt > 0) this.updateCamera(dt); else if (!cam.gy) this.updateCamera(1 / 60);
    ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    drawSky(ctx, W, H, pal, cam, t, this.sc);
    drawLayers(ctx, W, H, L, pal, this.sc, cam, t);
    const sh = this.shake * this.shake * 6;
    const ox = (Math.random() - 0.5) * sh, oy = (Math.random() - 0.5) * sh;
    const z = cam.z, d = this.dpr;
    ctx.setTransform(z * d, 0, 0, -z * d, (W * 0.38 - cam.x * z + ox) * d, (H * 0.62 + cam.y * z + oy) * d);
    const x0 = cam.x - W * 0.38 / z - 2, x1 = cam.x + W * 0.62 / z + 2;
    drawProps(ctx, L, this.sc, x0, x1, t, pal);
    this.police.drawBack(ctx, x0, x1, t);
    drawTerrain(ctx, L, pal, this.sc, x0, x1, cam.y - H / z, t);
    drawFeatures(ctx, L, x0, x1, pal);
    for (const s of L.solids) if (s.x + s.w > x0 && s.x < x1) drawSolid(ctx, s, t);
    for (const c of this.coinsLeft) if (!c.got && c.x > x0 && c.x < x1) drawCoin(ctx, c, t);
    if (this.rival) this.rival.draw(ctx, t);
    this.police.drawUnits(ctx, x0, x1, t);
    this.drawPlayer(ctx);
    for (const p of this.particles) {
      const a = 1 - p.t / p.life;
      ctx.globalAlpha = a; ctx.beginPath(); ctx.arc(p.x, p.y, p.ring ? p.r * (1 + p.t * 4) : p.r, 0, TAU);
      if (p.ring) { ctx.strokeStyle = p.col; ctx.lineWidth = 0.08; ctx.stroke(); } else { ctx.fillStyle = p.col; ctx.fill(); }
    }
    ctx.globalAlpha = 1;
    this.police.drawFront(ctx, x0, x1, t);
    ctx.setTransform(d, 0, 0, d, 0, 0);
    drawWeather(ctx, W, H, this.loc.weather, this.sc, dt || 0, cam, this.loc.wind);
    drawVignette(ctx, W, H, this.loc.night);
    this.police.drawScreen(ctx, W, H, t);
    if (this.flash > 0) { ctx.fillStyle = `rgba(255,255,255,${this.flash * 0.5})`; ctx.fillRect(0, 0, W, H); }
    this.drawHud(ctx, W, H);
  }

  drawPlayer(ctx) {
    const b = this.bike, p = b.pos, a = b.angle;
    const rl = b.chassis.getLocalPoint(b.rear.getPosition()), fl = b.chassis.getLocalPoint(b.front.getPosition());
    const view = {
      x: p.x, y: p.y, a, rl: [rl.x, rl.y], fl: [fl.x, fl.y], rotR: b.rear.getAngle() - a, rotF: b.front.getAngle() - a,
      cls: this.veh.cls, col: Save.paintOf(this.veh), acc: this.veh.accent, rider: this.crashed ? null : this.rider,
      pose: this.crashed ? null : riderPose(b, this.st), speed: b.speed(), t: this.t,
    };
    drawRig(ctx, view);
    if (this.crashed && this.rag) {
      const P = this.rag.pose();
      P.knee2 = P.knee; P.foot2 = P.foot; P.elbow2 = P.elbow; P.hand2 = P.hand;
      drawRiderBack(ctx, P, this.rider); drawRiderFront(ctx, P, this.rider);
    }
  }

  drawHud(ctx, W, H) {
    const u = Math.min(H / 390, W / 700); // ui unit
    const pad = Math.max(16, W * 0.03) + (window.__safeL || 0);
    const padR = Math.max(16, W * 0.03) + (window.__safeR || 0);
    const txt = (s, x, y, size, col, align, base) => {
      ctx.font = `${Math.round(size)}px "Russo One"`; ctx.textAlign = align || 'left'; ctx.textBaseline = base || 'top';
      ctx.lineJoin = 'round'; ctx.lineWidth = size * 0.2; ctx.strokeStyle = 'rgba(10,12,20,0.85)'; ctx.strokeText(s, x, y);
      ctx.fillStyle = col; ctx.fillText(s, x, y);
    };
    const fmt = (n) => Math.round(n).toLocaleString('ru-RU');
    // score
    txt(fmt(this.score), pad, 14 * u, 34 * u, '#ffffff');
    const c = this.combo;
    if (c.mult > 0) {
      const live = c.timer / COMBO_TIME;
      txt(`+${fmt(c.bank)} ×${c.mult}`, pad, 52 * u, 24 * u, c.mult >= 3 ? '#ffd23f' : '#9be7ff');
      ctx.fillStyle = 'rgba(0,0,0,0.4)'; ctx.fillRect(pad, 82 * u, 150 * u, 6 * u);
      ctx.fillStyle = '#ffd23f'; ctx.fillRect(pad, 82 * u, 150 * u * clamp(live, 0, 1), 6 * u);
    }
    // coins
    const cx = W - padR;
    txt(fmt(this.coins), cx, 14 * u, 30 * u, '#ffd23f', 'right');
    ctx.font = `${Math.round(30 * u)}px "Russo One"`;
    const cw = ctx.measureText(fmt(this.coins)).width;
    ctx.beginPath(); ctx.arc(cx - cw - 20 * u, 30 * u, 12 * u, 0, TAU); ctx.fillStyle = '#ffd23f'; ctx.fill(); ctx.lineWidth = 3 * u; ctx.strokeStyle = '#8a5a00'; ctx.stroke();
    // progress
    const pw = Math.min(W * 0.34, 300 * u), px = W / 2 - pw / 2, py = 18 * u;
    const prog = clamp(this.bike.pos.x / this.L.finish, 0, 1);
    ctx.fillStyle = 'rgba(10,12,20,0.55)'; rr(ctx, px - 3 * u, py - 3 * u, pw + 6 * u, 14 * u, 7 * u); ctx.fill();
    ctx.fillStyle = '#ffffff'; rr(ctx, px, py, Math.max(8 * u, pw * prog), 8 * u, 4 * u); ctx.fill();
    for (const cp of this.L.checkpoints) { const k = cp.x / this.L.finish; ctx.fillStyle = cp.hit ? '#22c55e' : 'rgba(255,255,255,0.5)'; ctx.fillRect(px + pw * k - 1.5 * u, py - 2 * u, 3 * u, 12 * u); }
    if (this.rival) {
      const k = clamp(this.rival.x / this.L.finish, 0, 1);
      ctx.beginPath(); ctx.arc(px + pw * k, py + 4 * u, 7 * u, 0, TAU); ctx.fillStyle = '#ef4444'; ctx.fill(); ctx.lineWidth = 2 * u; ctx.strokeStyle = '#fff'; ctx.stroke();
    }
    ctx.beginPath(); ctx.arc(px + pw * prog, py + 4 * u, 7 * u, 0, TAU); ctx.fillStyle = '#22c55e'; ctx.fill(); ctx.lineWidth = 2 * u; ctx.strokeStyle = '#fff'; ctx.stroke();
    // speed
    const kmh = Math.max(0, this.bike.vel.x * KMH);
    txt(`${Math.round(kmh)}`, W / 2, 38 * u, 26 * u, kmh > 60 ? '#ff8a65' : '#ffffff', 'center');
    txt('км/ч', W / 2, 66 * u, 13 * u, 'rgba(255,255,255,0.8)', 'center');
    // police stars
    this.police.drawHud(ctx, W, H, u, padR);
    // live wheelie meter
    if (this.wheelie.d > 1.5) txt(`ВИЛЛИ ${Math.round(this.wheelie.d)} м`, W / 2, H * 0.26, 28 * u, '#9be7ff', 'center');
    if (this.air.on && Math.abs(this.air.rot) > 1.2) {
      const turns = Math.abs(this.air.rot) / TAU;
      txt(`${this.air.rot > 0 ? '↺' : '↻'} ${Math.round(turns * 360)}°`, W / 2, H * 0.26, 28 * u, '#ffd23f', 'center');
    }
    // popups
    let row = 0;
    for (let i = this.popups.length - 1; i >= 0 && row < 3; i--, row++) {
      const p = this.popups[i], k = p.t / p.life;
      const pop = Math.min(1, p.t * 8), a = k > 0.75 ? (1 - k) / 0.25 : 1;
      const size = (p.combo ? 40 : p.big ? 36 : 30) * u * (0.6 + 0.4 * pop);
      const y = H * 0.36 + row * 46 * u - p.t * 18 * u;
      ctx.globalAlpha = a;
      const col = p.bad ? '#ff5d5d' : p.combo ? '#ffd23f' : p.good ? '#7cf29c' : '#ffffff';
      const label = p.text.length > 22 ? p.text.slice(0, 21) + '…' : p.text;
      txt(label, W / 2, y, size, col, 'center');
      if (p.pts) txt(`+${fmt(p.pts)}`, W / 2, y + size * 1.05, size * 0.62, '#ffd23f', 'center');
      ctx.globalAlpha = 1;
    }
  }
}
