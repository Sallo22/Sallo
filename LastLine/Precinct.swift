import SceneKit
import UIKit

@MainActor
final class Precinct {
    let origin: SCNVector3
    let root = SCNNode()
    let token = SCNNode()
    let equipBox = SCNNode()
    let chargeBox = SCNNode()
    private let gate = SCNNode()
    private let guardOnDuty = RailPerson(coat: 0x354956, cap: 0x2F404C, role: .officer)
    private let clerk = RailPerson(coat: 0x675C53, cap: 0x4D4B4A, shorter: true, role: .attendant)
    private var barriers: [WalkingBarrier] = []
    private var opened = false

    init(parent: SCNNode, origin: SCNVector3) {
        self.origin = origin
        root.position = origin
        parent.addChildNode(root)
        let wall = RailSurface.concrete.material(tint: 0xC4C1AF, repeatU: 5, repeatV: 3, relief: true)
        let floor = RailSurface.concrete.material(tint: 0x969D98, repeatU: 8, repeatV: 10, relief: true)
        let wood = RailSurface.boards.material(tint: 0xB9AA87, repeatU: 2, repeatV: 4, relief: true)
        let steel = RailSurface.saltSteel.material(tint: 0x60757D, shiny: true)
        let black = railMaterial(0x293438)
        let painted = railMaterial(0x6C8174, rough: 0.65)
        let warm = railMaterial(0xF5D99D, light: 0xFFE1AD)
        let glass = railMaterial(0x9EBDCB, rough: 0.21)
        glass.transparency = 0.46
        glass.writesToDepthBuffer = false
        railBox(root, SCNVector3(0, 0.052, 0), SCNVector3(10.3, 0.17, 13.1), floor, bevel: 0.03)
        railBox(root, SCNVector3(0, 3.46, 0), SCNVector3(10.68, 0.25, 13.50), black, bevel: 0.13)
        railBox(root, SCNVector3(0, 3.61, 0), SCNVector3(10.51, 0.10, 13.44), railMaterial(0xC3D0D6))
        solid(0, 1.77, -6.50, SCNVector3(10.3, 3.38, 0.23), wall)
        for side: Float in [-1, 1] {
            solid(side * 5.13, 1.77, 0, SCNVector3(0.23, 3.38, 13.02), wall)
            solid(side * 3.18, 1.77, 6.50, SCNVector3(3.90, 3.38, 0.23), wall)
            railBox(root, SCNVector3(side * 2.98, 1.69, 6.37), SCNVector3(2.42, 0.95, 0.09), black, bevel: 0.041)
            let pane = railBox(root, SCNVector3(side * 2.98, 1.69, 6.31), SCNVector3(2.24, 0.80, 0.027), glass)
            pane.name = "breakable-pane"
            railBox(root, SCNVector3(side * 1.25, 1.38, 6.56), SCNVector3(0.12, 2.56, 0.27), steel)
            railBox(root, SCNVector3(side * 5.00, 0.33, 0), SCNVector3(0.11, 0.33, 12.75), painted)
        }
        railBox(root, SCNVector3(0, 3.01, 6.50), SCNVector3(2.54, 0.74, 0.23), wall)
        plate("ДЕЖУРНАЯ ЧАСТЬ", x: 0, y: 2.87, z: 6.63, width: 2.42)
        plate("ПОСТ  ·  02", x: -3.30, y: 2.10, z: -6.36, width: 1.68)
        railBox(root, SCNVector3(0, 0.045, 7.24), SCNVector3(2.9, 0.09, 1.50), floor)
        for z: Float in [-4.7, 0.3, 4.65] {
            railBox(root, SCNVector3(0, 3.27, z), SCNVector3(2.0, 0.11, 0.28), warm, bevel: 0.028)
        }
        let light = SCNLight()
        light.type = .omni
        light.color = railColor(0xF0D8B3)
        light.intensity = 350
        light.attenuationStartDistance = 1.5
        light.attenuationEndDistance = 13
        let fixture = SCNNode()
        fixture.light = light
        fixture.position = SCNVector3(0, 2.8, 0)
        root.addChildNode(fixture)

        for side: Float in [-1, 1] {
            for index in 0..<13 {
                let x = side * (0.92 + Float(index) * 0.322)
                railBox(root, SCNVector3(x, 1.57, -2.44), SCNVector3(0.046, 2.88, 0.050), steel)
            }
            for y: Float in [0.43, 2.82] {
                railBox(root, SCNVector3(side * 2.94, y, -2.44), SCNVector3(4.12, 0.095, 0.095), steel)
            }
        }
        gate.position = SCNVector3(-0.88, 0, -2.44)
        root.addChildNode(gate)
        for index in 0..<7 {
            railBox(gate, SCNVector3(Float(index) * 0.271, 1.57, 0), SCNVector3(0.048, 2.88, 0.057), steel)
        }
        railBox(gate, SCNVector3(0.85, 1.12, 0), SCNVector3(1.71, 0.14, 0.105), steel)
        railBox(gate, SCNVector3(1.56, 1.16, 0.068), SCNVector3(0.17, 0.24, 0.10), black, bevel: 0.023)
        railBox(root, SCNVector3(0, 3.13, -2.44), SCNVector3(10.16, 0.24, 0.17), steel)

        for side: Float in [-1, 1] {
            solid(side * 3.69, 0.49, -5.23, SCNVector3(2.17, 0.19, 0.91), wood)
            for x: Float in [side * 2.91, side * 4.46] {
                railBox(root, SCNVector3(x, 0.30, -5.23), SCNVector3(0.11, 0.42, 0.71), steel)
            }
        }
        let radiator = railBox(root, SCNVector3(0, 0.65, -6.32), SCNVector3(1.8, 0.71, 0.19), painted, bevel: 0.048)
        for x in stride(from: -0.75 as Float, through: 0.76, by: 0.15) {
            railBox(radiator, SCNVector3(x, 0, 0.10), SCNVector3(0.047, 0.55, 0.03), steel)
        }
        solid(-3.23, 0.76, 1.72, SCNVector3(2.6, 1.31, 1.02), wood)
        railBox(root, SCNVector3(-3.3, 1.47, 1.52), SCNVector3(0.54, 0.10, 0.47), black, bevel: 0.034)
        railBox(root, SCNVector3(-3.3, 1.69, 1.40), SCNVector3(0.53, 0.38, 0.047), black, bevel: 0.03)
        railBox(root, SCNVector3(-3.3, 1.70, 1.43), SCNVector3(0.45, 0.28, 0.014), railMaterial(0x9DB6AA, light: 0x456053))
        for index in 0..<4 {
            railBox(root, SCNVector3(-2.41 + Float(index) * 0.17, 1.447, 1.96),
                    SCNVector3(0.15, 0.036 + Float(index) * 0.011, 0.34), index.isMultiple(of: 2) ? wall : painted)
        }
        solid(4.55, 1.18, 1.37, SCNVector3(0.82, 2.1, 2.28), painted)
        for z: Float in [0.62, 1.38, 2.15] {
            railBox(root, SCNVector3(4.11, 1.42, z), SCNVector3(0.08, 0.30, 0.098), steel, bevel: 0.025)
        }
        railBox(root, SCNVector3(3.95, 0.92, 0.35), SCNVector3(0.61, 0.14, 1.55), wood, bevel: 0.035)
        plate("СНАРЯЖЕНИЕ", x: 3.63, y: 1.98, z: -0.27, width: 1.45)
        for (box, z, color) in [(equipBox, 1.17 as Float, 0x9A603F), (chargeBox, -0.08, 0xC59A58)] {
            box.position = SCNVector3(3.91, 1.02, z)
            root.addChildNode(box)
            railBox(box, SCNVector3Zero, SCNVector3(0.43, 0.18, 0.32), railMaterial(color), bevel: 0.04)
            railBox(box, SCNVector3(0, 0.096, 0), SCNVector3(0.14, 0.025, 0.27), steel)
        }
        token.position = SCNVector3(-2.23, 0.19, -5.83)
        root.addChildNode(token)
        let disc = SCNCylinder(radius: 0.11, height: 0.026)
        disc.materials = [railMaterial(0xBF9657, metal: 0.58)]
        token.addChildNode(SCNNode(geometry: disc))
        for person in [guardOnDuty, clerk] { root.addChildNode(person.node) }
    }

    func at(_ x: Float, _ z: Float) -> SCNVector3 { SCNVector3(origin.x + x, 0.14, origin.z + z) }

    func contains(_ point: SCNVector3) -> Bool { abs(point.x - origin.x) < 5.12 && abs(point.z - origin.z) < 6.6 }

    func setCellOpen(_ value: Bool) {
        opened = value
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.42
        gate.eulerAngles.y = value ? -.pi / 2 : 0
        SCNTransaction.commit()
    }

    func permits(from old: SCNVector3, to new: SCNVector3, detained: Bool) -> Bool {
        guard abs(new.x - origin.x) < 7 && abs(new.z - origin.z) < 8 else { return !detained }
        if detained && (abs(new.x - origin.x) > 4.86 || new.z < origin.z - 6.24 || new.z > origin.z - 2.62) { return false }
        let crossing = (old.z - origin.z + 2.44) * (new.z - origin.z + 2.44) <= 0
        if crossing && abs(new.x - origin.x) <= 5.16 && (!opened || abs(new.x - origin.x) > 0.66) { return false }
        return barriers.allSatisfy { $0.letsThrough(from: old, to: new) }
    }

    func update(time: Float, viewer: SCNVector3) {
        let phase = time * 0.55
        let duty = SCNVector3(sin(phase) * 2.08, 0.14, -1.25)
        let clerkPoint = SCNVector3(-2.98, 0.14, 3.14 + sin(time * 0.71) * 1.08)
        guardOnDuty.detail(for: viewer, at: at(duty.x, duty.z))
        clerk.detail(for: viewer, at: at(clerkPoint.x, clerkPoint.z))
        guardOnDuty.pose(at: duty, angle: cos(phase) >= 0 ? -.pi / 2 : .pi / 2, step: sin(time * 8) * 0.35)
        clerk.pose(at: clerkPoint, angle: cos(time * 0.71) >= 0 ? .pi : 0, step: sin(time * 7) * 0.34)
    }

    private func solid(_ x: Float, _ y: Float, _ z: Float, _ size: SCNVector3, _ material: SCNMaterial) {
        railBox(root, SCNVector3(x, y, z), size, material)
        barriers.append(WalkingBarrier(area: RailRect(x: origin.x + x, z: origin.z + z, halfWidth: size.x / 2, halfLength: size.z / 2),
                                       top: y + size.y / 2))
    }

    private func plate(_ title: String, x: Float, y: Float, z: Float, width: CGFloat) {
        let size = CGSize(width: 440, height: 90)
        let drawing = UIGraphicsImageRenderer(size: size).image { context in
            railColor(0x344953).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            (title as NSString).draw(in: CGRect(x: 0, y: 22, width: size.width, height: 48), withAttributes: [
                .font: UIFont.systemFont(ofSize: 33, weight: .semibold),
                .foregroundColor: railColor(0xF4EEE0), .paragraphStyle: style,
            ])
        }
        let board = SCNPlane(width: width, height: 0.31)
        let finish = railMaterial(0xFFFFFF, light: 0x283638)
        finish.diffuse.contents = drawing
        board.materials = [finish]
        let label = SCNNode(geometry: board)
        label.position = SCNVector3(x, y, z)
        root.addChildNode(label)
    }
}
