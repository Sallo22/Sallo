let ctx, gain, motor;
export function unlock() {
  if (!ctx) {
    ctx = new AudioContext();
    gain = ctx.createGain();
    gain.gain.value = 0;
    gain.connect(ctx.destination);
    motor = ctx.createOscillator();
    motor.connect(gain);
    motor.start();
  }
  ctx.resume();
}
export function audio(s) {
  if (!ctx) return;
  gain.gain.setTargetAtTime(
    s ? 0.012 + 0.026 * s.gas : 0,
    ctx.currentTime,
    0.04,
  );
  if (!s) return;
  let rpm = s.rotor;
  motor.type = s.b.ev ? "sine" : "sawtooth";
  motor.frequency.setTargetAtTime(
    s.b.hz * (s.b.ev ? 0.24 + rpm * 2 + s.regen * 0.16 : rpm),
    ctx.currentTime,
    0.035,
  );
}
