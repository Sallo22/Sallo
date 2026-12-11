'use strict';
// Wanted level, pursuit units and the boss rival. Units are kinematic runners that
// follow the ground and fly ballistically off jump lips, so they never get stuck in physics.

const STAR_NAMES = ['', 'Свисток', 'Погоня ДПС', 'Мотопатруль', 'Блокпосты', 'Вертолёт'];

// Shared ground follower used by police units and the rival.
class Runner {
  constructor(L, x, v) {
    this.L = L; this.x = x; this.y = topHeight(L, x); this.v = v; this.vy = 0; this.air = false; this.a = 0; this.rot = 0; this.flip = 0; this.airT = 0;
  }
  step(dt, target, accel, canFlip) {
    const L = this.L;
    this.v = this.v < target ? Math.min(target, this.v + accel * dt) : Math.max(target, this.v - accel * 1.5 * dt);
    const nx = this.x + this.v * dt;
    if (!this.air) {
      for (const j of L.jumps) {
        if (this.x <= j.lip && nx > j.lip) {
          const ang = (j.deg || 25) * Math.PI / 180, sp = Math.max(this.v, 13);
          this.v = sp * Math.cos(ang); this.vy = sp * Math.sin(ang); this.air = true; this.airT = 0;
          const flightT = 2 * this.vy / 22;
          this.flip = canFlip && flightT > 1.0 ? TAU / (flightT * 0.9) : 0;
        }
      }
    }
    this.x = nx;
    const g = topHeight(L, this.x);
    if (this.air) {
      this.airT += dt; this.vy -= 22 * dt; this.y += this.vy * dt;
      this.a = this.flip ? this.a + this.flip * dt : damp(this.a, Math.atan2(this.vy, Math.max(this.v, 1)) * 0.5, 3, dt);
      if (this.y <= g && this.vy < 0) {
        this.y = g; this.air = false; this.vy = 0; this.flip = 0;
        const landed = Math.abs(wrapAngle(this.a)) < 0.6;
        this.a = 0;
        return landed ? (this.airT > 1 ? 'land' : null) : 'land';
      }
    } else {
      if (g < this.y - 0.6) { this.air = true; this.vy = 0; this.airT = 0; }
      else {
        this.y = g;
        const s = Math.atan2(topHeight(L, this.x + 0.7) - topHeight(L, this.x - 0.7), 1.4);
        this.a = damp(this.a, clamp(s, -0.7, 0.7), 12, dt);
      }
    }
    // never sink into a pit: hop out to its far edge
    for (const p of L.pits) if (this.x > p.x0 && this.x < p.x1 && this.y < p.top - 1.2) { this.x = p.x1 + 0.5; this.y = topHeight(L, this.x); this.air = false; this.vy = 0; this.a = 0; }
    this.rot -= this.v * dt / 0.34;
    return null;
  }
}

function drawRunnerBike(ctx, r, cls, col, acc, rider, st, t) {
  const g = CLASS_GEOM[cls], hw = g.wb / 2, lift = g.r;
  const view = {
    x: r.x - Math.sin(r.a) * lift, y: r.y + Math.cos(r.a) * lift, a: r.a, rl: [-hw, -0.02], fl: [hw, -0.02], rotR: r.rot, rotF: r.rot,
    cls, col, acc, rider, pose: rider ? riderPose({ g }, st || {}) : null, speed: r.v, t,
  };
  drawRig(ctx, view);
}

class Police {
  constructor(game) {
    this.g = game; this.stars = 0; this.units = []; this.blocks = []; this.heli = null;
    this.lost = 0; this.slow = 0; this.msg = ''; this.msgT = 0; this.fines = 0; this.cool = 0; this.pulse = 0;
  }
  get L() { return this.g.L; }
  addHeat(n, reason) {
    const prev = this.stars;
    this.stars = Math.min(5, this.stars + n * (this.g.veh.noise > 1.3 && n > 0 ? 1 : 1));
    if (this.stars !== prev) {
      this.msg = `${reason}`; this.msgT = 2.4; this.lost = 0; this.pulse = 1;
      this.g.popups.push({ text: `Розыск ${'★'.repeat(this.stars)}`, t: 0, life: 1.4, bad: true });
      this.spawnFor(this.stars);
      Native.haptic('warning');
      this.g.opts.onEvent && this.g.opts.onEvent('siren', this.stars);
    }
  }
  spawnFor(stars) {
    const px = this.g.bike.pos.x, has = (k) => this.units.some((u) => u.kind === k);
    if (stars >= 1 && !has('foot')) this.units.push({ kind: 'foot', r: new Runner(this.L, Math.max(2, px - 8), 0) });
    if (stars >= 2 && this.units.filter((u) => u.kind === 'car').length < (stars >= 4 ? 2 : 1)) this.units.push({ kind: 'car', r: new Runner(this.L, Math.max(2, px - 35), 12) });
    if (stars >= 3 && !has('moto')) this.units.push({ kind: 'moto', r: new Runner(this.L, Math.max(2, px - 28), 14) });
    if (stars >= 5 && !this.heli) this.heli = { x: px - 30, y: this.g.bike.pos.y + 14, ph: 0 };
  }
  onTrick() {}
  onRespawn() {
    const px = this.g.bike.pos.x;
    for (const u of this.units) { u.r.x = Math.max(2, px - 30 - Math.random() * 10); u.r.y = topHeight(this.L, u.r.x); u.r.air = false; u.r.v = 8; }
    this.blocks = this.blocks.filter((b) => b.x > px + 10);
  }
  clear() { this.stars = 0; this.units = []; this.blocks = []; this.heli = null; this.lost = 0; this.slow = 0; }

  busted(reason) {
    const g = this.g, fine = Math.max(100, Math.round(((Save.d.coins || 0) + g.coins) * 0.1)) + this.stars * 50;
    this.fines += fine;
    g.popups.push({ text: 'ЗАДЕРЖАН!', t: 0, life: 2, bad: true });
    g.popups.push({ text: `${reason}: штраф ${fine}`, t: 0, life: 2.2, bad: true });
    this.clear(); this.cool = 4;
    g.crash('Попался полиции');
  }

  update(dt) {
    const g = this.g, b = g.bike, px = b.pos.x, pv = b.vel.x;
    this.msgT = Math.max(0, this.msgT - dt); this.pulse = Math.max(0, this.pulse - dt * 1.5); this.cool = Math.max(0, this.cool - dt);
    if (!this.stars) return;
    // pursuit units
    let nearest = 1e9;
    for (const u of this.units) {
      const r = u.r, gap = px - r.x;
      const base = u.kind === 'foot' ? 6.5 : u.kind === 'moto' ? 25 : 22;
      // catch up hard when far, ease off right behind the player so it stays fair
      const tgt = u.kind === 'foot' ? base : clamp(pv + clamp(gap - 4, -6, 40) * 0.35, 4, base + this.stars);
      const ev = r.step(dt, g.crashed ? 0 : tgt, u.kind === 'moto' ? 14 : 10, false);
      if (ev === 'land' && u.kind === 'car' && r.airT > 0.2) g.particles.push({ x: r.x, y: r.y, vx: 0, vy: 2, t: 0, life: 0.5, r: 0.5, col: '#cfc6b8' });
      nearest = Math.min(nearest, Math.abs(gap));
      // arrest: close and slow / stopped
      if (!g.crashed && u.kind !== 'foot' && Math.abs(gap) < 2.2 && Math.abs(b.pos.y - r.y) < 2.2 && Math.abs(pv) < 6) {
        this.slow += dt;
        if (this.slow > 0.9) return this.busted('Догнали');
      }
      if (!g.crashed && u.kind === 'foot' && Math.abs(gap) < 1.2 && Math.abs(pv) < 2) { this.slow += dt; if (this.slow > 1.5) return this.busted('Свисток'); }
    }
    if (nearest > 3) this.slow = Math.max(0, this.slow - dt);
    // lose the foot cop quickly
    this.units = this.units.filter((u) => !(u.kind === 'foot' && px - u.r.x > 40));
    // roadblocks at 4+: placed mid-jump so a good jump clears them
    if (this.stars >= 4 && this.blocks.length < 2) {
      for (const j of this.L.jumps) {
        if (j.lip < px + 45 || j.lip > px + 160 || j.blocked || !j.clear) continue;
        const bx = j.lip + (j.clear.x - j.lip) * 0.45;
        if (this.L.pits.some((p) => bx > p.x0 - 1 && bx < p.x1 + 1)) continue;
        if (this.L.solids.some((s) => bx + 2.2 > s.x - 0.5 && bx < s.x + s.w + 0.5)) continue;
        j.blocked = true;
        this.blocks.push({ kind: 'block', x: bx, y: groundHeight(this.L, bx), w: 2.2, h: 1.1 });
        break;
      }
    }
    for (const bl of this.blocks) {
      if (!bl.done && !g.crashed && px > bl.x - 0.3 && px < bl.x + bl.w + 0.3) {
        if (b.pos.y < bl.y + bl.h + 0.45) return this.busted('Блокпост');
      }
      if (!bl.done && px > bl.x + bl.w + 0.5) { bl.done = true; g.addTrick('Перелетел блокпост', 800); }
    }
    this.blocks = this.blocks.filter((bl) => bl.x > px - 40);
    // helicopter
    if (this.heli) {
      const h = this.heli; h.ph += dt;
      h.x = damp(h.x, px + 4 + Math.sin(h.ph * 0.6) * 6, 0.9, dt);
      h.y = damp(h.y, Math.max(b.pos.y, groundHeight(this.L, px)) + 11 + Math.sin(h.ph * 1.3), 1.5, dt);
    }
    // escape: everyone far behind for long enough (the helicopter only slows it down)
    const far = this.units.every((u) => px - u.r.x > 60);
    if (far && !g.crashed) {
      this.lost += dt * (this.heli ? 0.6 : 1);
      if (this.lost > 6) {
        const s = this.stars, bonus = 300 * s;
        g.escapes++; g.maxEscapeStars = Math.max(g.maxEscapeStars, s);
        Save.d.stats.escapes = (Save.d.stats.escapes || 0) + 1;
        g.popups.push({ text: `Ушёл от погони ${'★'.repeat(s)}`, pts: bonus, t: 0, life: 2.2, good: true });
        g.score += bonus; g.coins += 40 * s;
        this.clear();
        Native.haptic('success');
        g.opts.onEvent && g.opts.onEvent('siren', 0);
      }
    } else this.lost = Math.max(0, this.lost - dt * 2);
  }

  // ---------- drawing ----------
  drawBack(ctx, x0, x1, t) {}
  drawUnits(ctx, x0, x1, t) {
    for (const bl of this.blocks) if (bl.x > x0 - 3 && bl.x < x1) {
      drawSolid(ctx, bl, t);
      // flashing beacons on top
      const on = Math.floor(t * 5) % 2;
      for (const k of [0.2, bl.w - 0.2]) { ctx.beginPath(); ctx.arc(bl.x + k, bl.y + bl.h + 0.12, 0.12, 0, TAU); ctx.fillStyle = (k < 1) === !!on ? '#3b82f6' : '#ef4444'; ctx.fill(); }
    }
    for (const u of this.units) {
      const r = u.r;
      if (r.x < x0 - 6 || r.x > x1 + 6) continue;
      if (u.kind === 'car') {
        ctx.save(); ctx.translate(r.x, r.y); ctx.rotate(r.a); drawCar(ctx, { x: -2.1, y: 0, w: 4.2, h: 1.45 }, t, true); ctx.restore();
      } else if (u.kind === 'moto') {
        drawRunnerBike(ctx, r, 'police', '#f8fafc', '#1d4ed8', COP_RIDER, { lean: -0.3, crouch: 0.6 }, t);
      } else this.drawCop(ctx, r, t);
    }
  }
  drawCop(ctx, r, t) {
    // running officer with a whistle
    const k = Math.sin(t * 12), x = r.x, y = r.y;
    ctx.save(); ctx.translate(x, y);
    ctx.lineCap = 'round';
    const leg = (s) => { ctx.beginPath(); ctx.moveTo(0, 0.9); ctx.lineTo(0.25 * s * k, 0.45); ctx.lineTo(0.35 * s * k + 0.05, 0); ctx.lineWidth = 0.17; ctx.strokeStyle = '#1e293b'; ctx.stroke(); };
    leg(1); leg(-1);
    ctx.fillStyle = '#334155'; rr(ctx, -0.22, 0.85, 0.44, 0.75, 0.12); ctx.fill();
    ctx.fillStyle = '#d9f99d'; ctx.fillRect(-0.22, 1.1, 0.44, 0.12);
    ctx.beginPath(); ctx.moveTo(0.1, 1.5); ctx.lineTo(0.42, 1.35 + 0.15 * k); ctx.lineWidth = 0.13; ctx.strokeStyle = '#334155'; ctx.stroke();
    ctx.beginPath(); ctx.arc(0.02, 1.82, 0.2, 0, TAU); ctx.fillStyle = '#f2c29b'; ctx.fill();
    ctx.fillStyle = '#1e293b'; ctx.fillRect(-0.24, 1.94, 0.48, 0.12); ctx.fillRect(-0.16, 2.02, 0.32, 0.1);
    ctx.restore();
  }
  drawFront(ctx, x0, x1, t) {
    const h = this.heli;
    if (!h) return;
    const b = this.g.bike.pos;
    // spotlight cone
    const gy = groundHeight(this.L, b.x);
    const grd = ctx.createLinearGradient(0, h.y, 0, gy);
    grd.addColorStop(0, 'rgba(255,250,210,0.35)'); grd.addColorStop(1, 'rgba(255,250,210,0.08)');
    ctx.beginPath(); ctx.moveTo(h.x - 0.4, h.y - 0.5); ctx.lineTo(h.x + 0.4, h.y - 0.5); ctx.lineTo(b.x + 2.2, gy - 0.5); ctx.lineTo(b.x - 2.2, gy - 0.5); ctx.closePath(); ctx.fillStyle = grd; ctx.fill();
    ctx.save(); ctx.translate(h.x, h.y); ctx.rotate(-0.08);
    ctx.fillStyle = '#1e293b'; ctx.beginPath(); ctx.ellipse(0, 0, 2.1, 0.85, 0, 0, TAU); ctx.fill();
    ctx.fillRect(-5, 0.05, 3.4, 0.35); ctx.fillRect(-5.3, 0.05, 0.4, 0.9);
    ctx.fillStyle = '#93c5fd'; ctx.beginPath(); ctx.ellipse(1.1, 0.15, 0.8, 0.5, 0, 0, TAU); ctx.fill();
    ctx.fillStyle = '#f8fafc'; ctx.fillRect(-1.7, -0.15, 2.4, 0.22);
    ctx.fillStyle = '#334155'; ctx.fillRect(-1.4, -1.05, 0.12, 0.3); ctx.fillRect(0.8, -1.05, 0.12, 0.3); ctx.fillRect(-1.8, -1.1, 3.1, 0.1);
    ctx.fillStyle = '#1e293b'; ctx.fillRect(-0.1, 0.8, 0.2, 0.3);
    const bl = Math.abs(Math.sin(t * 40)) * 3.6;
    ctx.fillStyle = 'rgba(30,41,59,0.6)'; ctx.fillRect(-bl, 1.08, bl * 2, 0.08);
    ctx.fillStyle = Math.floor(t * 4) % 2 ? '#ef4444' : '#3b82f6'; ctx.beginPath(); ctx.arc(-0.4, -0.75, 0.13, 0, TAU); ctx.fill();
    ctx.restore();
  }
  drawScreen(ctx, W, H, t) {
    if (this.stars < 3) return;
    const on = Math.floor(t * 3) % 2, a = 0.22 + 0.1 * Math.sin(t * 9);
    const side = (x0, col) => { const gr = ctx.createLinearGradient(x0 ? W : 0, 0, x0 ? W - W * 0.12 : W * 0.12, 0); gr.addColorStop(0, col); gr.addColorStop(1, 'rgba(0,0,0,0)'); ctx.fillStyle = gr; ctx.fillRect(x0 ? W * 0.88 : 0, 0, W * 0.12, H); };
    side(0, on ? `rgba(239,68,68,${a})` : `rgba(59,130,246,${a})`);
    side(1, on ? `rgba(59,130,246,${a})` : `rgba(239,68,68,${a})`);
  }
  drawHud(ctx, W, H, u, padR) {
    if (!this.stars) return;
    const s = 26 * u, y = 54 * u;
    ctx.font = `${Math.round(s)}px "Russo One"`; ctx.textAlign = 'right'; ctx.textBaseline = 'top';
    const pop = 1 + this.pulse * 0.4;
    for (let i = 0; i < 5; i++) {
      const x = W - padR - i * s * 1.05;
      ctx.save(); ctx.translate(x - s / 2, y + s / 2); ctx.scale(pop, pop);
      ctx.lineWidth = 5 * u; ctx.strokeStyle = 'rgba(10,12,20,0.85)'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      const lit = 4 - i < this.stars;
      ctx.strokeText('★', 0, 0); ctx.fillStyle = lit ? '#ffd23f' : 'rgba(255,255,255,0.25)'; ctx.fillText('★', 0, 0);
      ctx.restore();
    }
    const label = this.msgT > 0 ? this.msg : STAR_NAMES[this.stars];
    ctx.font = `${Math.round(15 * u)}px "Russo One"`; ctx.textAlign = 'right'; ctx.textBaseline = 'top';
    ctx.lineWidth = 4 * u; ctx.strokeStyle = 'rgba(10,12,20,0.85)'; ctx.strokeText(label, W - padR, y + s + 6 * u); ctx.fillStyle = '#ff8a8a'; ctx.fillText(label, W - padR, y + s + 6 * u);
    if (this.lost > 0) {
      const bw = 120 * u, bx = W - padR - bw, by = y + s + 28 * u;
      ctx.fillStyle = 'rgba(0,0,0,0.45)'; ctx.fillRect(bx, by, bw, 6 * u);
      ctx.fillStyle = '#7cf29c'; ctx.fillRect(bx, by, bw * clamp(this.lost / 6, 0, 1), 6 * u);
    }
  }
}

const COP_RIDER = { id: 'cop', name: 'ДПС', skin: '#f2c29b', top: '#334155', pants: '#1e293b', helmet: '#f8fafc', visor: '#1e3a8a', hair: '#3f2a1c' };

class Rival {
  constructor(game, boss) {
    this.g = game; this.boss = boss; this.veh = vehicleById(boss.vehicle);
    this.rider = RIDERS.find((r) => r.id === boss.rider) || RIDERS[0];
    this.r = new Runner(game.L, 10, 0); this.done = false; this.st = { lean: 0, crouch: 0.3 }; this.talkT = 3.5;
    this.trick = null; this.trickT = 0;
  }
  get x() { return this.r.x; }
  update(dt) {
    const g = this.g, px = g.bike.pos.x;
    this.talkT = Math.max(0, this.talkT - dt);
    if (this.done) { this.r.step(dt, 0, 8, false); return; }
    const top = this.veh.speed * this.boss.pace;
    const gap = px - this.r.x;
    // rubber band keeps the race tight but beatable
    const band = gap > 30 ? 1.25 : gap > 10 ? 1.08 : gap < -50 ? 0.8 : gap < -20 ? 0.92 : 1;
    const ev = this.r.step(dt, top * band, 7, true);
    if (this.r.air && this.r.airT > 0.35 && !this.r.flip && !this.trick) { this.trick = Math.random() < 0.5 ? 'superman' : 'cancan'; this.trickT = 0; }
    if (this.trick) { this.trickT += dt; if (!this.r.air || this.r.vy < -6) this.trick = null; }
    if (ev === 'land' && Math.abs(gap) < 30) this.talk(['Ха!', 'Не отставай!', 'Учись!', 'Чисто!'][Math.floor(Math.random() * 4)]);
    if (this.r.x >= g.L.finish) {
      this.done = true;
      g.popups.push({ text: `${this.boss.name} финишировал`, t: 0, life: 2, bad: true });
    }
  }
  talk(s) { this.say = s; this.talkT = 1.4; }
  onRespawn() {}
  result() { return { id: this.boss.id, won: !this.done }; }
  draw(ctx, t) {
    const r = this.r, st = this.trick ? { lean: 0, trick: this.trick, tb: clamp(this.trickT * 5, 0, 1), wave: t * 14 } : { lean: r.air ? 0.2 : 0, crouch: 0.3 };
    drawRunnerBike(ctx, r, this.veh.cls, this.veh.color, this.veh.accent, this.rider, st, t);
    worldText(ctx, this.boss.name, r.x, r.y + 2.9, 0.42, '#ffffff', 'center', 'rgba(10,12,20,0.85)');
    if (this.talkT > 0) worldText(ctx, this.say || this.boss.line.split(/[.!?…]/)[0] + '!', r.x, r.y + 3.5, 0.36, '#ffd23f', 'center', 'rgba(10,12,20,0.85)');
  }
}
