import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
// Batch only rigid subassemblies with the same finish. Posed limbs and displays stay live.
function batch(node) {
  const buckets = new Map();
  for (const m of node.children) {
    if (
      !m.isMesh ||
      m.material.map ||
      m.children.length ||
      !m.material.isMeshStandardMaterial
    )
      continue;
    const c = m.material,
      key = [c.color.getHex(), c.roughness, c.metalness].join("/");
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(m);
  }
  for (let list of buckets.values()) {
    if (list.length < 2) continue;
    let parts = list.map((m) => {
      m.updateMatrix();
      const g = m.geometry.index ? m.geometry.toNonIndexed() : m.geometry;
      return g.applyMatrix4(m.matrix);
    });
    const merged = mergeGeometries(parts);
    mesh(node, merged, list[0].material);
    list.forEach((m) => {
      m.removeFromParent();
      m.geometry.dispose();
    });
    parts.forEach((g) => g.dispose());
  }
}
import * as T from "three";
import {
  V,
  group,
  paint,
  mesh,
  bar,
  box,
  oval,
  align,
  label,
} from "./world.js";
import { speed } from "./ride.js";
export function model(scene, b, o) {
  const root = group(scene),
    frame = group(root),
    { l, h, r, f, ev } = b;
  let black = 0x141519,
    rubber = 0x1e1e21,
    white = 0xf5f3ed,
    red = 0xe42513,
    alloy = new T.MeshStandardMaterial({
      color: 0xbac0c2,
      roughness: 0.36,
      metalness: 0.48,
    });
  let { top, pants, gloves, helmet, rims, shoes, body } = o;

  // Side profiles use local longitudinal and vertical coordinates.
  function fairing(parent, c, x, depth, points, edge = 0.005) {
    const shape = new T.Shape(points.map(([z, y]) => new T.Vector2(-z, y)));
    const g = new T.ExtrudeGeometry(shape, {
      depth,
      bevelSegments: 2,
      steps: 1,
      bevelThickness: edge,
      bevelSize: edge,
    });
    g.rotateY(Math.PI / 2);
    return mesh(parent, g, c, x - depth * 0.5);
  }
  const graphite = new T.MeshStandardMaterial({
    color: 0x303743,
    metalness: 0.36,
    roughness: 0.36,
  });
  const lacquer = new T.MeshStandardMaterial({
    color: body,
    roughness: 0.29,
    metalness: 0.14,
  });
  function pipe(parent, color, size, points) {
    return mesh(
      parent,
      new T.TubeGeometry(
        new T.CatmullRomCurve3(points.map((q) => V(...q))),
        22,
        size,
        8,
      ),
      color,
    );
  }

  let wheels = [r, f].map((radius, j) => {
    let a = group(root, 0, radius, -l * j),
      t = b.id === "sm" ? 0.078 : 0.058;
    function hoop(c, R, tube) {
      mesh(a, new T.TorusGeometry(R, tube, 10, 52), c).rotation.y = Math.PI / 2;
    }
    hoop(rubber, radius - t, t);
    hoop(graphite, radius - 2 * t, 0.021);
    hoop(rims, radius - 2 * t + 0.009, 0.014);
    for (let sign of [-1, 1]) {
      let hoop = mesh(
        a,
        new T.TorusGeometry(radius - 2 * t + 0.013, 0.005, 6, 40),
        alloy,
        sign * 0.017,
        0,
        0,
      );
      hoop.rotation.y = 1.57;
    }
    hoop(alloy, 0.096, 0.011);
    bar(a, alloy, 0.038, [-0.115, 0, 0], [0.115, 0, 0]);
    for (let i = 0; i < 32; i++) {
      let theta = (i * Math.PI) / 16,
        u = Math.sin(theta),
        v = Math.cos(theta);
      bar(
        a,
        alloy,
        0.003,
        [0.025 * (i % 2 ? 1 : -1), 0, 0],
        [0, u * (radius - 2 * t), v * (radius - 2 * t)],
      );
      if (b.id !== "sm")
        box(
          a,
          black,
          (i % 2 ? 1 : -1) * 0.012,
          u * (radius - 0.009),
          v * (radius - 0.009),
          0.082,
          0.026,
          0.037,
        ).rotation.x = -theta;
    }
    bar(a, alloy, 0.085, [0.058, 0, 0], [0.064, 0, 0]);
    if (!j) bar(a, 0x53504a, 0.107, [-0.081, 0, 0], [-0.074, 0, 0]);
    return a;
  });
  for (let side of [-1, 1]) {
    let x = side * 0.095;
    fairing(frame, graphite, x, 0.036, [
      [0.036, r - 0.026],
      [-0.04, r - 0.036],
      [-0.64, 0.384],
      [-0.61, 0.491],
      [-0.34, 0.425],
      [0.036, r + 0.028],
    ]);
    bar(frame, alloy, 0.013, [x * 1.22, r, 0], [x * 1.22, 0.435, -0.57]);
    for (let [z, y] of [
      [0, r],
      [-0.61, 0.44],
    ])
      bar(frame, alloy, 0.027, [x, y, z], [x * 1.42, y, z]);
    bar(frame, body, 0.034, [x, f + 0.052, -l + 0.019], [x, 0.56, -l + 0.09]);
    bar(
      frame,
      graphite,
      0.036,
      [x, 0.61, -l + 0.122],
      [x, h + 0.165, -l + 0.211],
    );
    for (let y of [h + 0.1, h + 0.16])
      bar(frame, alloy, 0.041, [x, y, -l + 0.191], [x, y + 0.018, -l + 0.199]);
    bar(
      frame,
      body,
      b.id === "pit190" ? 0.039 : 0.024,
      [x, 0.4, -0.54],
      [x, h, -l + 0.16],
    );
    bar(frame, black, 0.026, [x, 0.4, -0.54], [x, h, 0.04]);
    bar(frame, alloy, 0.024, [x, f, -l], [x, h + 0.19, -l + 0.21]);
    bar(frame, 0x413d38, 0.033, [x, 0.58, -l + 0.1], [x, h + 0.18, -l + 0.21]);
    bar(frame, black, 0.018, [0, 0.34, -0.53], [side * 0.21, 0.34, -0.53]);
  }
  for (let y of [-0.095, 0.095])
    bar(
      frame,
      0x706443,
      0.011,
      [-0.083, r + y, 0],
      [-0.083, 0.435 + y * 0.5, -0.59],
    );
  box(frame, red, 0.08, r + 0.09, -0.05, 0.05, 0.083, 0.061, 0.012);
  for (let i = 0; i < 8; i++)
    mesh(
      frame,
      new T.TorusGeometry(0.053, 0.011, 7, 14),
      red,
      0,
      0.45 + i * 0.034,
      -0.34 + i * 0.015,
    ).rotation.x = 1.57;
  if (ev) {
    box(
      frame,
      0x30373b,
      0,
      h - 0.19,
      -l * 0.56,
      0.23,
      b.id === "light" ? 0.37 : 0.46,
      0.31,
      0.05,
    ).rotation.x = -0.32;
    bar(frame, black, 0.13, [-0.135, 0.425, -0.54], [0.135, 0.425, -0.54]);
  } else {
    bar(frame, alloy, 0.142, [-0.14, 0.456, -0.61], [0.14, 0.456, -0.61]);
    for (let y = 0.46; y < h - 0.06; y += 0.03)
      box(frame, 0x45464a, 0, y, -0.77, 0.254, 0.02, 0.17);
    pipe(frame, 0x80654e, 0.023, [
      [0.09, 0.49, -0.8],
      [0.135, 0.391, -0.857],
      [0.146, 0.34, -0.67],
      [0.13, h - 0.155, -0.39],
    ]);
    let base = V(0.147, h - 0.16, -0.37),
      end = V(0.147, h - 0.036, 0.21);
    for (let [a, z, r1, r2, c] of [
      [0, 0.22, 0.022, 0.054, graphite],
      [0.21, 0.86, 0.06, 0.06, alloy],
      [0.28, 0.32, 0.063, 0.063, graphite],
      [0.74, 0.78, 0.063, 0.063, graphite],
      [0.86, 0.97, 0.061, 0.041, graphite],
      [0.971, 1, 0.04, 0.04, alloy],
      [1, 1.005, 0.03, 0.03, black],
    ]) {
      let at = (k) => base.clone().lerp(end, k).toArray();
      bar(frame, c, r1, at(a), at(z), r2);
    }
  }
  const tail = ev ? 0.156 : 0.23;
  fairing(
    frame,
    lacquer,
    0,
    0.169,
    [
      [tail, h + 0.038],
      [tail - 0.014, h + 0.061],
      [-0.21, h + 0.034],
      [-0.83, h + 0.077],
      [-0.78, h - 0.075],
      [-0.22, h - 0.057],
    ],
    0.012,
  );
  fairing(
    frame,
    black,
    0,
    0.168,
    [
      [0.027, h + 0.057],
      [-0.15, h + 0.089],
      [-0.48, h + 0.066],
      [-l + 0.35, h + 0.124],
      [-l + 0.33, h + 0.024],
      [-0.18, h + 0.011],
    ],
    0.014,
  );
  fairing(
    frame,
    lacquer,
    0,
    0.218,
    [
      [-l + 0.18, h + 0.126],
      [-l + 0.39, h + 0.118],
      [-0.57, h + 0.026],
      [-0.58, h - 0.066],
      [-l + 0.32, h - 0.14],
    ],
    0.017,
  );
  for (let side of [-1, 1]) {
    const x = 0.125 * side;
    fairing(frame, graphite, x, 0.012, [
      [-0.085, h + 0.021],
      [-0.394, h + 0.039],
      [-0.606, h - 0.041],
      [-0.375, h - 0.148],
      [-0.19, h - 0.073],
    ]);
    fairing(frame, lacquer, x * 1.07, 0.009, [
      [-l + 0.162, h + 0.106],
      [-l + 0.317, h + 0.137],
      [-l + 0.575, h + 0.026],
      [-l + 0.347, h - 0.173],
      [-l + 0.204, h - 0.068],
    ]);
    fairing(
      frame,
      white,
      x * 1.15,
      0.003,
      [
        [-l + 0.176, h + 0.084],
        [-l + 0.325, h + 0.118],
        [-l + 0.499, h + 0.026],
        [-l + 0.304, h + 0.086],
      ],
      0.001,
    );
    fairing(
      frame,
      black,
      x * 1.15,
      0.003,
      [
        [-l + 0.197, h + 0.065],
        [-l + 0.301, h + 0.071],
        [-l + 0.458, h + 0.01],
        [-l + 0.275, h + 0.022],
      ],
      0.001,
    );
    let num = label(frame, o.number, x * 1.08, h - 0.039, -0.295, 0.28, 0.132);
    num.rotation.y = (side * Math.PI) / 2;
    bar(frame, graphite, 0.103, [x, 0.43, -0.606], [x * 1.25, 0.43, -0.606]);
    bar(frame, alloy, 0.057, [x * 1.25, 0.43, -0.606], [x * 1.3, 0.43, -0.606]);
    for (let j = 0; j < 7; j++) {
      let y = 0.43 + 0.081 * Math.cos(j * 0.898),
        z = -0.606 + 0.081 * Math.sin(j * 0.898);
      bar(frame, alloy, 0.008, [x * 1.25, y, z], [x * 1.3, y, z]);
    }
  }
  fairing(frame, lacquer, 0, 0.146, [
    [-l + 0.25, h - 0.085],
    [-l, h - 0.051],
    [-l - 0.33, h + 0.006],
    [-l - 0.365, h - 0.016],
    [-l - 0.04, h - 0.106],
    [-l + 0.21, h - 0.13],
  ]);
  box(frame, black, 0, h - 0.021, tail, 0.177, 0.104, 0.033, 0.014);
  label(frame, o.number, 0, h - 0.023, tail + 0.018, 0.301, 0.104);
  box(
    frame,
    new T.MeshBasicMaterial({ color: 0xff3211 }),
    0,
    h + 0.037,
    tail + 0.01,
    0.145,
    0.013,
    0.024,
  );

  const bars = group(frame, 0, h + 0.245, -l + 0.235);
  let dash = paint(512, 192, () => {}),
    last = "";
  let screen = group(bars, 0, 0.115, -0.101);
  screen.rotation.x = -0.65;
  box(screen, black, 0, 0, 0, 0.246, 0.109, 0.04, 0.018);
  mesh(
    screen,
    new T.PlaneGeometry(0.225, 0.089),
    new T.MeshBasicMaterial({ map: dash }),
    0,
    0,
    0.021,
  );
  bar(bars, alloy, 0.012, [-0.26, 0.068, 0], [0.26, 0.068, 0]);
  bar(bars, black, 0.046, [-0.137, 0.068, 0], [0.137, 0.068, 0]);
  for (let side of [-1, 1]) {
    const x = (a) => side * a;
    bar(bars, alloy, 0.018, [0, -0.045, 0], [x(0.145), -0.045, 0]);
    bar(bars, alloy, 0.018, [x(0.145), -0.045, 0], [x(0.249), 0.068, 0]);
    bar(bars, black, 0.022, [x(0.24), 0.068, 0], [x(0.43), 0.068, 0]);
    for (let t of [0.128, 0.263, 0.422])
      bar(
        bars,
        red,
        t < 0.2 ? 0.047 : 0.027,
        [x(t), 0.068, 0],
        [x(t + 0.006), 0.068, 0],
      );
    box(bars, black, x(0.086), -0.038, 0, 0.048, 0.077, 0.066, 0.01);
    oval(bars, alloy, x(0.086), 0.003, 0, 0.011, 0.008, 0.011);

    pipe(bars, alloy, 0.007, [
      [x(0.223), 0.066, 0],
      [x(0.247), 0.077, -0.076],
      [x(0.384), 0.081, -0.09],
      [x(0.445), 0.084, -0.074],
    ]);
    oval(bars, alloy, x(0.445), 0.084, -0.074, 0.011, 0.011, 0.011);
    for (let t of [0.151, 0.232, 0.262]) {
      bar(bars, graphite, 0.031, [x(t), 0.068, 0], [x(t + 0.021), 0.068, 0]);
      bar(bars, alloy, 0.007, [x(t + 0.01), 0.089, 0], [x(t + 0.01), 0.105, 0]);
    }
    box(bars, black, x(0.226), 0.092, 0.003, 0.054, 0.047, 0.061, 0.007);
    box(
      bars,
      side > 0 ? red : 0x6d7785,
      x(0.226),
      0.115,
      0.009,
      0.031,
      0.011,
      0.032,
      0.004,
    );
    for (let j = 0; j < 4; j++)
      bar(
        bars,
        graphite,
        0.023,
        [x(0.38 + j * 0.012), 0.068, 0],
        [x(0.384 + j * 0.012), 0.068, 0],
      );

    mesh(
      bars,
      new T.TubeGeometry(
        new T.CatmullRomCurve3([
          V(x(0.25), 0.068, 0),
          V(x(0.158), side > 0 ? 0.19 : 0.146, -0.063),
          V(x(0.05), 0.13, -0.17),
          V(0, -0.2, -0.18),
        ]),
        24,
        0.004,
        6,
      ),
      black,
    );
  }
  const trunk = group(frame),
    size = o.rider ? 1.06 : 1;
  trunk.scale.setScalar(size);
  oval(trunk, pants, 0, 0.016, 0, 0.188, 0.139, 0.174);
  let torso = mesh(
    trunk,
    new T.LatheGeometry(
      [
        [0.16, 0.015],
        [0.198, 0.055],
        [0.198, 0.077],
        [0.208, 0.09],
        [0.202, 0.12],
        [0.222, 0.208],
        [0.232, 0.376],
        [0.243, 0.465],
        [0.207, 0.522],
        [0.12, 0.555],
        [0, 0.57],
      ].map((a) => new T.Vector2(...a)),
      36,
    ),
    top,
  );
  torso.scale.z = 0.72;

  const logo = paint(512, 128, (g) => {
    g.fillStyle = "white";
    g.font = "bold 83px Georgia";
    g.textAlign = "center";
    g.fillText("Palm Angels", 256, 88, 498);
  });
  const back = new T.CylinderGeometry(
    0.235,
    0.231,
    0.118,
    36,
    1,
    true,
    -0.94,
    1.88,
  );
  let print = mesh(
    trunk,
    back,
    new T.MeshBasicMaterial({
      map: logo,
      transparent: true,
      depthWrite: false,
    }),
    0,
    0.327,
    0,
  );
  print.scale.z = 0.724;
  for (let j = 0; j < 4; j++) {
    let y = 0.097 + j * 0.025;
    pipe(trunk, top, 0.009, [
      [-0.154, y, 0.094],
      [-0.07, y + 0.012, 0.145],
      [0.036, y, 0.151],
      [0.157, y + 0.033, 0.104],
    ]);
  }

  oval(trunk, top, 0, 0.477, 0.108, 0.188, 0.102, 0.107);
  let hood = mesh(
    trunk,
    new T.TorusGeometry(0.155, 0.045, 12, 30),
    top,
    0,
    0.491,
    0.066,
  );
  hood.rotation.x = 1.18;
  let head = group(trunk, 0, 0.686, -0.047);

  oval(head, graphite, 0, -0.015, 0, 0.149, 0.158, 0.181);
  oval(head, helmet, 0, 0.035, 0.008, 0.158, 0.151, 0.185);
  oval(head, black, 0, 0.004, -0.128, 0.162, 0.083, 0.086);
  for (let sign of [-1, 1]) {
    let X = (x) => sign * x;
    fairing(
      head,
      helmet,
      X(0.121),
      0.031,
      [
        [0.102, 0.021],
        [0.068, -0.095],
        [-0.196, -0.125],
        [-0.235, -0.07],
        [-0.143, -0.06],
        [-0.056, -0.026],
        [-0.04, 0.081],
      ],
      0.008,
    );
    fairing(head, graphite, X(0.145), 0.009, [
      [0.065, 0.017],
      [0.038, -0.049],
      [-0.166, -0.107],
      [-0.1, -0.068],
      [-0.028, -0.012],
    ]);
    fairing(head, black, X(0.154), 0.008, [
      [0.049, 0.012],
      [-0.034, 0.021],
      [-0.096, 0.101],
      [-0.158, 0.085],
      [-0.114, 0.011],
      [-0.102, -0.024],
      [-0.001, -0.029],
    ]);
    bar(
      head,
      alloy,
      0.016,
      [X(0.145), 0.041, -0.052],
      [X(0.165), 0.041, -0.052],
    );
    pipe(head, graphite, 0.014, [
      [X(0.114), 0.091, -0.118],
      [X(0.076), 0.157, -0.061],
      [X(0.056), 0.168, 0.069],
      [X(0.043), 0.121, 0.158],
    ]);
    pipe(head, red, 0.006, [
      [X(0.104), 0.082, 0.139],
      [X(0.064), 0.055, 0.178],
      [0, 0.044, 0.194],
    ]);
    pipe(head, graphite, 0.012, [
      [X(0.101), 0.05, 0.148],
      [X(0.059), 0.017, 0.18],
      [0, 0.006, 0.19],
    ]);
  }
  box(head, helmet, 0, -0.096, -0.192, 0.229, 0.074, 0.091, 0.028);
  box(head, graphite, 0, -0.084, -0.236, 0.141, 0.044, 0.017, 0.007);
  fairing(
    head,
    helmet,
    0,
    0.305,
    [
      [-0.048, 0.127],
      [-0.12, 0.148],
      [-0.276, 0.098],
      [-0.278, 0.086],
      [-0.105, 0.111],
    ],
    0.007,
  );
  box(head, graphite, 0, 0.024, 0.193, 0.055, 0.022, 0.006, 0.003);

  function limb(c, r1, r2, stripes) {
    let node = group(frame);
    let cloth = mesh(
      node,
      new T.LatheGeometry(
        [
          [0, -0.56],
          [r1 * 0.84, -0.51],
          [r1, -0.38],
          [r1 * 0.96, -0.1],
          [r1, 0.055],
          [r1 * 0.95, 0.105],
          [r1, 0.155],
          [r2, 0.46],
          [r2 * 0.87, 0.53],
          [0, 0.57],
        ].map((a) => new T.Vector2(...a)),
        24,
      ),
      c,
    );
    let lines = Array.from({ length: stripes }, () =>
      bar(node, white, 0.01, [0, 0, 0], [0, 1, 0]),
    );
    return (a, b, side) => {
      align(node, a, b);
      let axis = b.clone().sub(a).normalize(),
        outside = V(side * 0.72, 1.3, 1);
      outside.addScaledVector(axis, -outside.dot(axis)).normalize();
      let across = V().crossVectors(axis, outside);
      let inv = node.quaternion.clone().invert();
      lines.forEach((line, i) => {
        let normal = outside
          .clone()
          .multiplyScalar(1.015)
          .addScaledVector(across, stripes === 1 ? 0 : (i - 0.5) * 0.57)
          .applyQuaternion(inv);
        let pos = (r, y) => V(normal.x * r, y, normal.z * r);
        align(line, pos(r1, -0.5), pos(r2, 0.5));
      });
    };
  }
  // Fixed topology. UV columns follow the same two stripes through the elbow.
  function sleeve(side) {
    const rings = 24,
      cols = 32,
      geometry = new T.PlaneGeometry(1, 1, cols, rings);
    const map = paint(512, 32, (g) => {
      g.fillStyle = top;
      g.fillRect(0, 0, 512, 32);
      g.fillStyle = "#fff";
      for (let x of [216, 272]) g.fillRect(x, 0, 24, 32);
    });
    const tube = mesh(frame, geometry, map);
    tube.material.side = T.DoubleSide;
    tube.frustumCulled = false;
    let curve = new T.CatmullRomCurve3([V(), V(), V()]),
      pos = geometry.attributes.position;
    return (a, b, c) => {
      curve.points[0] = a;
      curve.points[1] = b;
      curve.points[2] = c;
      let normal = V(0.25 * side, 0.4, 1.5),
        radial = V();
      for (let j = 0; j <= rings; j++) {
        const t = j / rings,
          point = curve.getPoint(t),
          axis = curve.getTangent(t);
        normal.lerp(
          V(side * (0.3 - 0.47 * t), 0.4 + 1.4 * t, 1.5 - 1.3 * t),
          0.38,
        );
        normal.addScaledVector(axis, -axis.dot(normal)).normalize();
        let across = V().crossVectors(normal, axis);
        let r =
          (0.094 -
            0.039 * t +
            0.004 * Math.sin(42 * t) * Math.sin(Math.PI * t)) *
          (j === 0 || j === rings ? 0.64 : 1);
        for (let k = 0; k <= cols; k++) {
          let ang = (k / cols - 0.5) * Math.PI * 2;
          radial
            .copy(point)
            .addScaledVector(normal, r * Math.cos(ang))
            .addScaledVector(across, r * Math.sin(ang));
          pos.setXYZ(j * (cols + 1) + k, radial.x, radial.y, radial.z);
        }
      }
      pos.needsUpdate = true;
      geometry.computeVertexNormals();
    };
  }
  let limbs = [-1, 1].map((side) => {
    let arm = sleeve(side),
      thigh = limb(pants, 0.099, 0.083, 1),
      shin = limb(pants, 0.084, 0.057, 1);
    let hand = group(frame),
      shoe = group(frame);
    oval(hand, gloves, 0, 0.024, 0.018, 0.062, 0.032, 0.054);
    let fingers = [];
    for (let j = 0; j < 4; j++) {
      let x = (j - 1.5) * 0.026;
      let finger = group(hand, x, 0.034, -0.006);
      fingers.push(finger);
      oval(finger, gloves, 0, -0.014, -0.023, 0.014, 0.026, 0.017);
      oval(finger, gloves, 0, -0.043, -0.021, 0.013, 0.024, 0.015);
    }
    oval(hand, gloves, -side * 0.042, -0.015, 0.026, 0.021, 0.017, 0.041);

    box(hand, graphite, 0, 0.049, 0.016, 0.105, 0.018, 0.062, 0.009);
    for (let j = 0; j < 4; j++)
      oval(hand, black, (j - 1.5) * 0.024, 0.058, -0.003, 0.011, 0.007, 0.015);
    for (let j = 0; j < 3; j++)
      box(
        hand,
        white,
        (j - 1) * 0.018,
        0.059,
        0.03,
        0.008,
        0.002,
        0.023,
      ).rotation.y = -0.45;
    box(hand, red, 0, 0.042, 0.058, 0.068, 0.015, 0.013, 0.006);

    box(shoe, shoes, 0, 0.05, -0.05, 0.131, 0.126, 0.248, 0.053);
    box(shoe, white, 0, 0, -0.05, 0.137, 0.037, 0.253, 0.018);
    return (s, p, hip) => {
      let shoulder = trunk.localToWorld(V(side * 0.208, 0.45, 0));
      frame.worldToLocal(shoulder);
      let target = frame.worldToLocal(
        bars.localToWorld(V(side * 0.35, 0.068, 0)),
      );
      let free = p[4] + p[side === 1 ? 2 : 3];
      target.lerp(
        shoulder.clone().add(V(side * 0.63, 0.14 + free * 0.06, 0)),
        free,
      );
      let elbow = shoulder
        .clone()
        .lerp(target, 0.5)
        .add(
          V(
            side * 0.145,
            -0.082 + (s.impact || 0) * 0.05,
            0.095,
          ).multiplyScalar(1 - free * 0.85),
        );
      target.y += free * 0.04 * Math.sin(s.t * 4);
      arm(shoulder, elbow, target);
      hand.position.copy(target);

      hand.rotation.set(
        side > 0 ? -s.gas * 0.43 : 0,
        bars.rotation.y,
        side * free * 1.25,
      );
      fingers.forEach((f, i) => (f.rotation.x = i < 2 ? s.pressure * 0.88 : 0));
      let start = hip.clone().add(V(side * 0.111, 0, 0)),
        foot = V(side * 0.175, 0.369, -0.53),
        knee = V(side * 0.202, h - 0.16, -0.805);
      let kneel = side === 1 ? p[6] : 0;
      knee.y -= (s.impact || 0) * 0.05;
      knee.y += kneel * 0.29 + p[5] * 0.078;
      foot.lerp(V(0.105, h + 0.19, 0.063), kneel);
      knee.lerp(V(0.075, h + 0.153, -0.406), kneel);
      let can = p[9] - p[8],
        stretch = p[7] + Math.abs(can) + p[10] + p[11];
      if (stretch) {
        let end = V(
          (side * 0.894 * p[7] + can * 0.81 + side * 0.176 * (p[10] + p[11])) /
            stretch,
          hip.y - 0.04 + (p[11] * 0.21 - p[10] * 0.16) / stretch,
          hip.z +
            (0.825 * p[11] - 0.84 * p[10] - 0.19 * Math.abs(can)) / stretch,
        );
        foot.lerp(end, stretch);
        if (can * side < 0) foot.y += 0.46 * Math.sin(Math.PI * stretch);
        knee.lerp(
          start
            .clone()
            .lerp(end, 0.51)
            .add(V(0, 0.067, 0)),
          stretch,
        );
      }
      thigh(start, knee, side);
      shin(knee, foot, side);
      shoe.position.copy(foot);
      shoe.rotation.x = p[11] * 1.3 + p[10] * 0.65;
    };
  });
  for (let n of [...wheels, head, bars, frame]) batch(n);
  let contact = mesh(
    scene,
    new T.PlaneGeometry(0.84, 2.4),
    new T.MeshBasicMaterial({
      transparent: true,
      depthWrite: false,
      map: paint(128, 128, (g) => {
        let a = g.createRadialGradient(64, 64, 2, 64, 64, 64);
        a.addColorStop(0, "#000d");
        a.addColorStop(1, "#0000");
        g.fillStyle = a;
        g.fillRect(0, 0, 128, 128);
      }),
    }),
  );
  contact.rotation.order = "YXZ";
  contact.rotation.x = -Math.PI / 2;
  contact.castShadow = false;
  let pads = [0, l].map((z) => {
    let pad = mesh(
      contact,
      new T.PlaneGeometry(0.31, 0.52),
      contact.material,
      0,
      z - 0.42,
      0.002,
    );
    pad.castShadow = false;
    return pad;
  });
  return {
    root,
    contact,
    head,
    bars,
    update(s, eye) {
      let p = s.pose;
      root.position.set(s.x, s.y + r, -s.z);
      root.rotation.set(
        s.pitch + s.slope,
        -s.dir,
        -s.lean - (s.fall ? 1.32 : 0),
        "YXZ",
      );
      frame.position.y = -r - s.shock + 0.032;
      frame.rotation.x = (s.shock - s.fork) / l;
      wheels[0].position.y = 0;
      wheels[1].position.y = f - r;
      wheels[0].rotation.x = -s.rear;
      wheels[1].rotation.set(-s.front, -s.steer * 0.27, 0, "YXZ");
      bars.rotation.y = -s.steer * 0.27;
      trunk.visible = !eye;
      let hip = V(
        0.048 * s.lean + 0.07 * (p[9] - p[8]),
        h +
          0.154 -
          (s.impact || 0) * 0.036 +
          0.216 * p[5] +
          0.135 * p[6] +
          0.156 * p[11],
        -0.407 + 0.072 * s.pitch + 0.384 * p[11] - 0.082 * p[5],
      );
      trunk.position.copy(hip);
      trunk.rotation.x =
        -0.276 - 0.12 * s.pressure - 1.1 * p[11] + s.pitch * 0.28;
      trunk.rotation.z =
        s.lean * 0.18 + 0.025 * Math.sin(s.t * 3) * Math.min(1, s.v / 20);
      head.rotation.y = -s.steer * 0.24;
      head.rotation.x = 0.226 - s.pitch * 0.42;
      limbs.forEach((fn) => fn(s, p, hip));
      pads[1].visible = s.pitch < 0.04;
      contact.visible = !s.air && !s.slope;
      contact.position.set(
        s.x + 0.42 * Math.sin(s.dir),
        0.008,
        -s.z - 0.42 * Math.cos(s.dir),
      );
      contact.rotation.y = -s.dir;
      let km = speed(s),
        ratio = km / b.max,
        gear = Math.min(5, 1 + Math.floor(ratio * 5)),
        str = ev ? "S  " + Math.round(s.battery) + "%" : "G " + gear;
      if (last !== km + str) {
        last = km + str;
        let g = dash.image.getContext("2d");
        g.fillStyle = "#131b21";
        g.fillRect(0, 0, 512, 192);
        g.fillStyle = "#efffff";
        g.font = "italic 900 133px Arial";
        g.fillText(km, 22, 157);
        g.font = "bold 52px Arial";
        g.fillText(str, 268, 114, 225);
        g.font = "32px Arial";
        g.fillText("KM/H", 272, 158);
        g.fillStyle = "#ff5a20";
        g.fillRect(
          14,
          12,
          484 * (ev ? ratio : 0.18 + 0.81 * (5 * ratio - gear + 1)),
          18,
        );
        dash.needsUpdate = true;
      }
    },
  };
}
