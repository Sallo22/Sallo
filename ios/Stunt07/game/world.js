import * as T from "three";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";
import { obstacles } from "./ride.js";
export const V = (...a) => new T.Vector3(...a);
export function group(parent, x = 0, y = 0, z = 0) {
  let g = new T.Group();
  parent.add(g);
  g.position.set(x, y, z);
  return g;
}
export function paint(w, h, draw) {
  let c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  draw(c.getContext("2d", { willReadFrequently: true }));
  let t = new T.CanvasTexture(c);
  t.colorSpace = T.SRGBColorSpace;
  return t;
}
export function mesh(parent, g, c, x = 0, y = 0, z = 0) {
  let m = new T.Mesh(
    g,
    c.isMaterial
      ? c
      : new T.MeshStandardMaterial(
          c.isTexture ? { map: c } : { color: c, roughness: 0.72 },
        ),
  );
  m.position.set(x, y, z);
  parent.add(m);
  m.castShadow = m.receiveShadow = true;
  return m;
}
export const box = (o, c, x, y, z, w, h, d, r = 0) =>
  mesh(
    o,
    r ? new RoundedBoxGeometry(w, h, d, 2, r) : new T.BoxGeometry(w, h, d),
    c,
    x,
    y,
    z,
  );
export function oval(o, c, x, y, z, w, h, d) {
  let a = mesh(o, new T.SphereGeometry(1, 24, 16), c, x, y, z);
  a.scale.set(w, h, d);
  return a;
}
export function align(m, a, b) {
  let delta = b.clone().sub(a);
  m.position.lerpVectors(a, b, 0.5);
  m.scale.y = delta.length();
  m.quaternion.setFromUnitVectors(V(0, 1, 0), delta.normalize());
  return m;
}
export function bar(o, c, r, a, b, r2 = r) {
  return align(
    mesh(o, new T.CylinderGeometry(r2, r, 1, 14), c),
    V(...a),
    V(...b),
  );
}
export function label(
  o,
  text,
  x,
  y,
  z,
  w,
  h,
  color = "#fff",
  font = "900 100px Arial",
) {
  let t = paint(512, 128, (g) => {
    g.fillStyle = color;
    g.textAlign = "center";
    g.font = font;
    g.fillText(text, 256, 99, 500);
  });
  let a = mesh(
    o,
    new T.PlaneGeometry(w, h),
    new T.MeshBasicMaterial({ map: t, transparent: true, depthWrite: false }),
    x,
    y,
    z,
  );
  a.castShadow = false;
  return a;
}
export function dispose(o) {
  o.removeFromParent();
  o.traverse((m) => {
    if (m.isInstancedMesh) m.dispose();
    m.geometry?.dispose();
    m.material?.map?.dispose();
    m.material?.dispose();
  });
}
export function world(scene, park, time) {
  const root = group(scene),
    sun = new T.DirectionalLight(
      [0xffedd5, 0xffac69, 0xbad5ff][time],
      [2.5, 2, 0.65][time],
    );
  scene.background = new T.Color([0xabcddd, 0xffc19b, 0x344669][time]);
  scene.fog = new T.FogExp2(scene.background, 0.008);
  root.add(
    sun,
    sun.target,
    new T.HemisphereLight(0xe3edff, 0xa69b98, time === 2 ? 0.75 : 1.55),
  );
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, {
    left: -14,
    right: 14,
    top: 14,
    bottom: -14,
    near: 1,
    far: 90,
  });
  sun.shadow.normalBias = 0.012;
  sun.shadow.mapSize.set(1024, 1024);
  let seed = 123,
    rand = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  let surface = paint(1024, 1024, (g) => {
    g.fillStyle = "#696969";
    g.fillRect(0, 0, 1024, 1024);
    for (let i = 0; i < 165000; i++) {
      g.fillStyle = rand() < 0.5 ? "#1112" : "#fff2";
      g.fillRect(rand() * 1024, rand() * 1024, rand() * 4, rand() * 3);
    }
    g.fillStyle = "#19191955";
    g.fillRect(0, 0, 1024, 3);
    g.fillRect(0, 0, 2, 1024);
    for (let x of [266, 750]) {
      g.fillStyle = "#ffedbdbe";
      g.fillRect(x, 120, 10, 410);
    }
    g.strokeStyle = "#19181730";
    g.lineWidth = 7;
    for (let r of [390, 460, 470]) {
      g.beginPath();
      g.arc(0, 730, r, -1.3, 0.5);
      g.stroke();
    }
  });
  surface.wrapS = surface.wrapT = T.RepeatWrapping;
  surface.repeat.set(7, 134);
  surface.anisotropy = 8;
  let road = mesh(root, new T.PlaneGeometry(112, 2144), surface, 0, 0, -1030);
  road.rotation.x = -Math.PI / 2;
  road.castShadow = false;
  const cubes = [];
  function block(c, x, y, z, w, h, d, angle = 0) {
    cubes.push([c, x, y, z, w, h, d, angle]);
  }
  const grey = 0x9c9b95,
    steel = 0x41494d,
    orange = 0xff6724;
  for (let [x, z, w, d] of obstacles(park)) {
    let pier = w === 2,
      crate = w === 3,
      h = pier ? 10 : crate ? 3 : 1.2;
    block(
      crate ? (z % 72 === 15 ? 0xb84423 : 0x245672) : grey,
      x,
      h / 2,
      -z,
      w,
      h,
      d,
    );
    if (pier) {
      block(steel, x, 0.32, -z, 2.2, 0.64, 3.2);
      block(orange, x, 0.75, -z, 2.1, 0.18, 3.1);
      block(grey, x, 8.6, -z, 6, 1, 3);
      label(
        root,
        String(7 + (z - 9) / 36).padStart(2, "0"),
        x,
        3.7,
        -z + 1.51,
        3.6,
        1.9,
        "#292d32",
      );
    }
    if (crate)
      for (let k = -5.8; k < 6; k += 0.43)
        block(steel, x + 1.51, 1.5, -z + k, 0.04, 2.8, 0.075);
  }
  if (park !== 2) {
    block(0xaa9471, 42, 0.002, -1030, 28, 0.004, 2139);
    block(grey, 6, 10, -1030, 36, 1.5, 2140);
    for (let x = -11; x <= 23; x += 4)
      block(steel, x, 9, -1030, 0.52, 0.7, 2140);
    for (let z = 0; z < 2100; z += 100) {
      block(steel, 10, 1.55, -z - 40, 6, 0.1, 10.5, Math.atan(0.32));
      for (let x of [7, 13])
        block(orange, x, 1.62, -z - 40, 0.15, 0.1, 10.5, Math.atan(0.32));
      for (let j = 0; j < 4; j++) {
        let y = 12 + rand() * 55,
          x = -66 - rand() * 28,
          u = -z - 22 * j;
        block(0x7d8b94, x, y / 2, u, 16, y, 19);
        for (let n = 2; n < y; n += 3)
          block(0x455b68, x + 8, n, u, 0.2, 1.8, 18);
      }
      block(steel, 66, 6, -z, 18, 12, 74);
      for (let j = 0; j < 8; j++) {
        block(0x879397, 56.9, 4, -z - 32 + j * 9, 0.3, 7, 7);
        block(0xbde2ff, 56.8, 9, -z - 32 + j * 9, 0.3, 2, 7);
      }
      block(orange, -40, 15, -z - 30, 1, 30, 1);
      block(orange, -40, 26, -z - 36, 1, 1, 31);
      block(steel, -40, 21, -z - 49, 0.1, 10, 0.1);
    }
  }
  let zones = new Map();
  for (let c of cubes) {
    let k = c[6] > 90 ? 999 : Math.floor(-c[3] / 85);
    if (!zones.has(k)) zones.set(k, []);
    zones.get(k).push(c);
  }
  for (let cubes of zones.values()) {
    let inst = new T.InstancedMesh(
      new T.BoxGeometry(),
      new T.MeshStandardMaterial(),
      cubes.length,
    );
    let obj = new T.Object3D();
    cubes.forEach(([c, x, y, z, w, h, d, a], i) => {
      obj.position.set(x, y, z);
      obj.rotation.x = a;
      obj.scale.set(w, h, d);
      obj.updateMatrix();
      inst.setMatrixAt(i, obj.matrix);
      inst.setColorAt(i, new T.Color(c));
    });
    inst.castShadow = inst.receiveShadow = true;
    root.add(inst);
  }
  let lamp = new T.SpotLight(0xffedcc, time === 2 ? 180 : 0, 32, 0.54, 0.6);
  root.add(lamp, lamp.target);
  return {
    root,
    update(s) {
      sun.position.set(s.x - 22, 26, 12 - s.z);
      sun.target.position.set(s.x, 0, -s.z);
      lamp.position.set(s.x, 1.35, -s.z);
      lamp.target.position.set(
        s.x + 9 * Math.sin(s.dir),
        0,
        -s.z - 9 * Math.cos(s.dir),
      );
    },
  };
}
