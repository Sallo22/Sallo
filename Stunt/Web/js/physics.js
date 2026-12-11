'use strict';
// Box2D (planck) world: terrain, obstacles, the player's bike and the crash ragdoll.

const pl = planck;
const V2 = (x, y) => pl.Vec2(x, y);
const GRAVITY = -22;
const GROUP_PLAYER = -1;

// Geometry per vehicle class, in metres, chassis-local (origin between the axles).
const CLASS_GEOM = {
  pit: { wb: 1.24, r: 0.34, bar: [0.42, 1.0], peg: [-0.06, 0.2], seat: [-0.28, 0.7], stand: true, frameH: 0.55 },
  moped: { wb: 1.22, r: 0.31, bar: [0.36, 0.98], peg: [0.04, 0.22], seat: [-0.24, 0.66], stand: false, frameH: 0.5 },
  kick: { wb: 0.92, r: 0.13, pr: 0.2, bar: [0.44, 1.12], peg: [-0.06, 0.1], stand: true, frameH: 0.15 },
  escooter: { wb: 0.98, r: 0.16, pr: 0.21, bar: [0.46, 1.1], peg: [-0.06, 0.12], stand: true, frameH: 0.18 },
  maxi: { wb: 1.5, r: 0.3, bar: [0.38, 1.0], peg: [0.06, 0.26], seat: [-0.28, 0.7], stand: false, frameH: 0.55 },
  bmx: { wb: 1.02, r: 0.3, bar: [0.38, 0.95], peg: [-0.02, 0.16], stand: true, frameH: 0.45 },
  quad: { wb: 1.24, r: 0.37, bar: [0.32, 1.0], peg: [-0.02, 0.32], seat: [-0.26, 0.78], stand: false, frameH: 0.6 },
  police: { wb: 1.46, r: 0.33, bar: [0.38, 1.04], peg: [0.06, 0.28], seat: [-0.26, 0.74], stand: false, frameH: 0.6 },
};

function createWorld(L) {
  const world = new pl.World({ gravity: V2(0, GRAVITY) });
  const ground = world.createBody();
  // split the polyline into chains of ~80 points (keeps broadphase fast)
  const pts = L.pts;
  for (let i = 0; i < pts.length - 1; i += 80) {
    const slice = pts.slice(i, Math.min(pts.length, i + 81)).map((p) => V2(p[0], p[1]));
    if (slice.length >= 2) ground.createFixture(pl.Chain(slice, false), { friction: 1, userData: { ground: true } });
  }
  for (const s of L.solids) {
    const b = world.createBody({ position: V2(s.x, s.y) });
    let verts;
    if (s.kind === 'car' || s.kind === 'cop') {
      const w = s.w, h = s.h;
      verts = [V2(0, 0.2), V2(w, 0.2), V2(w, h * 0.55), V2(w * 0.78, h * 0.62), V2(w * 0.62, h), V2(w * 0.24, h), V2(w * 0.1, h * 0.62), V2(0, h * 0.55)];
    } else {
      verts = [V2(0, 0), V2(s.w, 0), V2(s.w, s.h), V2(0, s.h)];
    }
    b.createFixture(pl.Polygon(verts), { friction: 0.9, userData: { ground: true, solid: s } });
  }
  return world;
}

class Bike {
  constructor(world, veh, pos, mods) {
    this.world = world; this.veh = veh; this.cls = veh.cls;
    const g = this.g = CLASS_GEOM[veh.cls];
    this.mods = mods;
    const wb = g.wb, r = g.pr || g.r, m = veh.mass;
    this.radius = r;
    const filter = { filterGroupIndex: GROUP_PLAYER };
    const ax = pos.x, ay = pos.y + r + 0.05;
    this.chassis = world.createBody({ type: 'dynamic', position: V2(ax, ay), angularDamping: 0.6 });
    const ch = 0.22;
    this.chassis.createFixture(pl.Polygon([V2(-wb * 0.42, g.frameH * 0.45), V2(wb * 0.42, g.frameH * 0.45), V2(wb * 0.36, g.frameH + ch * 0.3), V2(-wb * 0.38, g.frameH + ch * 0.2)]),
      Object.assign({ density: 70 * m, friction: 0.4, userData: { part: 'frame' } }, filter));
    // rider torso and head act as crash sensors
    const hip = g.stand ? [g.peg[0] - 0.08, g.peg[1] + 0.78] : g.seat;
    this.chassis.createFixture(pl.Box(0.16, 0.3, V2(hip[0] + 0.12, hip[1] + 0.32), -0.35),
      Object.assign({ density: 45, isSensor: true, userData: { part: 'torso' } }, filter));
    this.chassis.createFixture(pl.Circle(V2(hip[0] + 0.3, hip[1] + 0.78), 0.17),
      Object.assign({ density: 5, isSensor: true, userData: { part: 'head' } }, filter));
    const wheelDef = Object.assign({ density: 30 * m, friction: 1.1, restitution: 0.05 }, filter);
    this.rear = world.createBody({ type: 'dynamic', position: V2(ax - wb / 2, ay - 0.02), angularDamping: 0.1 });
    this.rear.createFixture(pl.Circle(r), Object.assign({ userData: { part: 'wheel', wheel: 'rear' } }, wheelDef));
    this.front = world.createBody({ type: 'dynamic', position: V2(ax + wb / 2, ay - 0.02), angularDamping: 0.1 });
    this.front.createFixture(pl.Circle(r), Object.assign({ userData: { part: 'wheel', wheel: 'front' } }, wheelDef));
    const tough = veh.tough * (1 + 0.12 * mods.susp);
    const hz = 4.2 + 0.4 * tough;
    this.rj = world.createJoint(pl.WheelJoint({ enableMotor: true, maxMotorTorque: 0, motorSpeed: 0, frequencyHz: hz, dampingRatio: 0.72 },
      this.chassis, this.rear, this.rear.getPosition(), V2(0, 1)));
    this.fj = world.createJoint(pl.WheelJoint({ enableMotor: true, maxMotorTorque: 0, motorSpeed: 0, frequencyHz: hz + 0.4, dampingRatio: 0.72 },
      this.chassis, this.front, this.front.getPosition(), V2(0.18, 1)));
    this.engine = veh.engine * (1 + 0.1 * mods.engine);
    this.top = veh.speed * (1 + 0.05 * mods.engine);
    this.grip = veh.grip * (1 + 0.12 * mods.tires);
    this.spin = veh.spin * (1 + 0.1 * mods.spin);
    this.tough = tough;
    this.rearGround = 0; this.frontGround = 0; this.bodyHit = null;
    this.parts = [this.chassis, this.rear, this.front];
    for (const b of this.parts) b.setUserData({ bike: this });
  }
  get pos() { return this.chassis.getPosition(); }
  get angle() { return this.chassis.getAngle(); }
  get vel() { return this.chassis.getLinearVelocity(); }
  speed() { const v = this.vel; return Math.hypot(v.x, v.y); }
  touching(body) {
    for (let ce = body.getContactList(); ce; ce = ce.next) {
      const c = ce.contact;
      if (!c.isTouching()) continue;
      const fa = c.getFixtureA(), fb = c.getFixtureB();
      const other = fa.getBody() === body ? fb : fa;
      if (other.isSensor()) continue;
      const ud = other.getUserData();
      if (ud && ud.ground) return true;
    }
    return false;
  }
  sensorHits() {
    // returns 'head' | 'torso' | null when rider sensors overlap ground
    for (let ce = this.chassis.getContactList(); ce; ce = ce.next) {
      const c = ce.contact;
      if (!c.isTouching()) continue;
      const fa = c.getFixtureA(), fb = c.getFixtureB();
      const mine = fa.getBody() === this.chassis ? fa : fb;
      const other = mine === fa ? fb : fa;
      const ud = other.getUserData();
      if (!ud || !ud.ground) continue;
      const p = mine.getUserData() && mine.getUserData().part;
      if (p === 'head' || p === 'torso') return p;
    }
    return null;
  }
  destroy() {
    for (const b of this.parts) this.world.destroyBody(b);
  }
}

// Ragdoll spawned from the rider pose at crash time.
class Ragdoll {
  constructor(world, pose, vel, angVel) {
    this.world = world; this.bodies = {};
    const f = { filterGroupIndex: GROUP_PLAYER, friction: 0.8, restitution: 0.15 };
    const seg = (name, a, b, w, dens) => {
      const cx = (a[0] + b[0]) / 2, cy = (a[1] + b[1]) / 2;
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      const ang = Math.atan2(b[1] - a[1], b[0] - a[0]);
      const body = world.createBody({ type: 'dynamic', position: V2(cx, cy), angle: ang, angularDamping: 0.8, linearDamping: 0.05 });
      body.createFixture(pl.Box(Math.max(0.05, len / 2), w), Object.assign({ density: dens }, f));
      body.setLinearVelocity(V2(vel.x, vel.y));
      body.setAngularVelocity(angVel * 0.5);
      body.len = len;
      this.bodies[name] = body;
      return body;
    };
    const P = pose;
    seg('torso', P.hip, P.shoulder, 0.14, 30);
    const head = world.createBody({ type: 'dynamic', position: V2(P.head[0], P.head[1]), angularDamping: 0.6 });
    head.createFixture(pl.Circle(0.15), Object.assign({ density: 20 }, f));
    head.setLinearVelocity(V2(vel.x, vel.y));
    this.bodies.head = head;
    seg('thigh', P.hip, P.knee, 0.08, 25); seg('shin', P.knee, P.foot, 0.07, 20);
    seg('upper', P.shoulder, P.elbow, 0.06, 15); seg('fore', P.elbow, P.hand, 0.05, 12);
    const rev = (a, b, p, lo, hi) => world.createJoint(pl.RevoluteJoint({ enableLimit: true, lowerAngle: lo, upperAngle: hi }, this.bodies[a], this.bodies[b], V2(p[0], p[1])));
    rev('torso', 'head', P.neck, -0.6, 0.6);
    rev('torso', 'thigh', P.hip, -2.4, 0.6);
    rev('thigh', 'shin', P.knee, -0.1, 2.4);
    rev('torso', 'upper', P.shoulder, -3, 3);
    rev('upper', 'fore', P.elbow, -2.5, 0.1);
  }
  // pose for rendering
  pose() {
    const B = this.bodies, end = (b, s) => {
      const p = b.getPosition(), a = b.getAngle(), h = b.len / 2 * s;
      return [p.x + Math.cos(a) * h, p.y + Math.sin(a) * h];
    };
    const hp = B.head.getPosition();
    return {
      hip: end(B.torso, -1), shoulder: end(B.torso, 1), neck: end(B.torso, 1.1), head: [hp.x, hp.y], headAng: B.torso.getAngle() - Math.PI / 2,
      knee: end(B.thigh, 1), foot: end(B.shin, 1), elbow: end(B.upper, 1), hand: end(B.fore, 1),
    };
  }
  get pos() { return this.bodies.torso.getPosition(); }
  destroy() { for (const k in this.bodies) this.world.destroyBody(this.bodies[k]); }
}
