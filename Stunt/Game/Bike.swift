import SpriteKit

// MARK: - Small vector helpers

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }
    static func += (a: inout CGPoint, b: CGPoint) { a = a + b }
    func dot(_ b: CGPoint) -> CGFloat { x * b.x + y * b.y }
    func cross(_ b: CGPoint) -> CGFloat { x * b.y - y * b.x }
    var length: CGFloat { sqrt(x * x + y * y) }
}

extension CGVector {
    var point: CGPoint { CGPoint(x: dx, y: dy) }
}

let gravity: CGFloat = 1000

// MARK: - Ragdoll piece

/// A point-impulse body used after a crash: bounces and rolls along the terrain.
struct Tumbler {
    var p: CGPoint
    var v: CGPoint
    var a: CGFloat
    var w: CGFloat
    let r: CGFloat
    let restitution: CGFloat
    let friction: CGFloat

    @MainActor mutating func step(_ dt: CGFloat, _ terrain: Terrain) -> CGFloat {
        v.y -= gravity * dt
        p += v * dt
        a += w * dt
        var hit: CGFloat = 0
        let gy = terrain.ground(p.x)
        if p.y - r < gy {
            let n = terrain.normal(p.x).point
            p.y = gy + r
            let vn = v.dot(n)
            if vn < 0 {
                hit = -vn
                let t = CGPoint(x: n.y, y: -n.x)
                let vt = v.dot(t) * friction
                v = t * vt + n * (-vn * restitution)
                w = -vt / r
            }
        }
        return hit
    }
}

// MARK: - Bike

@MainActor
final class Bike {
    struct Wheel {
        let mount: CGPoint
        var comp: CGFloat = 0
        var grounded = false
        var center: CGPoint = .zero
        var angle: CGFloat = 0
        var normal = CGPoint(x: 0, y: 1)
        var load: CGFloat = 0
        var surface: Surface = .asphalt
    }

    let v: VehicleInfo
    let cargo: Bool
    let skin: Int

    // State
    var pos: CGPoint
    var vel = CGPoint.zero
    var theta: CGFloat = 0
    var omega: CGFloat = 0
    var wheels: [Wheel]
    var health: CGFloat = 100
    var throttle: CGFloat = 0
    var brake: CGFloat = 0
    var pose: Pose = .ride { didSet { if pose != oldValue { refreshRider() } } }
    private(set) var crashed = false
    private(set) var broken = false
    private(set) var chute = false

    /// Events since last read by the scene.
    var landingImpact: CGFloat = 0
    var damageTaken: CGFloat = 0

    // Tuning
    let mass: CGFloat
    let inertia: CGFloat
    let engine: CGFloat
    let maxSpeed: CGFloat
    let wheelie: CGFloat
    let toughness: CGFloat
    let gripMul: CGFloat
    let restLen: CGFloat = 20
    let k: CGFloat
    let c: CGFloat
    private var rng = RNG(UInt64(Date().timeIntervalSince1970 * 1000) & 0xFFFF_FFFF)

    // Visuals
    let node = SKNode()
    private let chassis = SKNode()
    private let frameSprite: SKSpriteNode
    private let riderSprite: SKSpriteNode
    private let jacketSprite: SKSpriteNode
    private var wheelSprites: [SKSpriteNode] = []
    private var cargoSprite: SKSpriteNode?
    private var hip: CGPoint

    // Ragdoll
    private var riderBody: Tumbler?
    private var bikeBody: Tumbler?
    private var looseWheel: Tumbler?
    private var looseRider: SKSpriteNode?

    init(vehicle: VehicleInfo, at x: CGFloat, terrain: Terrain) {
        v = vehicle
        let save = Store.data
        cargo = save.cargo
        skin = save.skin
        mass = vehicle.mass * (cargo ? 1.35 : 1)
        inertia = mass * pow(vehicle.wheelBase / 2, 2) * 0.6
        engine = vehicle.engine * (1 + 0.08 * CGFloat(Store.level(.engine)))
        maxSpeed = vehicle.maxSpeed * (1 + 0.05 * CGFloat(Store.level(.engine)))
        wheelie = vehicle.wheelie * (cargo ? 0.75 : 1)
        toughness = vehicle.toughness * (1 + 0.12 * CGFloat(Store.level(.suspension)))
        gripMul = 1 + 0.07 * CGFloat(Store.level(.tires))
        k = 64 * mass
        c = 5.6 * mass
        let hb = vehicle.wheelBase / 2
        wheels = [Wheel(mount: CGPoint(x: -hb, y: -4)), Wheel(mount: CGPoint(x: hb, y: -4))]
        pos = CGPoint(x: x, y: terrain.ground(x) + vehicle.wheelR + restLen - 4)
        hip = vehicle.standing ? CGPoint(x: -2, y: 24) : CGPoint(x: -10, y: 19)

        frameSprite = SKSpriteNode(texture: Art.bike(vehicle, paint: save.paint, sticker: save.sticker))
        frameSprite.anchorPoint = Art.bikeAnchor()
        frameSprite.zPosition = 2
        riderSprite = SKSpriteNode(texture: Art.rider(skin: save.skin, pose: .ride, standing: vehicle.standing))
        riderSprite.anchorPoint = Art.riderAnchor()
        riderSprite.position = hip
        riderSprite.zPosition = 3
        jacketSprite = SKSpriteNode(texture: Art.jacket(skin: save.skin))
        jacketSprite.anchorPoint = CGPoint(x: 0.95, y: 0.5)
        jacketSprite.position = CGPoint(x: 6, y: 22)
        jacketSprite.zPosition = -1
        jacketSprite.alpha = 0
        riderSprite.addChild(jacketSprite)

        for _ in 0..<2 {
            let s = SKSpriteNode(texture: Art.wheel(vehicle))
            s.zPosition = 1
            wheelSprites.append(s)
            node.addChild(s)
        }
        chassis.zPosition = 2
        chassis.addChild(frameSprite)
        chassis.addChild(riderSprite)
        if cargo {
            let tex = Art.cached("cargo") {
                SKTexture(image: Art.render(CGSize(width: 30, height: 26)) { cg in
                    Art.shape(cg, Art.rr(CGRect(x: 2, y: 4, width: 26, height: 20), 6), UIColor(hex: 0xB89660))
                    Art.limb(cg, [CGPoint(x: 15, y: 4), CGPoint(x: 15, y: 0)], UIColor(hex: 0xB89660), 3)
                    Art.text("КАРТОШКА", CGPoint(x: 15, y: 14), size: 4.5, color: UIColor(hex: 0x5A3F22))
                })
            }
            let s = SKSpriteNode(texture: tex)
            s.position = CGPoint(x: -hb + 4, y: 16)
            s.zPosition = 2.5
            chassis.addChild(s)
            cargoSprite = s
        }
        node.addChild(chassis)
        syncVisual()
    }

    // MARK: Queries

    var grounded: Int { wheels.filter { $0.grounded }.count }
    var airborne: Bool { grounded == 0 }
    var speed: CGFloat { vel.length }

    func rot(_ p: CGPoint) -> CGPoint {
        let cs = cos(theta), sn = sin(theta)
        return CGPoint(x: p.x * cs - p.y * sn, y: p.x * sn + p.y * cs)
    }

    func pointVel(_ r: CGPoint) -> CGPoint { vel + CGPoint(x: -omega * r.y, y: omega * r.x) }

    var headLocal: CGPoint { hip + Art.body(pose, standing: v.standing).head }
    var headWorld: CGPoint { pos + rot(headLocal) }
    var riderWorld: CGPoint { pos + rot(hip) }
    var bodyPosition: CGPoint { crashed ? (riderBody?.p ?? pos) : pos }

    // MARK: Physics

    func step(_ dt: CGFloat, _ terrain: Terrain, wind: CGFloat) {
        if crashed {
            stepRagdoll(dt, terrain)
            return
        }
        var force = CGPoint(x: 0, y: -gravity * mass)
        var torque: CGFloat = 0
        let down = rot(CGPoint(x: 0, y: -1))
        let R = v.wheelR
        var anyGround = false

        for i in 0..<2 {
            var w = wheels[i]
            let r = rot(w.mount)
            let M = pos + r
            var s = restLen
            var n = CGPoint(x: 0, y: 1)
            var valid = true
            for _ in 0..<3 {
                let C = M + down * s
                let gy = terrain.ground(C.x)
                n = terrain.normal(C.x).point
                let dist = (C.y - gy) * n.y
                let dn = down.dot(n)
                if dn > -0.25 { valid = false; break }
                s += (R - dist) / dn
                if s > restLen + 30 { break }
            }
            let wasGrounded = w.grounded
            if !valid || s >= restLen {
                s = restLen
                w.grounded = false
                w.comp = 0
                w.load = 0
            } else {
                if s < 0 {
                    // Bottomed out: positional push-out and cancel the inward velocity.
                    let gy = terrain.ground(M.x)
                    let pen = R - (M.y - gy) * n.y
                    if pen > 0 { pos += n * (pen * 0.8) }
                    let vn = pointVel(r).dot(n)
                    if vn < 0 {
                        let rn = r.cross(n)
                        let j = -vn / (1 / mass + rn * rn / inertia)
                        vel += n * (j / mass)
                        omega += rn * j / inertia
                        hardHit(-vn * 1.25)
                    }
                    s = 0
                }
                let comp = restLen - s
                if !wasGrounded {
                    let impact = -pointVel(r).dot(n)
                    landingImpact = max(landingImpact, impact)
                    hardHit(impact)
                }
                let compVel = wasGrounded ? (comp - w.comp) / dt : 0
                w.comp = comp
                let spring = max(0, k * comp + c * compVel)
                w.load = spring
                w.grounded = true
                w.normal = n
                w.surface = terrain.surface(M.x)
                let f = n * spring
                force += f
                torque += r.cross(f)
                anyGround = true
            }
            w.center = M + down * s
            wheels[i] = w
        }

        // Drive, brake, surfaces.
        let rear = wheels[0], front = wheels[1]
        if rear.grounded {
            let n = rear.normal
            let t = CGPoint(x: n.y, y: -n.x)
            let vt = vel.dot(t)
            let grip = rear.surface.grip * gripMul
            let cap = grip * (rear.load / mass) * 1.2 + 60
            if throttle > 0 {
                var a = engine * throttle * (1 - vt / maxSpeed)
                a = min(a, cap)
                force += t * (a * mass)
                // Wheelie torque fades out as the nose approaches ~55° relative to the ground.
                let rel = theta - atan2(-n.x, n.y)
                let fade = clamp(1 - rel / 0.96, 0, 1)
                torque += inertia * wheelie * throttle * fade
            }
            if rear.surface == .puddle { torque += inertia * rng.r(-30, 30) }
        }
        for w in [rear, front] where w.grounded {
            let n = w.normal
            let t = CGPoint(x: n.y, y: -n.x)
            let vt = vel.dot(t)
            let grip = w.surface.grip * gripMul
            if brake > 0 {
                let dec = min(1300 * brake, grip * w.surface.brake * (w.load / mass) * 1.6 + 40)
                let dv = min(abs(vt), dec * dt)
                vel = vel - t * (vt >= 0 ? dv : -dv)
            }
            let drag = w.surface.drag * 0.5 + 0.04
            vel = vel - t * (vt * drag * dt * 0.5)
        }
        if anyGround {
            if brake > 0 { torque -= inertia * 32 * brake }
            omega *= 1 - min(1, 1.6 * dt)
        } else {
            omega += v.airSpin * (throttle - brake) * dt
            omega *= 1 - min(1, 0.3 * dt)
        }

        // Wind and the jacket parachute.
        force.x += wind * mass * (anyGround ? 0.3 : 1)
        chute = !anyGround && vel.y < -100 && pose == .ride
        if chute {
            force.y += min(-vel.y * 0.35, 260) * mass
            force.x += wind * mass * 0.6
        }

        vel += force * (dt / mass)
        omega += torque / inertia * dt
        omega = clamp(omega, -9, 9)
        pos += vel * dt
        theta += omega * dt

        // Wheel spin.
        for i in 0..<2 {
            if wheels[i].grounded {
                let n = wheels[i].normal
                let vt = vel.dot(CGPoint(x: n.y, y: -n.x))
                let slip: CGFloat = (i == 0 && throttle > 0 && wheels[i].surface.grip < 0.5) ? 1.8 : 1
                wheels[i].angle -= vt / R * dt * slip
            } else if i == 0 {
                wheels[i].angle -= throttle * 25 * dt
            }
        }

        // Crash checks.
        let head = headWorld
        if head.y - 8 < terrain.ground(head.x) { crash(terrain) }
        else if pos.y < terrain.ground(pos.x) - 2 { crash(terrain) }
        else if health <= 0 { broken = true; crash(terrain) }
    }

    private func hardHit(_ vn: CGFloat) {
        let limit = 650 * toughness
        guard vn > limit else { return }
        let dmg = (vn - limit) / 10
        health -= dmg
        damageTaken += dmg
    }

    func crash(_ terrain: Terrain) {
        guard !crashed else { return }
        crashed = true
        throttle = 0
        brake = 0
        let rp = riderWorld
        riderBody = Tumbler(p: rp + CGPoint(x: 0, y: 10), v: vel + CGPoint(x: 60, y: 260), a: theta, w: omega - 6,
                            r: 12, restitution: 0.35, friction: 0.75)
        bikeBody = Tumbler(p: pos, v: vel * 0.8, a: theta, w: omega, r: v.wheelBase * 0.35, restitution: 0.25, friction: 0.7)
        // Rider leaves the chassis and tumbles on their own.
        let tex = riderSprite.texture
        let loose = SKSpriteNode(texture: tex)
        loose.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        loose.position = rp
        loose.zPosition = 4
        riderSprite.isHidden = true
        node.addChild(loose)
        looseRider = loose
        if broken {
            looseWheel = Tumbler(p: wheels[1].center, v: vel + CGPoint(x: 120, y: 300), a: 0, w: -12, r: v.wheelR,
                                 restitution: 0.45, friction: 0.8)
        }
    }

    private func stepRagdoll(_ dt: CGFloat, _ terrain: Terrain) {
        if var r = riderBody {
            let hit = r.step(dt, terrain)
            if hit > 200 { landingImpact = max(landingImpact, hit) }
            r.v.x *= 1 - min(1, 0.4 * dt)
            riderBody = r
        }
        if var b = bikeBody {
            _ = b.step(dt, terrain)
            b.v.x *= 1 - min(1, 0.6 * dt)
            bikeBody = b
        }
        if var w = looseWheel {
            _ = w.step(dt, terrain)
            looseWheel = w
        }
    }

    var ragdollSettled: Bool {
        guard let r = riderBody else { return false }
        return r.v.length < 40
    }

    // MARK: Visuals

    private func refreshRider() {
        riderSprite.texture = Art.rider(skin: skin, pose: pose, standing: v.standing)
    }

    func syncVisual(time: TimeInterval = 0) {
        if crashed {
            if let b = bikeBody {
                chassis.position = b.p
                chassis.zRotation = b.a
                let rearC = b.p + CGPoint(x: -v.wheelBase / 2 * cos(b.a), y: -v.wheelBase / 2 * sin(b.a)) + CGPoint(x: 0, y: -16)
                let frontC = b.p + CGPoint(x: v.wheelBase / 2 * cos(b.a), y: v.wheelBase / 2 * sin(b.a)) + CGPoint(x: 0, y: -16)
                wheelSprites[0].position = rearC
                if let w = looseWheel {
                    wheelSprites[1].position = w.p
                    wheelSprites[1].zRotation = w.a
                } else {
                    wheelSprites[1].position = frontC
                }
            }
            if let r = riderBody, let s = looseRider {
                s.position = r.p
                s.zRotation = r.a
            }
            return
        }
        chassis.position = pos
        chassis.zRotation = theta
        for i in 0..<2 {
            wheelSprites[i].position = wheels[i].center
            wheelSprites[i].zRotation = wheels[i].angle
        }
        if chute {
            jacketSprite.alpha = min(1, jacketSprite.alpha + 0.15)
            jacketSprite.xScale = 1 + 0.25 * sin(CGFloat(time) * 22)
            jacketSprite.yScale = 1.2
        } else {
            jacketSprite.alpha = max(0, jacketSprite.alpha - 0.1)
        }
    }
}
