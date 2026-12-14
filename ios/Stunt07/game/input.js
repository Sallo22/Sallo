export const input = {};
const touches = new Map();
function readTouches() {
  let throttle = 0;
  for (const key in input) input[key] = false;
  document
    .querySelectorAll(".down")
    .forEach((el) => el.classList.remove("down"));
  for (const t of touches.values()) {
    input[t.key] = true;
    t.el.classList.add("down");
    if (t.key === "gas") throttle = Math.max(t.power, throttle);
  }
  input.throttle = throttle;
}
export function clear() {
  touches.clear();
  readTouches();
}
export function bind(el, key, start, end, flick) {
  el.onpointerdown = (e) => {
    e.preventDefault();
    if (e.isTrusted) el.setPointerCapture(e.pointerId);
    touches.set(e.pointerId, {
      owner: el,
      key,
      el,
      x: e.clientX,
      y: e.clientY,
      power: 1,
    });
    readTouches();
    start?.();
  };
  el.onpointermove = (e) => {
    let t = touches.get(e.pointerId);
    if (t?.owner !== el) return;
    if (key === "gas") {
      const dy = e.clientY - t.y;
      t.power = Math.max(0.08, 1 - Math.max(0, dy - 3) / 46);
      if (dy < -34 && !t.fired) {
        t.fired = true;
        flick?.();
      }
    } else if (key === "left" || key === "right") {
      const other = document.elementFromPoint(e.clientX, e.clientY);
      if (other?.closest("#lt,#rt")) {
        t.el = other.closest("button");
        t.key = t.el.id === "lt" ? "left" : "right";
      }
    } else return;
    readTouches();
  };
  el.onpointerup =
    el.onlostpointercapture =
    el.onpointercancel =
      (e) => {
        if (touches.get(e.pointerId)?.owner !== el) return;
        touches.delete(e.pointerId);
        readTouches();
        if (e.type === "pointerup")
          end?.(document.elementFromPoint(e.clientX, e.clientY));
      };
}
