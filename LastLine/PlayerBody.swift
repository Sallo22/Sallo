import SceneKit
import UIKit
import simd

@MainActor
final class PlayerBody {
    enum Posture {
        case standing, crouched, prone, climbing, seated
    }

    private struct Leg {
        let upper: SCNNode
        let lower: SCNNode
        let knee: SCNNode
        let boot: SCNNode
    }

    let root = SCNNode()
    private let jacket = SCNNode()
    private let legs: [Leg]
    private var crouchAmount: Float = 0

    init(parent: SCNNode) {
        root.name = "player-body"
        let cloth = RailSurface.fabric.material(tint: 0x576971, repeatU: 1.4, repeatV: 1.3)
        let trousers = RailSurface.fabric.material(tint: 0x465059, repeatU: 1.7, repeatV: 1.7)
        let edge = railMaterial(0x2D3739)
        let leather = railMaterial(0x4C4036, rough: 0.73)
        let rubber = railMaterial(0x2C2926, rough: 0.93)
        let hardware = railMaterial(0x9B9A87, metal: 0.49)
        jacket.geometry = shapedMesh(rings: [
            (-0.086, 0.174, 0.115, 0.019), (0.008, 0.182, 0.125, 0.017), (0.17, 0.204, 0.139, 0.027),
            (0.34, 0.208, 0.132, 0.035), (0.44, 0.145, 0.106, 0.037), (0.48, 0.058, 0.055, 0.044),
        ], sides: 22, material: cloth)
        railBox(jacket, SCNVector3(0, 0.158, -0.116), SCNVector3(0.012, 0.445, 0.016), edge, bevel: 0.003)
        railBox(jacket, SCNVector3(0, 0.095, -0.128), SCNVector3(0.018, 0.039, 0.010), hardware, bevel: 0.003)
        for side: Float in [-1, 1] {
            let seam = railBox(jacket, SCNVector3(side * 0.108, 0.066, -0.095), SCNVector3(0.012, 0.117, 0.018), edge, bevel: 0.004)
            seam.eulerAngles.z = -side * 0.49
        }
        root.addChildNode(jacket)
        legs = [-1 as Float, 1].map { _ in
            let thigh = SCNNode(geometry: shapedMesh(rings: [(-0.49, 0.095, 0.103, 0), (-0.10, 0.091, 0.099, 0), (0.29, 0.071, 0.080, 0),
                                                             (0.53, 0.068, 0.071, 0)], sides: 15, material: trousers))
            let shin = SCNNode(geometry: shapedMesh(rings: [(-0.49, 0.069, 0.077, 0), (-0.08, 0.076, 0.073, 0), (0.28, 0.060, 0.061, 0),
                                                            (0.52, 0.054, 0.058, 0)], sides: 14, material: trousers))
            let padding = SCNSphere(radius: 0.080)
            padding.segmentCount = 12
            padding.materials = [trousers]
            let knee = SCNNode(geometry: padding)
            knee.scale = SCNVector3(0.94, 1.13, 1.0)
            let pieces = SCNNode()
            railBox(pieces, SCNVector3(0, -0.006, -0.055), SCNVector3(0.155, 0.134, 0.285), leather, bevel: 0.049)
            railBox(pieces, SCNVector3(0, -0.054, -0.057), SCNVector3(0.169, 0.031, 0.300), rubber, bevel: 0.011)
            railBox(pieces, SCNVector3(0, 0.034, 0.006), SCNVector3(0.128, 0.135, 0.150), leather, bevel: 0.036)
            for lace in 0..<4 {
                let knot = railBox(pieces, SCNVector3(0, 0.063 - Float(lace) * 0.008, -0.064 - Float(lace) * 0.024),
                                   SCNVector3(0.071, 0.011, 0.008), hardware, bevel: 0.004)
                knot.eulerAngles.z = lace.isMultiple(of: 2) ? 0.08 : -0.08
            }
            let boot = pieces.flattenedClone()
            return Leg(upper: thigh, lower: shin, knee: knee, boot: boot)
        }
        for leg in legs {
            root.addChildNode(leg.upper)
            root.addChildNode(leg.lower)
            root.addChildNode(leg.knee)
            root.addChildNode(leg.boot)
        }
        parent.addChildNode(root)
    }

    func update(at feet: SCNVector3, heading: Float, posture: Posture, cycle: Float, forward: Float, strafe: Float,
                effort: Float, jump: Float, impact: Float, ladderReach: Float, dt: Float,
                support: (SCNVector3) -> Float) {
        root.position = feet
        root.eulerAngles.y = heading
        let target: Float
        switch posture {
        case .standing, .climbing: target = 0
        case .crouched: target = 0.68
        case .prone: target = 1
        case .seated: target = 0.80
        }
        crouchAmount += (target - crouchAmount) * min(1, dt * 13)
        let lower = (posture == .prone ? 0.71 : 0.48) * crouchAmount
        let hips = max(0.22, 0.845 - lower - impact * 0.24 - jump * 0.068)
        jacket.position = SCNVector3(0, hips + 0.018, 0.088 + crouchAmount * 0.073)
        jacket.eulerAngles = SCNVector3(posture == .prone ? -1.12 : -crouchAmount * 0.22, 0, strafe * effort * 0.05)
        for index in 0..<2 {
            let side: Float = index == 0 ? -1 : 1
            let stride = WalkingStep(cycle: cycle, stride: 0.48, swingHeight: 0.13, lead: Float(index) * 0.5)
            let hip = SIMD3<Float>(side * 0.108, hips, posture == .prone ? 0.17 : 0.055)
            let ankles: SIMD3<Float>
            switch posture {
            case .climbing:
                let alternating = max(0, sin(ladderReach * .pi + Float(index) * .pi))
                ankles = SIMD3(side * 0.16, 0.07 + alternating * 0.30, -0.17)
            case .seated:
                ankles = SIMD3(side * 0.151, 0.074, -0.33 + side * 0.042)
            case .prone:
                ankles = SIMD3(side * 0.172, 0.067, 0.88 - stride.travel * effort * 0.29)
            case .standing, .crouched:
                let x = side * (0.109 + crouchAmount * 0.025) - stride.travel * strafe * effort
                let z = 0.019 - stride.travel * forward * effort - crouchAmount * 0.080 - jump * 0.10
                let lowered = root.convertPosition(SCNVector3(x, 0, z), to: nil)
                let stepHeight = min(0.22, max(-0.25, support(lowered) - feet.y))
                ankles = SIMD3(x, 0.074 + stepHeight + stride.lift * effort + jump * (index == 0 ? 0.22 : 0.14), z)
            }
            let knee = legKnee(hip: hip, ankle: ankles, upper: 0.405, lower: 0.405,
                               forward: posture == .prone ? SIMD3<Float>(side * 0.47, 0.62, -0.4) : SIMD3<Float>(side * 0.10, 0, -1))
            drawLimb(legs[index].upper, from: hip, to: knee)
            drawLimb(legs[index].lower, from: knee, to: ankles)
            legs[index].knee.simdPosition = knee
            legs[index].boot.simdPosition = ankles
            legs[index].boot.eulerAngles = SCNVector3(jump * 0.12 + stride.lift * effort * 0.76,
                                                      side * -0.077 - strafe * effort * 0.22, 0)
        }
    }
}

@MainActor
func makePlayerGlove(_ wrist: SCNNode, side: Float, material: SCNMaterial) {
    let palm = SCNNode(geometry: shapedMesh(rings: [
        (-0.031, 0.021, 0.044, -0.042), (-0.019, 0.043, 0.054, -0.043), (0.008, 0.044, 0.052, -0.046),
        (0.031, 0.035, 0.042, -0.039), (0.037, 0.025, 0.027, -0.038),
    ], sides: 16, material: material))
    wrist.addChildNode(palm)
    let seam = railMaterial(0x705D4C, rough: 0.82)
    for index in 0..<4 {
        let start = SCNNode()
        start.name = "finger"
        start.position = SCNVector3((Float(index) - 1.5) * 0.019, 0.002, -0.076 + (index == 3 ? 0.009 : 0))
        start.eulerAngles.z = side * (Float(index) - 1.5) * 0.032
        var joint = start
        let lengths: [Float] = [0.026 + (index == 1 ? 0.005 : 0), 0.020, index == 3 ? 0.014 : 0.020]
        for (segment, length) in lengths.enumerated() {
            let width = 0.020 - Float(segment) * 0.0028
            railBox(joint, SCNVector3(0, 0, -length * 0.42), SCNVector3(width, width * 0.80, length * 1.19),
                    material, bevel: 0.007)
            if segment == 0 {
                railBox(joint, SCNVector3(0, 0.0085, -0.008), SCNVector3(width * 0.78, 0.0035, 0.010),
                        seam, bevel: 0.0014)
            }
            if segment < 2 {
                let next = SCNNode()
                next.name = "finger-joint"
                next.position.z = -length
                joint.addChildNode(next)
                joint = next
            }
        }
        wrist.addChildNode(start)
    }
    let thumb = SCNNode()
    thumb.name = "thumb"
    thumb.position = SCNVector3(-side * 0.034, -0.007, -0.023)
    thumb.eulerAngles.y = side * 0.61
    wrist.addChildNode(thumb)
    railBox(thumb, SCNVector3(0, 0, -0.013), SCNVector3(0.023, 0.021, 0.037), material, bevel: 0.009)
    let tip = SCNNode()
    tip.name = "finger-joint"
    tip.position.z = -0.029
    thumb.addChildNode(tip)
    railBox(tip, SCNVector3(0, 0, -0.011), SCNVector3(0.019, 0.017, 0.031), material, bevel: 0.007)
}

@MainActor
func posePlayerGrip(_ wrist: SCNNode, curl: Float) {
    for (index, finger) in wrist.childNodes.filter({ $0.name == "finger" }).enumerated() {
        finger.eulerAngles.x = -0.08 - curl * (0.56 + Float(index) * 0.08)
        let middle = finger.childNode(withName: "finger-joint", recursively: false)
        middle?.eulerAngles.x = -0.05 - curl * 0.98
        middle?.childNode(withName: "finger-joint", recursively: false)?.eulerAngles.x = -0.07 - curl * 0.72
    }
    let thumb = wrist.childNode(withName: "thumb", recursively: false)
    thumb?.eulerAngles.x = -0.04 - curl * 0.39
    thumb?.childNode(withName: "finger-joint", recursively: false)?.eulerAngles.x = -0.06 - curl * 0.47
}
