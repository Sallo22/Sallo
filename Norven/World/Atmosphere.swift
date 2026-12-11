import SceneKit
import simd

/// Смена дня и ночи, туман, погода (ясно / пасмурно / дождь).
final class Atmosphere {
    enum Weather: Int, CaseIterable { case clear, overcast, rain
        var title: String { ["Ясно", "Пасмурно", "Дождь"][rawValue] }
    }
    let sun = SCNNode()
    let ambient = SCNNode()
    let rain: SCNParticleSystem
    let rainNode = SCNNode()
    var weather: Weather = .clear
    private var weatherTimer: Float = 0
    private var rng: SeededRandom

    init(scene: SCNScene, seed: UInt64, quality: Int) {
        rng = SeededRandom(seed: seed ^ 0xFEED)
        let l = SCNLight()
        l.type = .directional
        l.castsShadow = quality > 0
        l.shadowMode = .deferred
        l.shadowMapSize = quality == 2 ? CGSize(width: 2048, height: 2048) : CGSize(width: 1024, height: 1024)
        l.shadowSampleCount = quality == 2 ? 8 : 2
        l.orthographicScale = 40
        l.automaticallyAdjustsShadowProjection = true
        l.maximumShadowDistance = quality == 2 ? 70 : 40
        l.shadowColor = UIColor(white: 0, alpha: 0.55)
        sun.light = l
        scene.rootNode.addChildNode(sun)
        let a = SCNLight(); a.type = .ambient
        ambient.light = a
        scene.rootNode.addChildNode(ambient)

        rain = SCNParticleSystem()
        rain.birthRate = 0
        rain.particleLifeSpan = 0.9
        rain.particleVelocity = 22
        rain.emitterShape = SCNBox(width: 30, height: 1, length: 30, chamferRadius: 0)
        rain.birthLocation = .volume
        rain.emittingDirection = SCNVector3(0, -1, 0)
        rain.particleSize = 0.02
        rain.stretchFactor = 0.06
        rain.particleColor = UIColor(white: 0.85, alpha: 0.5)
        rain.isAffectedByGravity = false
        rainNode.addParticleSystem(rain)
        scene.rootNode.addChildNode(rainNode)
    }

    func update(scene: SCNScene, hour: Float, dt: Float, focus: SIMD3<Float>) {
        weatherTimer -= dt
        if weatherTimer <= 0 {
            weatherTimer = rng.range(180, 420)
            weather = rng.chance(0.5) ? .clear : (rng.chance(0.55) ? .overcast : .rain)
        }
        let angle = (hour - 6) / 12 * Float.pi          // 6:00 восход, 18:00 закат
        let elev = sin(angle)
        let day = smooth(-0.15, 0.25, elev)
        let dusk = smooth(0.45, 0.0, abs(elev)) * smooth(-0.25, 0.05, elev)
        let cloud: Float = weather == .clear ? 0 : (weather == .overcast ? 0.6 : 0.85)
        sun.simdEulerAngles = SIMD3(-max(0.08, abs(elev)) * 1.2 - 0.1, angle * 0.6 + 0.6, 0)
        sun.simdPosition = focus
        sun.light?.intensity = CGFloat(lerpf(0, 1600, day) * (1 - cloud * 0.7))
        let sunColor = mix3(SIMD3(1, 0.62, 0.38), SIMD3(1, 0.96, 0.9), smooth(0.05, 0.5, elev))
        sun.light?.color = UIColor(red: CGFloat(sunColor.x), green: CGFloat(sunColor.y), blue: CGFloat(sunColor.z), alpha: 1)
        ambient.light?.intensity = CGFloat(lerpf(90, 520, day) * (1 - cloud * 0.25))
        let night = SIMD3<Float>(0.05, 0.07, 0.13), noon = SIMD3<Float>(0.53, 0.68, 0.84), grey = SIMD3<Float>(0.55, 0.58, 0.6)
        var sky = mix3(night, noon, day)
        sky = mix3(sky, SIMD3(0.92, 0.55, 0.36), dusk * 0.6)
        sky = mix3(sky, grey * (0.25 + 0.75 * day), cloud)
        let skyColor = UIColor(red: CGFloat(sky.x), green: CGFloat(sky.y), blue: CGFloat(sky.z), alpha: 1)
        scene.background.contents = skyColor
        scene.fogColor = skyColor
        scene.fogStartDistance = CGFloat(lerpf(140, 25, cloud))
        scene.fogEndDistance = CGFloat(lerpf(330, 140, cloud))
        ambient.light?.color = UIColor(red: CGFloat(sky.x * 0.6 + 0.4), green: CGFloat(sky.y * 0.6 + 0.4), blue: CGFloat(sky.z * 0.6 + 0.4), alpha: 1)
        rain.birthRate = weather == .rain ? 2200 : 0
        rainNode.simdPosition = focus + SIMD3(0, 12, 0)
    }
}
