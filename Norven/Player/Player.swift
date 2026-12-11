import SceneKit
import simd

/// Контроллер игрока от первого лица: ходьба, бег, присед, прыжок, коллизии.
final class PlayerController {
    let body = SCNNode()
    let head = SCNNode()
    let camera = SCNNode()
    var position = SIMD3<Float>(0, 0, 0)
    var yaw: Float = 0
    var pitch: Float = 0
    var verticalSpeed: Float = 0
    var grounded = true
    var running = false
    var crouching = false
    var move = SIMD2<Float>(0, 0)       // от джойстика, -1...1
    private var eyeHeight: Float = 1.65
    let radius: Float = 0.35
    private(set) var stamina: Float = 1

    init() {
        let cam = SCNCamera()
        cam.zNear = 0.05
        cam.zFar = 900
        cam.fieldOfView = 70
        cam.wantsHDR = false
        camera.camera = cam
        body.addChildNode(head)
        head.addChildNode(camera)
    }

    func jump() {
        guard grounded, !crouching else { return }
        verticalSpeed = 5.2; grounded = false
    }

    func toggleCrouch() { crouching.toggle(); if crouching { running = false } }

    func update(dt: Float, ground: (Float, Float) -> Float, colliders: [Collider]) {
        let forward = SIMD3<Float>(-sin(yaw), 0, -cos(yaw))
        let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
        var speed: Float = crouching ? 1.6 : 3.4
        let moving = simd_length(move) > 0.1
        if running && moving && stamina > 0.02 && !crouching { speed = 6.4; stamina = max(0, stamina - dt * 0.12) }
        else { stamina = min(1, stamina + dt * 0.08) }
        if stamina <= 0.02 { running = false }
        let wish = (forward * move.y + right * move.x) * speed
        // Шаги разбиваются, чтобы на высокой скорости не проскочить стену.
        let steps = 3
        for _ in 0..<steps {
            position += wish * (dt / Float(steps))
            resolve(colliders)
        }
        // Вертикаль: рельеф + верх препятствий (можно стоять на ящике или столе).
        verticalSpeed -= 14 * dt
        position.y += verticalSpeed * dt
        var floor = ground(position.x, position.z)
        for c in colliders where position.x > c.min.x - radius * 0.5 && position.x < c.max.x + radius * 0.5
            && position.z > c.min.z - radius * 0.5 && position.z < c.max.z + radius * 0.5
            && c.max.y <= position.y + 0.45 {
            floor = max(floor, c.max.y)
        }
        if position.y <= floor { position.y = floor; verticalSpeed = 0; grounded = true } else { grounded = position.y - floor < 0.05 }
        // Граница мира.
        let limit = TerrainField.worldHalf - 20
        position.x = clampf(position.x, -limit, limit); position.z = clampf(position.z, -limit, limit)

        let targetEye: Float = crouching ? 1.0 : 1.65
        eyeHeight += (targetEye - eyeHeight) * min(1, dt * 10)
        body.simdPosition = position
        body.simdEulerAngles = SIMD3(0, yaw, 0)
        head.simdPosition = SIMD3(0, eyeHeight, 0)
        head.simdEulerAngles = SIMD3(pitch, 0, 0)
    }

    /// Выталкивает цилиндр игрока из коллайдеров по горизонтали.
    private func resolve(_ colliders: [Collider]) {
        let top = position.y + (crouching ? 1.1 : 1.75)
        for c in colliders {
            if c.max.y <= position.y + 0.45 || c.min.y >= top { continue }
            let nx = clampf(position.x, c.min.x, c.max.x), nz = clampf(position.z, c.min.z, c.max.z)
            let dx = position.x - nx, dz = position.z - nz
            let d2 = dx * dx + dz * dz
            if d2 >= radius * radius { continue }
            if d2 > 1e-6 {
                let d = sqrt(d2), push = (radius - d) / d
                position.x += dx * push; position.z += dz * push
            } else {
                // Центр внутри коробки — выталкиваем к ближайшей грани.
                let opts: [(Float, SIMD2<Float>)] = [
                    (position.x - c.min.x, SIMD2(-1, 0)), (c.max.x - position.x, SIMD2(1, 0)),
                    (position.z - c.min.z, SIMD2(0, -1)), (c.max.z - position.z, SIMD2(0, 1))]
                let best = opts.min { $0.0 < $1.0 }!
                position.x += best.1.x * (best.0 + radius); position.z += best.1.y * (best.0 + radius)
            }
        }
    }
}
