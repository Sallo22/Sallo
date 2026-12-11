import SceneKit
import UIKit

struct WalkingBarrier {
    let area: RailRect
    let top: Float

    func letsThrough(from old: SCNVector3, to new: SCNVector3, padding: Float = 0.19) -> Bool {
        guard new.y < top - 0.06 else { return true }
        let next = area.insetDepth(at: new, padding: padding)
        return next <= 0 || next <= area.insetDepth(at: old, padding: padding) + 0.001
    }
}

@MainActor
final class StationDetails {
    enum Point: String, Hashable {
        case lookout = "Смотровая Бухты"
        case notice = "Лесная тропа"
        case beacon = "Портовый маяк"
        case manifest = "Журнал Старого порта"

        var action: String {
            switch self {
            case .lookout: "Снять панораму"
            case .notice: "Прочитать табличку"
            case .beacon: "Переключить маяк"
            case .manifest: "Открыть журнал"
            }
        }
    }

    private struct Surface {
        let area: RailRect
        let low: Float
        let high: Float

        func height(at point: SCNVector3) -> Float? {
            guard area.contains(point) else { return nil }
            let progress = (point.x - area.x + area.halfWidth) / (area.halfWidth * 2)
            return low + (high - low) * progress
        }
    }

    private struct Place {
        let point: Point
        let position: SCNVector3
    }

    private let root = SCNNode()
    private let sceneParent: SCNNode
    private var surfaces: [Surface] = []
    private var barriers: [WalkingBarrier] = []
    private var places: [Place] = []
    private var beacon: SCNNode?
    private var glow: SCNMaterial?
    private let stationZ: Float
    private let timber = RailSurface.boards.material(tint: 0xCDB69C, repeatU: 3, repeatV: 2)
    private let iron = RailSurface.steel.material(tint: 0x9EB2BC, shiny: true)
    private let ivory = RailSurface.concrete.material(tint: 0xF5F6F0)
    private let amber = railMaterial(0xE2B575, light: 0x7B532E)
    private let orange = railMaterial(0xAD583C)

    init(stop: Stop, port: Bool, parent: SCNNode) {
        stationZ = stop.z
        sceneParent = parent
        root.position.z = stop.z
        if port { buildHarbor() } else { buildLookout() }
        if let glow, let lit = root.childNodes.first(where: { $0.geometry?.firstMaterial === glow }) {
            let world = root.convertPosition(lit.position, to: nil)
            parent.addChildNode(lit)
            lit.position = world
        }
        parent.addChildNode(root.flattenedClone())
    }

    func floor(at point: SCNVector3) -> Float {
        guard abs(point.z - stationZ) < 92, point.x > 29 else { return 0 }
        return surfaces.compactMap { $0.height(at: point) }.max() ?? 0
    }

    func permits(from old: SCNVector3, to new: SCNVector3) -> Bool {
        guard abs(new.z - stationZ) < 92, new.x > 29 else { return true }
        return barriers.allSatisfy { $0.letsThrough(from: old, to: new) }
    }

    func point(at player: SCNVector3) -> Point? {
        guard abs(player.z - stationZ) < 92, player.x > 29 else { return nil }
        return places.first {
            hypotf(player.x - $0.position.x, player.z - $0.position.z) < 2.15 && abs(player.y - $0.position.y) < 0.94
        }?.point
    }

    func toggleBeacon() -> Bool {
        guard let beacon, let glow else { return false }
        beacon.isHidden.toggle()
        glow.emission.contents = railColor(beacon.isHidden ? 0x302722 : 0xFFF9B2)
        return !beacon.isHidden
    }

    private func floorStrip(from start: Float, to end: Float, width: Float, z: Float, low: Float, high: Float,
                            finish: SCNMaterial, railings: Bool) {
        let x = (start + end) / 2
        let length = end - start
        let angle = atan2f(high - low, length)
        let top = (high + low) / 2
        let deck = railBox(root, SCNVector3(x, top - 0.084, z), SCNVector3(hypotf(length, high - low), 0.16, width), finish)
        deck.eulerAngles.z = angle
        surfaces.append(Surface(area: RailRect(x: x, z: stationZ + z, halfWidth: length / 2 + 0.015, halfLength: width / 2),
                                low: low, high: high))
        let number = max(1, Int(length / 1.07))
        for step in 0..<number {
            let fraction = Float(step) / Float(number)
            let p = start + length * fraction + 0.19
            let h = low + (high - low) * fraction
            railBox(root, SCNVector3(p, h + 0.007, z), SCNVector3(0.022, 0.016, width - 0.10), timber)
        }
        guard railings else { return }
        for side: Float in [-1, 1] {
            let edge = z + side * (width / 2 - 0.075)
            for i in 0...number where i.isMultiple(of: 3) || i == number {
                let progress = Float(i) / Float(number)
                let y = low + (high - low) * progress + 0.51
                railBox(root, SCNVector3(start + length * progress, y, edge), SCNVector3(0.077, 1.04, 0.087), iron)
            }
            let handrail = railBox(root, SCNVector3(x, top + 0.98, edge), SCNVector3(hypotf(length, high - low), 0.085, 0.09), iron, bevel: 0.014)
            handrail.eulerAngles.z = angle
            barriers.append(WalkingBarrier(area: RailRect(x: x, z: stationZ + edge, halfWidth: length / 2, halfLength: 0.054), top: max(high, low) + 1.05))
        }
    }

    private func solidBox(_ x: Float, _ centerY: Float, _ z: Float, _ size: SCNVector3, _ finish: SCNMaterial, bevel: CGFloat = 0) {
        railBox(root, SCNVector3(x, centerY, z), size, finish, bevel: bevel)
        barriers.append(WalkingBarrier(area: RailRect(x: x, z: stationZ + z, halfWidth: size.x / 2, halfLength: size.z / 2),
                                       top: centerY + size.y / 2))
    }

    private func sign(_ title: String, x: Float, y: Float, z: Float, rotation: Float, tint: Int = 0x283D45) {
        let size = CGSize(width: 520, height: 110)
        let picture = UIGraphicsImageRenderer(size: size).image { context in
            railColor(tint).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let font = UIFont.systemFont(ofSize: 41, weight: .semibold)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            (title as NSString).draw(in: CGRect(x: 10, y: 30, width: 500, height: 54), withAttributes: [
                .font: font, .foregroundColor: UIColor.white, .paragraphStyle: paragraph,
            ])
        }
        let printMaterial = SCNMaterial()
        printMaterial.lightingModel = .constant
        printMaterial.diffuse.contents = picture
        let panel = SCNPlane(width: 2.2, height: 0.46)
        panel.materials = [printMaterial]
        let node = SCNNode(geometry: panel)
        node.position = SCNVector3(x, y, z)
        node.eulerAngles.y = rotation
        root.addChildNode(node)
    }

    private func buildLookout() {
        let wood = RailSurface.boards.material(tint: 0xD4B49A, repeatU: 13, repeatV: 3, relief: true)
        let snow = railMaterial(0xC8D7DA)
        floorStrip(from: 32, to: 48, width: 3.40, z: 31, low: 0, high: 0, finish: wood, railings: false)
        floorStrip(from: 48, to: 61, width: 3.40, z: 31, low: 0, high: 2.45, finish: wood, railings: true)
        floorStrip(from: 61, to: 72, width: 3.40, z: 31, low: 2.45, high: 2.45, finish: wood, railings: true)
        solidBox(72.04, 2.96, 31, SCNVector3(0.12, 1.03, 3.35), iron, bevel: 0.025)
        for x: Float in [54, 60, 67, 71] {
            for z: Float in [29.5, 32.5] {
                let height = min(2.42, (x - 48) * 0.19)
                solidBox(x, height / 2, z, SCNVector3(0.18, height, 0.18), timber)
            }
        }
        let canopy = railBox(root, SCNVector3(66.2, 5.19, 31), SCNVector3(6, 0.26, 4), timber, bevel: 0.09)
        railBox(canopy, SCNVector3(0, 0.17, 0), SCNVector3(5.96, 0.13, 3.94), snow, bevel: 0.08)
        for z: Float in [29.38, 32.62] {
            solidBox(64, 3.75, z, SCNVector3(0.14, 2.65, 0.14), timber)
            solidBox(68.7, 3.75, z, SCNVector3(0.14, 2.65, 0.14), timber)
        }
        railBox(root, SCNVector3(64.08, 4.12, 29.41), SCNVector3(0.16, 0.27, 0.14), amber, bevel: 0.049)
        railBox(root, SCNVector3(36.8, 1.12, 29.0), SCNVector3(0.11, 2.23, 0.14), timber)
        sign("ЛЕСНАЯ ТРОПА  →", x: 36.8, y: 1.88, z: 29.12, rotation: 0)
        sign("СМОТРОВАЯ", x: 64.9, y: 4.61, z: 29.45, rotation: .pi)
        places.append(Place(point: .notice, position: SCNVector3(36.8, 0, stationZ + 30.5)))
        places.append(Place(point: .lookout, position: SCNVector3(70.2, 2.45, stationZ + 31)))
        let pine = railMaterial(0x374C43)
        for (x, z) in [(42 as Float, 23 as Float), (48, 41), (53, 20), (67, 19), (81, 35), (86, 24), (79, 45)] {
            solidBox(x, 1.32, z, SCNVector3(0.30, 2.64, 0.30), timber)
            for tier in 0..<3 {
                let branch = SCNCone(topRadius: 0, bottomRadius: 1.44 - CGFloat(tier) * 0.24, height: 2.85)
                branch.radialSegmentCount = 10
                branch.materials = [tier == 1 ? snow : pine]
                let node = SCNNode(geometry: branch)
                node.position = SCNVector3(x, 2.28 + Float(tier) * 1.12, z)
                root.addChildNode(node)
            }
        }
    }

    private func buildHarbor() {
        let dock = RailSurface.concrete.material(tint: 0xD3DFDF, repeatU: 18, repeatV: 3, relief: true)
        let crate = RailSurface.boards.material(tint: 0xE3B486, repeatU: 2, repeatV: 2)
        floorStrip(from: 32, to: 46, width: 4.4, z: -16, low: 0, high: 0.58, finish: dock, railings: false)
        floorStrip(from: 46, to: 87, width: 4.4, z: -16, low: 0.58, high: 0.58, finish: dock, railings: true)
        solidBox(86.97, 1.09, -16, SCNVector3(0.10, 1.05, 4.39), iron)
        for x: Float in [49, 56, 63, 70, 77, 84] {
            for z: Float in [-17.96, -14.04] {
                solidBox(x, 0.23, z, SCNVector3(0.28, 0.89, 0.30), iron, bevel: 0.034)
                railBox(root, SCNVector3(x, 1.64, z), SCNVector3(0.18, 0.29, 0.19), amber, bevel: 0.04)
            }
        }
        for (x, z) in [(38 as Float, -12 as Float), (43, -9), (57, -22), (54, -11), (69, -21)] {
            solidBox(x, 0.58, z, SCNVector3(2.1, 1.15, 1.75), crate, bevel: 0.05)
            for side: Float in [-1, 1] {
                railBox(root, SCNVector3(x + side * 0.79, 0.58, z), SCNVector3(0.12, 1.17, 1.80), iron)
            }
        }
        solidBox(81.5, 1.05, -17.25, SCNVector3(0.42, 0.93, 0.48), orange, bevel: 0.04)
        railBox(root, SCNVector3(81.5, 1.53, -17.25), SCNVector3(0.47, 0.08, 0.51), ivory, bevel: 0.015)
        solidBox(84.75, 2.07, -17.27, SCNVector3(0.38, 2.97, 0.38), orange, bevel: 0.05)
        railBox(root, SCNVector3(84.75, 3.59, -17.27), SCNVector3(0.59, 0.17, 0.59), ivory, bevel: 0.06)
        let beaconMaterial = railMaterial(0xEBC670, light: 0x302722)
        glow = beaconMaterial
        railBox(root, SCNVector3(84.75, 3.74, -17.27), SCNVector3(0.48, 0.20, 0.48), beaconMaterial, bevel: 0.055)
        let lamp = SCNNode()
        lamp.position = SCNVector3(84.75, 4.05, stationZ - 17.27)
        lamp.light = SCNLight()
        lamp.light?.type = .omni
        lamp.light?.color = railColor(0xFFE6A5)
        lamp.light?.intensity = 860
        lamp.light?.attenuationEndDistance = 32
        lamp.isHidden = true
        sceneParent.addChildNode(lamp)
        beacon = lamp
        sign("ПРИЧАЛ", x: 49, y: 1.62, z: -14.14, rotation: .pi)
        solidBox(40, 0.52, -18.85, SCNVector3(1.42, 1.04, 0.91), iron, bevel: 0.05)
        railBox(root, SCNVector3(40, 1.07, -18.85), SCNVector3(0.72, 0.05, 0.49), ivory, bevel: 0.031)
        sign("ЖУРНАЛ ПРИЧАЛА", x: 40, y: 1.60, z: -18.77, rotation: 0)
        for x: Float in [57.1, 68.6, 81.7] {
            let chain = SCNTorus(ringRadius: 0.15, pipeRadius: 0.025)
            chain.ringSegmentCount = 12
            chain.pipeSegmentCount = 5
            chain.materials = [iron]
            for index in 0..<3 {
                let link = SCNNode(geometry: chain)
                link.position = SCNVector3(x + Float(index) * 0.24, 0.63, -17.5 + Float(index) * 0.071)
                link.eulerAngles.z = index.isMultiple(of: 2) ? 0.03 : 0.30
                root.addChildNode(link)
            }
        }
        places.append(Place(point: .manifest, position: SCNVector3(40, 0, stationZ - 17.20)))
        places.append(Place(point: .beacon, position: SCNVector3(81.5, 0.58, stationZ - 16.02)))
    }
}
