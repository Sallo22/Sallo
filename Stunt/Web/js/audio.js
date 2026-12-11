'use strict';
// Tiny procedural WebAudio: engine hum, siren, crash/land/coin/trick blips.
const Sfx = {
  ctx: null, eng: null, engGain: null, sir: null, sirGain: null, master: null,
  unlock() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
    const c = this.ctx = new AC();
    this.master = c.createGain(); this.master.gain.value = 0.7; this.master.connect(c.destination);
    // engine: two detuned saws through a lowpass
    const lp = c.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 700; lp.Q.value = 4;
    this.engGain = c.createGain(); this.engGain.gain.value = 0;
    this.eng = [c.createOscillator(), c.createOscillator()];
    this.eng[0].type = 'sawtooth'; this.eng[1].type = 'square';
    for (const o of this.eng) { o.frequency.value = 50; o.connect(lp); o.start(); }
    this.engLp = lp; lp.connect(this.engGain); this.engGain.connect(this.master);
    // siren
    this.sir = c.createOscillator(); this.sir.type = 'triangle'; this.sir.frequency.value = 700;
    this.sirGain = c.createGain(); this.sirGain.gain.value = 0;
    this.sir.connect(this.sirGain); this.sirGain.connect(this.master); this.sir.start();
  },
  on() { return this.ctx && Save.d.sound; },
  tone(f0, f1, dur, type, vol) {
    if (!this.on()) return;
    const c = this.ctx, o = c.createOscillator(), g = c.createGain(), t = c.currentTime;
    o.type = type || 'square'; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(Math.max(20, f1), t + dur);
    g.gain.setValueAtTime(vol || 0.15, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(g); g.connect(this.master); o.start(t); o.stop(t + dur + 0.02);
  },
  noise(dur, vol, freq) {
    if (!this.on()) return;
    const c = this.ctx, n = Math.floor(c.sampleRate * dur), buf = c.createBuffer(1, n, c.sampleRate), d = buf.getChannelData(0);
    for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / n);
    const s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
    f.type = 'lowpass'; f.frequency.value = freq || 900; g.gain.value = vol || 0.4;
    s.buffer = buf; s.connect(f); f.connect(g); g.connect(this.master); s.start();
  },
  coin() { this.tone(988, 1480, 0.12, 'square', 0.08); },
  land() { this.noise(0.18, 0.35, 400); },
  crash() { this.noise(0.6, 0.7, 1400); this.tone(180, 40, 0.5, 'sawtooth', 0.15); },
  trick() { this.tone(523, 1046, 0.22, 'triangle', 0.15); },
  win() { [523, 659, 784, 1046].forEach((f, i) => setTimeout(() => this.tone(f, f, 0.18, 'triangle', 0.18), i * 110)); },
  click() { this.tone(660, 880, 0.05, 'square', 0.06); },
  // called every frame while racing
  update(g) {
    if (!this.ctx) return;
    const t = this.ctx.currentTime, live = g && !g.paused && !g.over && Save.d.sound;
    let sp = 0, gas = false, stars = 0;
    if (g && g.bike) { const v = g.bike.vel; sp = Math.hypot(v.x, v.y); gas = g.input.gas; stars = g.police ? g.police.stars : 0; }
    const f = 42 + sp * 5.5 + (gas ? 18 : 0);
    this.eng[0].frequency.setTargetAtTime(f, t, 0.05); this.eng[1].frequency.setTargetAtTime(f * 0.501, t, 0.05);
    this.engLp.frequency.setTargetAtTime(400 + sp * 40 + (gas ? 500 : 0), t, 0.08);
    this.engGain.gain.setTargetAtTime(live ? (gas ? 0.11 : 0.06) : 0, t, 0.1);
    this.sirGain.gain.setTargetAtTime(live && stars > 0 ? 0.035 : 0, t, 0.2);
    this.sir.frequency.setTargetAtTime((Math.floor(t * 2) % 2) ? 960 : 720, t, 0.04);
    if (!g || !live) return;
    // edge-detect events from game state
    const air = g.air && g.air.on;
    if (this._air && !air && !g.crashed) this.land();
    this._air = air;
    if (this._coins != null && g.coins > this._coins) this.coin();
    this._coins = g.coins;
    if (this._flips != null && g.flips > this._flips) this.trick();
    this._flips = g.flips;
  },
  reset() { this._air = false; this._coins = null; this._flips = null; },
};
