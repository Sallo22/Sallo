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
  let wheels = [r, f].map((radius, j) => {
    let a = group(root, 0, radius, -l * j),
      t = b.id === "sm" ? 0.078 : 0.058;
    function hoop(c, R, tube) {
      mesh(a, new T.TorusGeometry(R, tube, 10, 52), c).rotation.y = Math.PI / 2;
    }
    hoop(rubber, radius - t, t);
    hoop(rims, radius - 2 * t, 0.018);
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
          0.104,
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
    bar(frame, alloy, 0.032, [x, r, 0], [x, 0.44, -0.61]);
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
    bar(frame, alloy, 0.071, [0.15, h - 0.15, -0.39], [0.15, h - 0.043, 0.19]);
    bar(frame, black, 0.047, [0.15, h - 0.043, 0.19], [0.15, h - 0.039, 0.204]);
  }
  box(
    frame,
    body,
    0,
    h - 0.02,
    -0.31,
    ev ? 0.18 : 0.228,
    0.104,
    ev ? 0.86 : 1.04,
    0.048,
  ).rotation.x = 0.109;
  box(frame, black, 0, h + 0.033, -0.44, 0.207, 0.097, 0.72, 0.041);
  box(
    frame,
    body,
    0,
    h - 0.03,
    -l + 0.36,
    0.288,
    0.29,
    0.41,
    0.068,
  ).rotation.x = -0.32;
  box(frame, body, 0, h - 0.174, -l, 0.156, 0.044, 0.58, 0.021);
  box(frame, black, 0, h - 0.06, 0.218, 0.181, 0.1, 0.036, 0.012);
  label(frame, o.number, 0, h - 0.06, 0.239, 0.31, 0.106);
  const bars = group(frame, 0, h + 0.245, -l + 0.235);
  let dash = paint(512, 192, () => {}),
    last = "";
  let screen = group(bars, 0, 0.08, -0.097);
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
    bar(bars, alloy, 0.008, [x(0.235), 0.072, 0], [x(0.415), 0.075, -0.084]);
    mesh(
      bars,
      new T.TubeGeometry(
        new T.CatmullRomCurve3([
          V(x(0.25), 0.068, 0),
          V(x(0.17), 0.162, -0.06),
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
  label(
    trunk,
    "Palm Angels",
    0,
    0.323,
    0.171,
    0.395,
    0.116,
    "#ffffff",
    "bold 83px Georgia",
  );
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
  oval(head, black, 0, -0.02, 0, 0.15, 0.166, 0.18);
  oval(head, helmet, 0, 0.03, 0.004, 0.161, 0.155, 0.19);
  box(head, helmet, 0, -0.084, -0.085, 0.296, 0.11, 0.286, 0.05);
  box(head, black, 0, 0.002, -0.133, 0.319, 0.092, 0.146, 0.043);
  box(head, helmet, 0, 0.083, -0.142, 0.337, 0.025, 0.27, 0.012).rotation.x =
    -0.1;
  for (let y of [-0.046, -0.024])
    oval(head, y < -0.04 ? red : black, 0, y, 0.024, 0.153, 0.015, 0.165);
  for (let j of [-1, 1])
    box(
      head,
      black,
      j * 0.069,
      0.079,
      0.157,
      0.046,
      0.026,
      0.025,
      0.009,
    ).rotation.x = 0.45;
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
    box(hand, white, 0, 0.055, 0.021, 0.058, 0.004, 0.015);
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
        .add(V(side * 0.18, -0.116, 0.13).multiplyScalar(1 - free * 0.85));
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
        0.07 * (p[9] - p[8]),
        h + 0.167 + 0.216 * p[5] + 0.135 * p[6] + 0.156 * p[11],
        -0.407 + 0.072 * s.pitch + 0.384 * p[11] - 0.082 * p[5],
      );
      trunk.position.copy(hip);
      trunk.rotation.x =
        -0.215 - 0.12 * s.pressure - 1.1 * p[11] + s.pitch * 0.28;
      head.rotation.x = 0.18 - s.pitch * 0.42;
      limbs.forEach((fn) => fn(s, p, hip));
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
