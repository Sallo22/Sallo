import SceneKit

@MainActor
final class RailPerson {
    enum Role: Hashable { case passenger, driver, inspector, attendant }

    private struct Appearance: Hashable {
        let coat: Int
        let cap: Int
        let role: Role
        let shorter: Bool
    }

    private static var models: [Appearance: SCNNode] = [:]
    let node: SCNNode
    private let legs: [SCNNode]
    private let knees: [SCNNode]
    private let arms: [SCNNode]
    private let elbows: [SCNNode]
    private let head: SCNNode?

    init(coat: Int, cap: Int, uniform: Bool = false, shorter: Bool = false, role: Role? = nil) {
        let style = Appearance(coat: coat, cap: cap, role: role ?? (uniform ? .driver : .passenger), shorter: shorter)
        let template: SCNNode
        if let model = Self.models[style] {
            template = model
        } else {
            template = Self.makeModel(style)
            Self.models[style] = template
        }
        let person = template.clone()
        node = person
        legs = person.childNodes.filter { $0.name == "thigh" }
        knees = legs.compactMap { $0.childNode(withName: "knee", recursively: false) }
        arms = person.childNodes.filter { $0.name == "arm" }
        elbows = arms.compactMap { $0.childNode(withName: "elbow", recursively: false) }
        head = person.childNode(withName: "head", recursively: false)
    }

    func pose(at position: SCNVector3, angle: Float, step: Float) {
        node.position = position
        node.eulerAngles.y = angle
        for index in 0..<2 {
            let swing = index == 0 ? step : -step
            legs[index].eulerAngles.x = swing
            knees[index].eulerAngles.x = max(0, -swing * 0.94)
            arms[index].eulerAngles.x = -swing * 0.66
            elbows[index].eulerAngles.x = -0.15 - max(0, swing * 0.38)
        }
        head?.eulerAngles.y = step * 0.13
    }

    func seated() {
        for leg in legs { leg.eulerAngles.x = -.pi / 2 }
        for knee in knees { knee.eulerAngles.x = .pi / 2 }
    }

    private static func makeModel(_ style: Appearance) -> SCNNode {
        let root = SCNNode()
        let role = style.role
        let coat = railMaterial(style.coat, rough: 0.92)
        let cap = railMaterial(style.cap, rough: 0.82)
        let seams = railMaterial(role == .inspector ? 0xD6ECBF : 0x29343A)
        let pants = railMaterial(role == .inspector ? 0x202C39 : 0x30404C)
        let shoes = railMaterial(0x20272C, rough: 0.71)
        let torso = SCNNode()
        ellipsoid(torso, at: SCNVector3(0, 1.15, 0), size: SCNVector3(0.44, 0.60, 0.29), coat)
        railBox(torso, SCNVector3(0, 0.90, 0), SCNVector3(0.35, 0.25, 0.24), coat, bevel: 0.07)
        railBox(torso, SCNVector3(0, 1.16, -0.148), SCNVector3(0.015, 0.43, 0.015), seams, bevel: 0.004)
        railBox(torso, SCNVector3(0, 1.385, -0.018), SCNVector3(0.23, 0.098, 0.227), cap, bevel: 0.032)
        for side: Float in [-1, 1] {
            railBox(torso, SCNVector3(side * 0.114, 1.043, -0.129), SCNVector3(0.096, 0.102, 0.027), coat, bevel: 0.015)
            railBox(torso, SCNVector3(side * 0.114, 1.098, -0.143), SCNVector3(0.090, 0.017, 0.010), seams, bevel: 0.005)
        }
        if role == .inspector {
            let highVis = railMaterial(0xECAA31, light: 0x59401B)
            railBox(torso, SCNVector3(0, 1.235, -0.146), SCNVector3(0.39, 0.10, 0.027), highVis, bevel: 0.016)
            railBox(torso, SCNVector3(0, 1.235, 0.146), SCNVector3(0.39, 0.10, 0.027), highVis, bevel: 0.016)
            let badge = railMaterial(0xE8DABB, metal: 0.18)
            railBox(torso, SCNVector3(-0.109, 1.33, -0.151), SCNVector3(0.089, 0.057, 0.014), badge, bevel: 0.010)
            railBox(torso, SCNVector3(-0.117, 1.34, -0.160), SCNVector3(0.039, 0.008, 0.006), pants)
            railBox(torso, SCNVector3(-0.118, 1.32, -0.160), SCNVector3(0.045, 0.007, 0.006), pants)
        } else if role == .driver {
            railBox(torso, SCNVector3(0.105, 1.306, -0.151), SCNVector3(0.08, 0.055, 0.025), railMaterial(0xCCAA67), bevel: 0.008)
        } else if style.coat.isMultiple(of: 2), role != .attendant {
            railBox(torso, SCNVector3(0, 1.135, 0.181), SCNVector3(0.30, 0.40, 0.23), cap, bevel: 0.055)
            for side: Float in [-1, 1] {
                railBox(torso, SCNVector3(side * 0.145, 1.202, -0.11), SCNVector3(0.044, 0.31, 0.043), cap, bevel: 0.014)
            }
        }
        root.addChildNode(torso.flattenedClone())
        let head = SCNNode()
        head.name = "head"
        head.position = SCNVector3(0, 1.51, -0.005)
        head.addChildNode(face(style))
        root.addChildNode(head)
        for side: Float in [-1, 1] {
            let leg = SCNNode()
            leg.name = "thigh"
            leg.position = SCNVector3(side * 0.113, 0.84, 0.014)
            ellipsoid(leg, at: SCNVector3(0, -0.18, 0), size: SCNVector3(0.177, 0.40, 0.185), pants)
            let shin = SCNNode()
            shin.name = "knee"
            shin.position.y = -0.37
            let boot = SCNNode()
            ellipsoid(boot, at: SCNVector3(0, -0.14, 0), size: SCNVector3(0.145, 0.34, 0.163), pants)
            railBox(boot, SCNVector3(0, -0.384, -0.047), SCNVector3(0.158, 0.15, 0.281), shoes, bevel: 0.041)
            railBox(boot, SCNVector3(0, -0.454, -0.048), SCNVector3(0.170, 0.038, 0.288), seams, bevel: 0.010)
            shin.addChildNode(boot.flattenedClone())
            leg.addChildNode(shin)
            root.addChildNode(leg)
            let arm = SCNNode()
            arm.name = "arm"
            arm.position = SCNVector3(side * 0.228, 1.34, -0.005)
            ellipsoid(arm, at: SCNVector3(side * 0.026, -0.11, 0), size: SCNVector3(0.15, 0.29, 0.162), coat)
            let elbow = SCNNode()
            elbow.name = "elbow"
            elbow.position = SCNVector3(side * 0.038, -0.23, 0)
            let hand = SCNNode()
            ellipsoid(hand, at: SCNVector3(0, -0.112, 0), size: SCNVector3(0.137, 0.27, 0.154), coat)
            railBox(hand, SCNVector3(0, -0.229, 0), SCNVector3(0.13, 0.058, 0.126), cap, bevel: 0.019)
            ellipsoid(hand, at: SCNVector3(0, -0.273, -0.012), size: SCNVector3(0.10, 0.13, 0.123), cap)
            elbow.addChildNode(hand.flattenedClone())
            arm.addChildNode(elbow)
            root.addChildNode(arm)
        }
        if style.shorter || role == .attendant { root.scale = SCNVector3(0.91, 0.89, 0.92) }
        return root
    }

    private static func face(_ style: Appearance) -> SCNNode {
        let face = SCNNode()
        let tint = (style.coat ^ style.cap) % 4
        let skin = railMaterial([0xC38970, 0xAD755B, 0xDCAB8A, 0x9B6C59][tint], rough: 0.73)
        let cheek = railMaterial([0xBA7868, 0xA56B59, 0xCB937D, 0x8E6054][tint], rough: 0.80)
        let hair = railMaterial(style.role == .attendant ? 0xAA9D91 : [0x42332E, 0x241F21, 0x68513C, 0x382B2B][tint])
        let whites = railMaterial(0xE8DCD0, rough: 0.46)
        let iris = railMaterial([0x594039, 0x53646A, 0x62654C, 0x4C3B32][tint], rough: 0.36)
        let mouth = railMaterial([0x874F46, 0x7C4941, 0xA3655D, 0x70483F][tint])
        let winterHat = railMaterial(style.cap, rough: 0.87)
        ellipsoid(face, at: SCNVector3(0, 0.031, 0.004), size: SCNVector3(0.231, 0.233, 0.231), skin, segments: 18)
        ellipsoid(face, at: SCNVector3(0, -0.049, -0.020), size: SCNVector3(0.171, 0.171, 0.173), skin, segments: 16)
        ellipsoid(face, at: SCNVector3(0, -0.16, 0), size: SCNVector3(0.125, 0.155, 0.138), skin)
        ellipsoid(face, at: SCNVector3(0, -0.021, -0.112), size: SCNVector3(0.038, 0.086, 0.042), skin)
        ellipsoid(face, at: SCNVector3(0, -0.043, -0.141), size: SCNVector3(0.058, 0.036, 0.041), skin)
        ellipsoid(face, at: SCNVector3(0, -0.091, -0.097), size: SCNVector3(0.085, 0.020, 0.026), mouth)
        ellipsoid(face, at: SCNVector3(0, -0.105, -0.095), size: SCNVector3(0.065, 0.017, 0.020), cheek)
        for side: Float in [-1, 1] {
            ellipsoid(face, at: SCNVector3(side * 0.113, -0.003, 0.002), size: SCNVector3(0.039, 0.077, 0.052), skin)
            ellipsoid(face, at: SCNVector3(side * 0.125, -0.005, -0.011), size: SCNVector3(0.018, 0.047, 0.023), cheek)
            ellipsoid(face, at: SCNVector3(side * 0.071, -0.034, -0.086), size: SCNVector3(0.067, 0.047, 0.038), cheek)
            ellipsoid(face, at: SCNVector3(side * 0.052, 0.016, -0.100), size: SCNVector3(0.055, 0.031, 0.023), cheek)
            ellipsoid(face, at: SCNVector3(side * 0.052, 0.016, -0.111), size: SCNVector3(0.045, 0.019, 0.019), whites)
            ellipsoid(face, at: SCNVector3(side * 0.049, 0.016, -0.120), size: SCNVector3(0.018, 0.017, 0.011), iris)
            ellipsoid(face, at: SCNVector3(side * 0.049, 0.016, -0.125), size: SCNVector3(0.008, 0.010, 0.004), hair)
            let brow = ellipsoid(face, at: SCNVector3(side * 0.052, 0.045, -0.107), size: SCNVector3(0.049, 0.014, 0.016), hair)
            brow.eulerAngles.z = -side * 0.14
            ellipsoid(face, at: SCNVector3(side * 0.095, 0.068, 0.018), size: SCNVector3(0.060, 0.11, 0.165), hair)
        }
        if style.role == .inspector || style.role == .driver {
            let visor = ellipsoid(face, at: SCNVector3(0, 0.106, -0.098), size: SCNVector3(0.246, 0.038, 0.136), winterHat)
            visor.eulerAngles.x = -0.13
            ellipsoid(face, at: SCNVector3(0, 0.135, 0.011), size: SCNVector3(0.255, 0.106, 0.244), winterHat)
            ellipsoid(face, at: SCNVector3(0, 0.146, -0.111), size: SCNVector3(0.040, 0.031, 0.018), railMaterial(0xD9B55E))
        } else {
            ellipsoid(face, at: SCNVector3(0, 0.137, 0.018), size: SCNVector3(0.257, 0.129, 0.251), winterHat)
            ellipsoid(face, at: SCNVector3(0, 0.100, 0.003), size: SCNVector3(0.260, 0.039, 0.254), winterHat)
            if style.role == .attendant {
                for side: Float in [-1, 1] {
                    railBox(face, SCNVector3(side * 0.054, 0.030, -0.132), SCNVector3(0.063, 0.008, 0.008), hair, bevel: 0.002)
                    railBox(face, SCNVector3(side * 0.054, -0.002, -0.128), SCNVector3(0.062, 0.008, 0.008), hair, bevel: 0.002)
                }
                railBox(face, SCNVector3(0, 0.019, -0.143), SCNVector3(0.053, 0.008, 0.010), hair, bevel: 0.002)
            }
        }
        return face.flattenedClone()
    }

    @discardableResult
    private static func ellipsoid(_ parent: SCNNode, at position: SCNVector3, size: SCNVector3,
                                  _ material: SCNMaterial, segments: Int = 10) -> SCNNode {
        let shape = SCNSphere(radius: 0.5)
        shape.segmentCount = segments
        shape.materials = [material]
        let node = SCNNode(geometry: shape)
        node.position = position
        node.scale = size
        parent.addChildNode(node)
        return node
    }
}
