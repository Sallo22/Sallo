import * as T from "three";
import roads from "./roads.json";
// Script resources are bundled beside index.html. A data URL keeps the
// WebGL upload origin-clean even on WebKit's opaque file: origin.
export const surfaces = window.offlineRoads ? roads : [];
let queue = Promise.resolve();
async function load(key, max) {
  const img = new Image();
  await new Promise((resolve, reject) => {
    const node = document.createElement("script");
    node.src = key + ".js";
    window.roadJPEG = (data) => {
      img.src = "data:image/jpeg;base64," + data;
    };
    node.onload = () => {
      node.remove();
      delete window.roadJPEG;
      resolve();
    };
    node.onerror = () => {
      node.remove();
      delete window.roadJPEG;
      reject(new Error(key));
    };
    document.head.append(node);
  });
  await img.decode();
  const canvas = document.createElement("canvas");
  canvas.width = Math.min(img.width, max);
  canvas.height = Math.min(img.height, max);
  canvas
    .getContext("2d", { alpha: false })
    .drawImage(img, 0, 0, canvas.width, canvas.height);
  img.removeAttribute("src");
  const map = new T.CanvasTexture(canvas);
  map.wrapS = map.wrapT = T.RepeatWrapping;
  map.anisotropy = 4;
  return map;
}
export function pave(root, road, stage, overlay, index, eco) {
  const entry = surfaces[index];
  if (!entry) return;
  const [id, , grip, scale] = entry;
  document.body.dataset.paving = "loading";
  queue = queue
    .then(async () => {
      for (const [suffix, slot] of [
        ["Diffuse", "map"],
        ["nor_gl", "normalMap"],
        ["Rough", "roughnessMap"],
      ]) {
        if (!root.parent) return;
        const tex = await load(
          id + "_" + suffix,
          eco ? 1024 : slot === "map" ? 4096 : 2048,
        );
        if (!root.parent) {
          tex.dispose();
          return;
        }
        if (slot === "map") {
          tex.colorSpace = T.SRGBColorSpace;
          road.material.map.dispose();
          road.material.color.setScalar(0.78);
          overlay.visible = true;
        }
        tex.repeat.set(112 / scale, 2144 / scale);
        for (const m of [road.material, stage.material]) {
          m[slot] = tex;
          m.normalScale.setScalar(grip < 0.7 ? 0.65 : 0.42);
          m.roughness = 1;
          m.needsUpdate = true;
        }
        // The turntable's top uses its own UV range on the same image.
        stage.material[slot] = tex.clone();
        stage.material[slot].repeat.setScalar(3.44 / scale);
        stage.material.color.setScalar(0.45);
      }
      document.body.dataset.paving = id;
    })
    .catch((e) => {
      console.warn("Road", e);
      document.body.dataset.paving = "fallback";
    });
}
