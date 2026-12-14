import { pave, surfaces } from "./materials.js";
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
    m.material?.normalMap?.dispose();
    m.material?.roughnessMap?.dispose();
    m.material?.dispose();
  });
}
export function world(scene, park, time, surfaceIndex, eco) {
  const root = group(scene),
    port = group(root),
    studio = group(root);
  const night = time === 2,
    dusk = time === 1;
  let seed = 439,
    rand = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const sun = new T.DirectionalLight(
    [0xffe6c6, 0xffae69, 0xaccaff][time],
    night ? 0.85 : 3.1,
  );
  const skyLight = new T.HemisphereLight(
    0xdeecff,
    0xa2958d,
    night ? 0.88 : 1.75,
  );
  root.add(sun, sun.target, skyLight);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, {
    left: -10,
    right: 10,
    bottom: -10,
    top: 10,
    near: 1,
    far: 90,
  });
  sun.shadow.mapSize.set(1024, 1024);
  sun.shadow.normalBias = 0.006;
  sun.shadow.bias = -0.00015;
  const haze = new T.Color([0xffe4c4, 0xffbf93, 0x465573][time]);
  scene.fog = new T.FogExp2(haze, 0.0051);
  const sky = mesh(
    port,
    new T.SphereGeometry(365, 32, 20),
    new T.ShaderMaterial({
      side: T.BackSide,
      depthWrite: false,
      uniforms: {
        high: { value: new T.Color([0x3879a7, 0x64588c, 0x08142e][time]) },
        low: { value: haze },
        day: { value: night ? 0 : 1 },
      },
      vertexShader:
        "varying vec3 v;void main(){v=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}",
      fragmentShader: `varying vec3 v;uniform vec3 high,low;uniform float day;
float hash(vec2 p){return fract(sin(dot(p,vec2(57.13,71.73)))*43758.54);}
float noise(vec2 p){vec2 b=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(b),hash(b+vec2(1,0)),u.x),mix(hash(b+vec2(0,1)),hash(b+1.),u.x),u.y);}
void main(){
vec3 d=normalize(v);float h=max(d.y,0.);
vec3 c=mix(low,high,smoothstep(0.,.61,pow(h,.64)));
vec2 p=d.xz/(h+.026)*vec2(.92,3.8);
float f=noise(p)*.53+noise(p*2.15)*.27+noise(p*5.)*.14+noise(p*12.)*.06;
c=mix(c,mix(low,vec3(1),.6*day),smoothstep(.48,.83,f)*.74*smoothstep(.02,.2,h));
float r=distance(d,normalize(vec3(-.69,.195,-1.)));
c+=vec3(1.,.72,.4)*day*(exp(-r*6.)*.87+1.-smoothstep(.03,.034,r));
gl_FragColor=vec4(c,1.);
#include <colorspace_fragment>
}`,
    }),
  );
  sky.castShadow = false;
  const surface = paint(1024, 1024, (g) => {
    let im = g.createImageData(1024, 1024);
    for (let i = 0; i < im.data.length; i += 4) {
      let x = (i / 4) % 1024,
        y = i >> 12;
      let n =
        76 +
        rand() * 39 +
        (rand() > 0.98 ? 30 : 0) +
        5 * Math.sin(x * 0.021 + Math.cos(y * 0.02) * 2) +
        3 * Math.sin(y * 0.056 + x * 0.009);
      im.data.set([n - 6, n - 3, n, 255], i);
    }
    g.putImageData(im, 0, 0);
    for (let j = 0; j < 20; j++) {
      g.strokeStyle = "#15182138";
      g.lineWidth = rand() * 2;
      g.beginPath();
      let x = rand() * 1024,
        y = rand() * 1024;
      g.moveTo(x, y);
      for (let k = 0; k < 14; k++)
        g.lineTo((x += rand() * 14 - 5), (y += rand() * 18 - 5));
      g.stroke();
    }
    g.fillStyle = "#24232d90";
    g.fillRect(0, 0, 1024, 2);
    g.fillStyle = "#f8eed8ac";
    g.fillRect(292, 140, 8, 232);
    g.fillRect(730, 140, 8, 232);
    for (let x of [443, 490, 580]) {
      g.fillStyle = "#16182020";
      g.fillRect(x, 0, 7, 1024);
    }
    for (let r of [592, 681, 690]) {
      g.strokeStyle = "#11131a50";
      g.lineWidth = 5;
      g.beginPath();
      g.arc(45, 90, r, 0.15, 1.68);
      g.stroke();
    }
  });
  surface.wrapS = surface.wrapT = T.RepeatWrapping;
  surface.repeat.set(7, 134);
  surface.anisotropy = 4;
  function flat(parent, c, x, y, z, w, d) {
    let m = mesh(parent, new T.PlaneGeometry(w, d), c, x, y, z);
    m.rotation.x = -Math.PI / 2;
    m.castShadow = false;
    return m;
  }
  const road = flat(
    port,
    new T.MeshStandardMaterial({ map: surface, roughness: 0.83 }),
    0,
    0,
    -1030,
    112,
    2144,
  );
  const cubes = [];
  function block(c, x, y, z, w, h, d, angle = 0, roll = 0) {
    cubes.push([c, x, y, z, w, h, d, angle, roll]);
  }
  let steel = 0x343b47,
    orange = 0xf7541b,
    cream = 0xeedcb6,
    grey = 0x96948f;
  function post(x, z) {
    block(steel, x, 4.6, z, 0.11, 9.2, 0.11);
    block(steel, x + 0.68, 9.25, z, 1.54, 0.08, 0.08, 0, 0.2);
    block(0xffefd0, x + 1.54, 9.38, z, 0.62, 0.1, 0.32);
  }
  for (let [x, z, w, d] of obstacles(park)) {
    let pier = w === 2,
      crate = w === 3;
    if (pier) {
      block(grey, x, 5, -z, 2, 10, 3);
      block(steel, x, 0.64, -z, 2.1, 1.28, 3.1);
      block(orange, x, 1.35, -z, 2.12, 0.16, 3.12);
      for (let i = -1; i <= 1; i++)
        block(cream, x + i * 0.55, 0.66, 1.561 - z, 0.23, 1, 0.02, 0, -0.45);
      block(grey, x, 8.9, -z, 5.2, 1.6, 3.1);
      for (let y of [2, 5.5, 7.7]) block(0x757675, x, y, -z, 2.02, 0.04, 3.02);
      label(
        port,
        String(7 + (z - 9) / 36).padStart(2, "0"),
        x,
        3.58,
        1.51 - z,
        3.84,
        2.12,
        "#293039",
      );
      label(port, "P I E R", x, 4.69, 1.51 - z, 1.52, 0.38, "#34393b");
    } else if (crate) {
      let cc = z % 72 === 15 ? 0xb33e16 : 0x206370;
      block(cc, x, 1.5, -z, 3, 3, 12);
      for (let k = -5.8; k < 6; k += 0.43)
        block(cc, x + 1.51, 1.5, -z + k, 0.09, 2.8, 0.086);
      for (let i of [-1, -0.38, 0.38, 1])
        block(0xbab4aa, x + i, 1.5, 6.03 - z, 0.054, 2.85, 0.055);
    } else block(steel, x, 0.31, -z, w, 0.62, d);
  }
  if (park !== 2) {
    flat(port, 0x92755b, 42, 0.003, -1030, 28, 2139);
    block(grey, 16, 10, -1030, 26, 1.5, 2140);
    for (let x = 4; x <= 28; x += 2) block(steel, x, 9, -1030, 0.41, 0.8, 2140);
    block(orange, 2.95, 10.36, -1030, 0.14, 0.24, 2140);
    block(0xf1ad37, -5.7, 0.008, -1030, 0.12, 0.012, 2138);
    block(cream, -5.94, 0.008, -1030, 0.045, 0.012, 2138);
    for (let z = -35; z < 2100; z += 6) {
      let x = -9;
      block(0xbab7ab, x, 0.24, -z, 0.58, 0.48, 5.94);
      block(steel, x, 0.87, -z, 0.09, 0.96, 0.09);
      for (let y of [0.8, 1.25]) block(steel, x, y, -z, 0.076, 0.064, 6);
      block(z % 12 === 1 ? orange : cream, x + 0.3, 0.29, -z, 0.05, 0.22, 5.9);
      if ((z + 35) % 36 === 0) post(x, -z);
    }
    flat(
      port,
      new T.MeshStandardMaterial({
        color: night ? 0x182642 : 0x447e92,
        roughness: 0.26,
      }),
      -85,
      -0.95,
      -1030,
      152,
      2400,
    );
    for (let z = -40; z < 2160; z += 3) {
      let x = -13 - rand() * 63;
      block(0x98bdbf, x, -0.92, -z, rand() * 12, 0.02, 0.15);
    }
    for (let z = 0; z < 2100; z += 100) {
      block(steel, 10, 1.55, -z - 40, 6, 0.1, 10.5, Math.atan(0.32));
      for (let x of [7, 13])
        block(orange, x, 1.62, -z - 40, 0.15, 0.1, 10.5, Math.atan(0.32));
      for (let j = 0; j < 3; j++)
        for (let side of [-1, 1])
          block(
            cream,
            10 + side * 0.79,
            0.42 + j * 0.65,
            -z - 36.1 - j * 2,
            1.78,
            0.036,
            0.26,
            0.31,
            0,
          );
      for (let j = 0; j < 7; j++) {
        let y = 17 + rand() * 59,
          x = -92 - rand() * 32,
          u = -z - 15 * j;
        block(0x596573, x, y / 2, u, 16, y, 13);
        block(steel, x, y + 1.35, u, 10, 2.7, 9);
        if (j % 3 === 0) block(steel, x, y + 6, u, 0.17, 10, 0.17);
        for (let n = 2; n < y; n += 3.2) {
          let glass = night && rand() > 0.55 ? 0xffbe6c : 0x304354;
          block(glass, x + 8, n, u, 0.2, 1.86, 12.6);
          block(glass, x, n, u + 6.5, 15.7, 1.86, 0.18);
        }
        for (let k = -5; k < 6; k += 4)
          block(0x89949c, x + 8.13, y / 2, u + k, 0.18, y, 0.34);
      }
      block(steel, 66, 6, -z, 18, 12, 74);
      for (let j = 0; j < 8; j++) {
        block(0x879397, 56.9, 4, -z - 32 + j * 9, 0.3, 7, 7);
        block(0xbde2ff, 56.8, 9, -z - 32 + j * 9, 0.3, 2, 7);
      }
      // Container crane across the channel
      let cx = -53,
        u = -z - 67;
      for (let dx of [-5, 5]) {
        block(orange, cx + dx, 9, u, 1.25, 18, 1.5, 0, dx * 0.026);
        block(0x973b1d, cx + dx, 14, u, 1, 1, 14);
      }
      block(orange, cx, 18, u, 17, 2, 5);
      block(orange, cx, 26, u, 1.6, 16, 1.4);
      block(orange, cx + 4, 25, u, 39, 1.35, 1.8);
      for (let dx of [-14, 22]) {
        let a = Math.atan2(-9, dx);
        block(steel, cx + dx / 2, 29.5, u, Math.hypot(dx, 9), 0.16, 0.16, 0, a);
      }
      block(steel, cx + 19, 19, u, 0.12, 12, 0.12);
      block(orange, cx + 19, 13, u, 1.5, 1.5, 1.5);
      block(steel, cx + 1, 22.4, u, 4, 3.4, 2.9);
    }
  }
  let zones = new Map();
  for (let c of cubes) {
    let k = c[6] > 90 ? 999 : Math.floor(-c[3] / 72);
    if (!zones.has(k)) zones.set(k, []);
    zones.get(k).push(c);
  }
  for (let [zone, parts] of zones) {
    let inst = new T.InstancedMesh(
        new T.BoxGeometry(),
        new T.MeshStandardMaterial(),
        parts.length,
      ),
      obj = new T.Object3D();
    parts.forEach(([c, x, y, z, w, h, d, a, b], i) => {
      obj.position.set(x, y, z);
      obj.rotation.set(a, 0, b);
      obj.scale.set(w, h, d);
      obj.updateMatrix();
      inst.setMatrixAt(i, obj.matrix);
      inst.setColorAt(i, new T.Color(c));
    });
    inst.castShadow = inst.receiveShadow = true;
    port.add(inst);
    zones.set(zone, inst);
  }
  const track = trails(port);
  let lamp = new T.SpotLight(0xffedcc, night ? 230 : 0, 32, 0.54, 0.6);
  port.add(lamp, lamp.target);
  const bay = group(studio);
  let floor = flat(
    bay,
    new T.MeshStandardMaterial({ color: 0x454954, roughness: 0.48 }),
    0,
    -0.026,
    0,
    24,
    24,
  );
  let offset = park === 1 ? 10 : 0;
  bay.position.set(offset, 0, -0.52);
  let ring = mesh(
    bay,
    new T.CylinderGeometry(1.72, 1.76, 0.06, 88),
    0x21242a,
    0,
    -0.031,
    0,
  );
  for (let r of [1.48, 1.51, 1.69]) {
    let m = mesh(
      bay,
      new T.RingGeometry(r, r + (r > 1.6 ? 0.022 : 0.007), 96),
      new T.MeshBasicMaterial({ color: r > 1.6 ? 0xff5421 : 0x686b71 }),
      0,
      0.0001,
      0,
    );
    m.rotation.x = -1.57;
    m.castShadow = false;
  }
  if (surfaces[surfaceIndex]) {
    const lines = paint(512, 512, (g) => {
      g.fillStyle = "#ece7cfbd";
      for (let x of [146, 365]) g.fillRect(x, 70, 4, 116);
      g.fillStyle = "#201e1824";
      g.fillRect(0, 0, 512, 1);
      g.strokeStyle = "#17131235";
      g.lineWidth = 2;
      for (let r of [296, 340, 345]) {
        g.beginPath();
        g.arc(22, 45, r, 0.15, 1.68);
        g.stroke();
      }
    });
    lines.wrapS = lines.wrapT = T.RepeatWrapping;
    lines.repeat.copy(surface.repeat);
    const overlay = flat(
      port,
      new T.MeshStandardMaterial({
        map: lines,
        transparent: true,
        depthWrite: false,
        polygonOffset: true,
        polygonOffsetFactor: -1,
        polygonOffsetUnits: -1,
      }),
      0,
      0,
      -1030,
      112,
      2144,
    );
    overlay.visible = false;
    pave(root, road, ring, overlay, surfaceIndex, eco);
  }
  let wall = paint(1024, 512, (g) => {
    g.fillStyle = "#19212c";
    g.fillRect(0, 0, 1024, 512);
    g.fillStyle = "#343e4a";
    g.font = "italic 1000 382px Arial";
    g.fillText("07", 310, 380);
    g.fillStyle = "#ec4b21";
    g.fillRect(0, 404, 1024, 12);
    for (let i = 0; i < 512; i += 10) {
      g.fillStyle = "#0004";
      g.fillRect(0, i, 1024, 2);
      g.fillStyle = "#ffffff0b";
      g.fillRect(0, i + 2, 1024, 1);
    }
  });
  for (let j = 0; j < 4; j++) {
    let side = group(bay);
    side.rotation.y = (j * Math.PI) / 2 + 0.92;
    let shutter = mesh(side, new T.PlaneGeometry(10, 5), wall, 0, 2.5, -5);
    shutter.castShadow = false;
    for (let x of [-3, 3]) {
      box(side, steel, x, 2.5, -4.82, 0.38, 5, 0.36);
      box(
        side,
        new T.MeshBasicMaterial({ color: 0xfff4e3 }),
        x,
        2.25,
        -4.63,
        0.081,
        3.8,
        0.038,
      );
    }
    box(
      side,
      new T.MeshBasicMaterial({ color: 0xf0faff }),
      0,
      0.14,
      -4.8,
      5.6,
      0.035,
      0.02,
    );
  }
  let rim = new T.PointLight(0xff5d26, 18, 8);
  rim.position.set(offset - 1.6, 2, -2.36);
  studio.add(rim);
  let soft = new T.PointLight(0xd2edff, 13, 7);
  soft.position.set(offset + 1.6, 2.45, 1.3);
  studio.add(soft);
  return {
    root,
    update(s, garage) {
      track(s);
      studio.visible = garage;
      port.visible = !garage;
      for (let [zone, inst] of zones)
        inst.visible = zone === 999 || Math.abs((zone + 0.5) * 72 - s.z) < 255;
      sky.position.set(s.x, 0, -s.z);
      sun.position.set(s.x - 23, garage ? 33 : 15, -10 - s.z);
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
// Fixed pools keep skid marks in world coordinates through camera switches.
function trails(parent) {
  const trail = new T.InstancedMesh(
    new T.PlaneGeometry(1, 1),
    new T.MeshBasicMaterial({
      transparent: true,
      opacity: 0.43,
      depthWrite: false,
      color: 0x110e0c,
    }),
    192,
  );
  trail.count = 0;
  trail.frustumCulled = false;
  parent.add(trail);
  const transform = new T.Object3D();
  let last = null,
    cursor = 0,
    clock = 0,
    emit = 0;
  const cloud = paint(64, 64, (g) => {
    let d = g.createRadialGradient(32, 32, 1, 32, 32, 32);
    d.addColorStop(0, "#fff");
    d.addColorStop(1, "#fff0");
    g.fillStyle = d;
    g.fillRect(0, 0, 64, 64);
  });
  const smoke = Array.from({ length: 18 }, () => {
    const puff = new T.Sprite(
      new T.SpriteMaterial({
        map: cloud,
        transparent: true,
        depthWrite: false,
      }),
    );
    puff.visible = false;
    parent.add(puff);
    return puff;
  });
  return (s) => {
    let elapsed = s.t - clock;
    clock = s.t;
    if (elapsed < 0 || !s.t) {
      last = null;
      emit = 0;
      trail.count = cursor = 0;
      for (let p of smoke) p.visible = false;
    }
    if (elapsed <= 0) return;
    for (let p of smoke)
      if (p.visible) {
        p.material.opacity -= elapsed * 0.54;
        p.position.y += elapsed * 0.52;
        p.position.x += elapsed * p.userData.drift;
        p.scale.addScalar(elapsed * 1.35);
        if (p.material.opacity <= 0) p.visible = false;
      }
    const dirt = s.park !== 2 && s.x > 28,
      slip = Math.abs(s.slip || 0);
    if (s.air || s.y > 0.01 || s.v < 2 || s.fall) {
      last = null;
      return;
    }
    if ((s.pressure > 0.68 || slip > 0.062 || dirt) && s.t - emit > 0.045) {
      const puff = smoke.find((p) => !p.visible);
      if (puff) {
        emit = s.t;
        puff.visible = true;
        puff.position.set(s.x, 0.055, -s.z);
        puff.scale.setScalar(0.28);
        puff.userData.drift = Math.sin(s.t * 41) * 0.38;
        puff.material.opacity = dirt ? 0.34 : 0.24;
        puff.material.color.setHex(dirt ? 0xbda381 : 0xb8bdc6);
      }
    }
    if (last && (slip > 0.065 || s.pressure > 0.74)) {
      let dx = s.x - last.x,
        dz = s.z - last.z,
        len = Math.hypot(dx, dz);
      if (len > 0.01 && len < 4) {
        transform.position.set(s.x - dx / 2, 0.016, -s.z + dz / 2);
        transform.rotation.set(-Math.PI / 2, -Math.atan2(dx, dz), 0, "YXZ");
        transform.scale.set(0.09 + 0.08 * Math.abs(s.lean), len + 0.028, 1);
        transform.updateMatrix();
        trail.setMatrixAt(cursor, transform.matrix);
        cursor = (cursor + 1) % 192;
        trail.count = Math.min(192, trail.count + 1);
        trail.instanceMatrix.needsUpdate = true;
      }
    }
    last = { x: s.x, z: s.z };
  };
}
