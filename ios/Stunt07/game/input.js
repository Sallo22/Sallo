export const input = {};
let touches = new Map();
export function clear() {
  touches.clear();
  for (let key in input) input[key] = false;
  document
    .querySelectorAll(".down")
    .forEach((el) => el.classList.remove("down"));
}
export function bind(el, key, start, end) {
  el.onpointerdown = (e) => {
    e.preventDefault();
    if (el.hasPointerCapture(e.pointerId) || e.isTrusted)
      el.setPointerCapture(e.pointerId);
    touches.set(e.pointerId, key);
    input[key] = true;
    el.classList.add("down");
    start?.();
  };
  el.onpointerup =
    el.onlostpointercapture =
    el.onpointercancel =
      (e) => {
        if (touches.get(e.pointerId) !== key) return;
        touches.delete(e.pointerId);
        if (![...touches.values()].includes(key)) {
          input[key] = false;
          el.classList.remove("down");
        }
        if (e.type === "pointerup")
          end?.(document.elementFromPoint(e.clientX, e.clientY));
      };
}
