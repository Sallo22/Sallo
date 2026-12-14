let ctx,
  bus,
  combustion,
  electric,
  air,
  landing,
  rolling,
  previous = 0;
function tone(type) {
  const osc = ctx.createOscillator(),
    gain = ctx.createGain();
  gain.gain.value = 0;
  if (type) osc.type = type;
  else
    osc.setPeriodicWave(
      ctx.createPeriodicWave(
        new Float32Array(11),
        Float32Array.from([
          0, 1, 0.48, 0.28, 0.46, 0.21, 0.17, 0.13, 0.06, 0.02, 0.08,
        ]),
      ),
    );
  osc.connect(gain);
  gain.connect(bus);
  osc.start();
  return { osc, gain };
}
function noise(frequency) {
  const sample = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
  const data = sample.getChannelData(0);
  for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
  const src = ctx.createBufferSource(),
    filter = ctx.createBiquadFilter(),
    gain = ctx.createGain();
  src.buffer = sample;
  src.loop = true;
  filter.type = "lowpass";
  filter.frequency.value = frequency;
  gain.gain.value = 0;
  src.connect(filter);
  filter.connect(gain);
  gain.connect(bus);
  src.start();
  return { gain, filter };
}
export function unlock() {
  if (!ctx) {
    ctx = new AudioContext();
    bus = ctx.createGain();
    bus.gain.value = 0;
    bus.connect(ctx.destination);
    combustion = tone();
    electric = tone("sine");
    air = noise(900);
    landing = noise(180);
    rolling = noise(355);
  }
  ctx.resume();
}
export function audio(s) {
  if (!ctx) return;
  const now = ctx.currentTime,
    set = (param, v, t = 0.05) => param.setTargetAtTime(v, now, t);
  set(bus.gain, s ? 1 : 0, 0.018);
  if (!s) return;
  const ev = s.b.ev;
  set(combustion.gain.gain, ev ? 0 : 0.043 + 0.09 * s.gas);
  set(
    electric.gain.gain,
    ev ? Math.min(1, s.v / 4) * (0.019 + 0.022 * s.gas) : 0,
  );
  set(
    (ev ? electric : combustion).osc.frequency,
    s.b.hz * (ev ? 0.24 + s.rotor * 2 + s.regen * 0.16 : s.rotor),
    0.035,
  );
  const grit = Math.max(0, 1 - (s.traction ?? 1));
  set(rolling.filter.frequency, 155 + s.v * 16 + grit * 1300);
  set(
    rolling.gain.gain,
    s.air ? 0 : Math.min(1, s.v / 8) * (0.023 + grit * 0.17),
  );
  set(air.filter.frequency, 420 + 28 * s.v + Math.abs(s.slip || 0) * 4700);
  set(air.gain.gain, Math.min(0.2, s.v * 0.003 + Math.abs(s.slip || 0) * 0.22));
  if (s.impact > previous + 0.08) {
    landing.gain.gain.setValueAtTime(0.42 * s.impact, now);
    set(landing.gain.gain, 0, 0.065);
  }
  previous = s.impact || 0;
}
