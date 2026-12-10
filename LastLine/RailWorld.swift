import SceneKit
import UIKit

struct Stop {
    let name: String
    let z: Float

    static let route = [
        Stop(name: "Северная бухта", z: 0),
        Stop(name: "Старый порт", z: -8_120)
    ]
}

func railColor(_ hex: Int) -> UIColor {
    UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func railMaterial(_ hex: Int, metal: CGFloat = 0, rough: CGFloat = 0.78, light: Int? = nil) -> SCNMaterial {
    let material = SCNMaterial()
    material.lightingModel = .physicallyBased
    material.diffuse.contents = railColor(hex)
    material.roughness.contents = rough
    material.metalness.contents = metal
    if let light { material.emission.contents = railColor(light) }
    return material
}

@discardableResult
func railBox(_ parent: SCNNode, _ position: SCNVector3, _ size: SCNVector3, _ skin: SCNMaterial,
             bevel: CGFloat = 0) -> SCNNode {
    let shape = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: bevel)
    shape.materials = [skin]
    let node = SCNNode(geometry: shape)
    node.position = position
    parent.addChildNode(node)
    return node
}

struct RailRect {
    let x: Float
    let z: Float
    let halfWidth: Float
    let halfLength: Float

    func contains(_ point: SCNVector3) -> Bool {
        abs(point.x - x) < halfWidth && abs(point.z - z) < halfLength
    }
}

private struct StationRoom {
    let bounds: RailRect
    let door: Float

    func blocks(_ point: SCNVector3) -> Bool {
        let x = point.x - bounds.x
        let z = point.z - bounds.z
        let nearSide = abs(z) < bounds.halfLength + 0.22
        let nearEnd = abs(x) < bounds.halfWidth + 0.22
        let acrossDoor = abs(z - door) < 0.86
        return (nearSide && abs(x + bounds.halfWidth) < 0.23 && !acrossDoor)
            || (nearSide && abs(x - bounds.halfWidth) < 0.23)
            || (nearEnd && abs(abs(z) - bounds.halfLength) < 0.23)
    }
}

struct RailRandom {
    private var state: UInt64

    init(seed: Int) { state = UInt64(bitPattern: Int64(seed)) &+ 17 }

    mutating func next() -> Float {
        state = state &* 2_862_933_555_777_941_757 &+ 3_037_000_493
        return Float(state >> 40) / 16_777_216
    }
}

final class RailPerson {
    let node = SCNNode()
    private let legs: [SCNNode]
    private let arms: [SCNNode]
    private let knees: [SCNNode]
    private let elbows: [SCNNode]
    private let head = SCNNode()

    init(coat: Int, cap: Int, uniform: Bool = false, shorter: Bool = false) {
        let fabric = railMaterial(coat)
        let trousers = railMaterial(0x2B333C)
        let boots = railMaterial(0x1C242C)
        let skin = railMaterial(0xC59478)
        let hat = railMaterial(cap)
        railBox(node, SCNVector3(0, 1.13, 0), SCNVector3(0.42, 0.64, 0.26), fabric, bevel: 0.065)
        head.position.y = 1.55
        node.addChildNode(head)
        railBox(head, SCNVector3(0, 0, 0), SCNVector3(0.245, 0.265, 0.23), skin, bevel: 0.052)
        railBox(head, SCNVector3(0, 0.12, -0.01), SCNVector3(0.285, 0.16, 0.27), hat, bevel: 0.044)
        railBox(head, SCNVector3(0, -0.015, -0.118), SCNVector3(0.042, 0.049, 0.043), skin, bevel: 0.012)
        railBox(head, SCNVector3(0, -0.074, -0.113), SCNVector3(0.08, 0.022, 0.023), hat, bevel: 0.008)
        for side: Float in [-1, 1] {
            railBox(head, SCNVector3(side * 0.055, 0.025, -0.112), SCNVector3(0.034, 0.018, 0.015), boots)
        }
        railBox(node, SCNVector3(0, 1.14, -0.135), SCNVector3(0.019, 0.44, 0.016), boots)
        if uniform {
            let badge = railMaterial(0xE2B969, metal: 0.45)
            railBox(node, SCNVector3(0.112, 1.30, -0.14), SCNVector3(0.09, 0.055, 0.023), badge)
            railBox(head, SCNVector3(0, 0.09, -0.142), SCNVector3(0.26, 0.036, 0.12), hat, bevel: 0.012)
        } else if coat.isMultiple(of: 2) {
            railBox(node, SCNVector3(0, 1.14, 0.18), SCNVector3(0.31, 0.42, 0.21), hat, bevel: 0.052)
        }
        if shorter { node.scale = SCNVector3(0.90, 0.88, 0.90) }
        railBox(node, SCNVector3(0, 1.408, -0.055), SCNVector3(0.31, 0.10, 0.24), hat, bevel: 0.023)
        var legs: [SCNNode] = []
        var arms: [SCNNode] = []
        var knees: [SCNNode] = []
        var elbows: [SCNNode] = []
        for side: Float in [-1, 1] {
            let leg = SCNNode()
            leg.position = SCNVector3(side * 0.112, 0.83, 0)
            railBox(leg, SCNVector3(0, -0.17, 0), SCNVector3(0.17, 0.36, 0.18), trousers, bevel: 0.028)
            let knee = SCNNode()
            knee.position.y = -0.36
            leg.addChildNode(knee)
            railBox(knee, SCNVector3(0, -0.17, 0), SCNVector3(0.145, 0.36, 0.16), trousers, bevel: 0.023)
            railBox(knee, SCNVector3(0, -0.39, -0.045), SCNVector3(0.18, 0.15, 0.30), boots, bevel: 0.03)
            knees.append(knee)
            node.addChildNode(leg)
            legs.append(leg)
            let arm = SCNNode()
            arm.position = SCNVector3(side * 0.27, 1.34, 0)
            railBox(arm, SCNVector3(0, -0.12, 0), SCNVector3(0.14, 0.26, 0.17), fabric, bevel: 0.032)
            let elbow = SCNNode()
            elbow.position.y = -0.245
            arm.addChildNode(elbow)
            railBox(elbow, SCNVector3(0, -0.12, 0), SCNVector3(0.125, 0.26, 0.148), fabric, bevel: 0.024)
            railBox(elbow, SCNVector3(0, -0.255, 0), SCNVector3(0.12, 0.13, 0.15), hat, bevel: 0.027)
            elbows.append(elbow)
            node.addChildNode(arm)
            arms.append(arm)
        }
        self.legs = legs
        self.arms = arms
        self.knees = knees
        self.elbows = elbows
    }

    func pose(at position: SCNVector3, angle: Float, step: Float) {
        node.position = position
        node.eulerAngles.y = angle
        legs[0].eulerAngles.x = step
        legs[1].eulerAngles.x = -step
        arms[0].eulerAngles.x = -step * 0.66
        arms[1].eulerAngles.x = step * 0.66
        knees[0].eulerAngles.x = max(0, -step * 0.92)
        knees[1].eulerAngles.x = max(0, step * 0.92)
        elbows[0].eulerAngles.x = -0.13 - max(0, step * 0.37)
        elbows[1].eulerAngles.x = -0.13 - max(0, -step * 0.37)
        head.eulerAngles.y = step * 0.14
    }

    func seated() {
        for leg in legs { leg.eulerAngles.x = -.pi / 2 }
        for knee in knees { knee.eulerAngles.x = .pi / 2 }
    }
}

@MainActor
final class RailWorld {
    private struct Walker {
        let person: RailPerson
        let stop: Stop
        let side: Float
        let offset: Float
        let start: Float
    }

    let scene = SCNScene()
    let snow = SCNParticleSystem()
    private let snowNode = SCNNode()
    private let sun = SCNNode()
    private var refreshSky: Float = -1
    private var snowBanks: [RailRect] = []
    private var tracks: [SCNNode] = []
    private var previousPrint: SCNVector3?
    private let tiles = SCNNode()
    private let tileLength: Float = 155
    private var loadedTiles: [Int: SCNNode] = [:]
    private var lastTile: Int?
    private var rooms: [StationRoom] = []
    private var platforms: [RailRect] = []
    private var walkers: [Walker] = []
    private let timber = railMaterial(0x5C5955)
    private let ballast = railMaterial(0x525C63)
    private let powder = texturedSnow()
    private let packedSnow = railMaterial(0xB8CCD7)
    private let bark = railMaterial(0x555859)
    private let needles = railMaterial(0x394F55)
    private let icyNeedles = railMaterial(0x839CA6)
    private let stone = railMaterial(0x8B9DA8)
    private let metal = railMaterial(0x7E929C, metal: 0.65, rough: 0.32)
    private let window = railMaterial(0xD7AC72, light: 0x695030)
    private let roof = railMaterial(0x343F49, metal: 0.2)

    init() {
        buildLighting()
        buildTerrain()
        for (index, stop) in Stop.route.enumerated() { buildStation(stop, index: index) }
        buildLandmarks()
        configureSnow()
        update(around: SCNVector3(12, 0, 18), time: 0)
    }

    func floor(at point: SCNVector3) -> Float {
        if platforms.contains(where: { $0.contains(point) }) { return 0.65 }
        if rooms.contains(where: { $0.bounds.contains(point) }) { return 0.13 }
        return 0
    }

    func permits(_ point: SCNVector3) -> Bool {
        abs(point.x) < 340 && point.z < 210 && point.z > -8_380
            && !rooms.contains(where: { $0.blocks(point) })
    }

    func indoors(_ point: SCNVector3) -> Bool {
        rooms.contains { $0.bounds.contains(point) }
    }

    func clearFootprints() {
        for print in tracks { print.removeFromParentNode() }
        tracks.removeAll()
        previousPrint = nil
    }

    func traction(at point: SCNVector3) -> Float {
        if indoors(point) { return 12 }
        if snowBanks.contains(where: { $0.contains(point) }) { return 2.6 }
        return floor(at: point) > 0.5 ? 10 : 6
    }

    func printStep(at position: SCNVector3, heading: Float, phase: Float) {
        guard floor(at: position) == 0, !indoors(position), abs(position.x) > 9.5 else { return }
        if let previousPrint, hypotf(previousPrint.x - position.x, previousPrint.z - position.z) < 0.77 { return }
        previousPrint = position
        let side: Float = sin(phase) > 0 ? 1 : -1
        let printPosition = SCNVector3(position.x + cos(heading) * side * 0.13, 0.006,
                                       position.z - sin(heading) * side * 0.13)
        let foot = railBox(scene.rootNode, printPosition, SCNVector3(0.145, 0.009, 0.26), packedSnow, bevel: 0.004)
        foot.eulerAngles.y = heading
        tracks.append(foot)
        if tracks.count > 46 { tracks.removeFirst().removeFromParentNode() }
    }

    func update(around player: SCNVector3, time: Float) {
        let tile = Int(floorf(player.z / tileLength))
        if tile != lastTile {
            lastTile = tile
            let visible = (tile - 3)...(tile + 3)
            for id in Array(loadedTiles.keys) where !visible.contains(id) {
                loadedTiles.removeValue(forKey: id)?.removeFromParentNode()
            }
            for id in visible where loadedTiles[id] == nil { buildTile(id) }
        }
        let storm = min(1, max(0, -player.z / 7_000))
        if time > refreshSky || time < refreshSky - 4 {
            refreshSky = time + 0.85
            let dusk = CGFloat(0.50 + 0.5 * sin(time / 221 - 1.1))
            sun.light?.intensity = 970 - dusk * 510
            scene.background.contents = UIColor(red: 0.61 - dusk * 0.17, green: 0.70 - dusk * 0.20,
                                                blue: 0.77 - dusk * 0.12, alpha: 1)
        }
        let gust = 0.5 + 0.5 * sin(time * 0.92 + player.z * 0.012)
        scene.fogEndDistance = CGFloat(350 - 138 * storm - 32 * gust)
        let cold = CGFloat(0.30 + storm * 0.27)
        scene.fogColor = UIColor(red: cold + 0.17, green: cold + 0.24, blue: min(0.96, cold + 0.34), alpha: 1)
        let shielded = Stop.route.contains { abs($0.z - player.z - 8) < 10 && (13.8...19.5).contains(player.x) }
        snowNode.position = SCNVector3(player.x, player.y + 6.4, player.z)
        snow.birthRate = CGFloat((shielded ? 36 : 105) + (shielded ? 80 : 300) * storm + 83 * gust)
        snow.acceleration = SCNVector3(1.0 + 1.65 * gust + storm * 2.8, -0.35, 0.55 + storm)
        for walker in walkers {
            let visible = abs(walker.stop.z - player.z) < 190
            walker.person.node.isHidden = !visible
            guard visible else { continue }
            let progress = (time * 0.072 + walker.start).truncatingRemainder(dividingBy: 2)
            let out = progress < 1
            let distance = (out ? progress : 2 - progress) * 24
            let position = SCNVector3(walker.side * 13.1, 0.65, walker.stop.z + walker.offset + distance)
            walker.person.pose(at: position, angle: out ? .pi : 0, step: sin(time * 7.5 + walker.start * 9) * 0.49)
        }
    }

    func setSnowHidden(_ hidden: Bool) { snowNode.isHidden = hidden }

    private func buildLighting() {
        scene.background.contents = railColor(0x9FB3C2)
        scene.fogColor = railColor(0xA6B9C9)
        scene.fogStartDistance = 60
        scene.fogEndDistance = 350
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.color = railColor(0xC2D3EE)
        fill.light?.intensity = 630
        scene.rootNode.addChildNode(fill)
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.color = railColor(0xFFE7CB)
        sun.light?.intensity = 970
        sun.eulerAngles = SCNVector3(-0.54, -0.65, 0)
        scene.rootNode.addChildNode(sun)
    }

    private func buildTerrain() {
        let root = scene.rootNode
        railBox(root, SCNVector3(0, -0.30, -4_080), SCNVector3(775, 0.60, 8_970), powder)
        for track: Float in [-7, 0, 7] {
            railBox(root, SCNVector3(track, 0.015, -4_080), SCNVector3(3.0, 0.04, 8_525), ballast)
            for side: Float in [-1, 1] {
                railBox(root, SCNVector3(track + side * 0.73, 0.16, -4_080), SCNVector3(0.085, 0.12, 8_525), metal)
            }
        }
        for x: Float in [0, 7] {
            railBox(root, SCNVector3(x, 4.81, -4_080), SCNVector3(0.041, 0.048, 8_525), metal)
        }
        root.addChildNode(tiles)
    }

    private func buildTile(_ id: Int) {
        var random = RailRandom(seed: id * 1_031)
        let base = Float(id) * tileLength
        let tile = SCNNode()
        tile.position.z = base
        let sleeper = SCNBox(width: 2.26, height: 0.10, length: 0.26, chamferRadius: 0)
        sleeper.materials = [timber]
        for track: Float in [-7, 0, 7] {
            for step in 0..<72 {
                let node = SCNNode(geometry: sleeper)
                node.position = SCNVector3(track, 0.075, Float(step) * 2.15)
                tile.addChildNode(node)
            }
        }
        for _ in 0..<35 {
            let z = random.next() * tileLength
            let side: Float = random.next() < 0.5 ? -1 : 1
            let nearStation = Stop.route.contains { abs($0.z - (base + z)) < 64 }
            let x = side * ((nearStation ? 35 : 16) + random.next() * 124)
            let height = 4.4 + random.next() * 7.2
            let tree = SCNNode()
            tree.position = SCNVector3(x, 0, z)
            let trunk = SCNCylinder(radius: CGFloat(height * 0.035), height: CGFloat(height * 0.50))
            trunk.radialSegmentCount = 5
            trunk.materials = [bark]
            let trunkNode = SCNNode(geometry: trunk)
            trunkNode.position.y = height * 0.25
            tree.addChildNode(trunkNode)
            for tier in 0..<3 {
                let radius = height * (0.25 - Float(tier) * 0.047)
                let branch = SCNCone(topRadius: 0, bottomRadius: CGFloat(radius), height: CGFloat(height * 0.53))
                branch.radialSegmentCount = 7
                branch.materials = [tier == 1 ? icyNeedles : needles]
                let branchNode = SCNNode(geometry: branch)
                branchNode.position.y = height * (0.41 + Float(tier) * 0.19)
                tree.addChildNode(branchNode)
            }
            tile.addChildNode(tree)
        }
        for side: Float in [-1, 1] {
            let drift = SCNSphere(radius: CGFloat(20 + random.next() * 30))
            drift.segmentCount = 12
            drift.materials = [packedSnow]
            let hill = SCNNode(geometry: drift)
            hill.position = SCNVector3(side * (130 + random.next() * 70), -3, 32 + random.next() * 90)
            hill.scale = SCNVector3(1.8, 0.34 + random.next() * 0.70, 2.0)
            tile.addChildNode(hill)
        }
        let geometry = tile.flattenedClone()
        tiles.addChildNode(geometry)
        loadedTiles[id] = geometry
    }

    private func buildStation(_ stop: Stop, index: Int) {
        let group = SCNNode()
        group.position.z = stop.z
        let boards = railMaterial([0x74564B, 0x596568, 0x536576, 0x67636B][index])
        let markings = railMaterial(index == 0 ? 0xE2B664 : 0xD4855C)
        snowBanks.append(RailRect(x: 12.8, z: stop.z - 16, halfWidth: 3.4, halfLength: 4.8))
        railBox(group, SCNVector3(12.8, 0.664, -16), SCNVector3(6.7, 0.045, 9.6), railMaterial(0xA7C6DA, rough: 0.19), bevel: 0.06)
        for x: Float in [-13, -3.5, 3.5, 13] {
            let width: Float = abs(x) > 10 ? 7.6 : 2.5
            platforms.append(RailRect(x: x, z: stop.z, halfWidth: width / 2, halfLength: 56))
            railBox(group, SCNVector3(x, 0.30, 0), SCNVector3(width, 0.60, 112), stone, bevel: 0.07)
            railBox(group, SCNVector3(x, 0.626, 0), SCNVector3(width - 0.12, 0.05, 111.8), packedSnow)
            for side: Float in [-1, 1] {
                railBox(group, SCNVector3(x + side * (width / 2 - 0.23), 0.665, 0), SCNVector3(0.12, 0.025, 110), markings)
            }
        }
        for z: Float in [-54, 54] {
            railBox(group, SCNVector3(0, 0.10, z), SCNVector3(31, 0.16, 2.4), timber)
        }
        for x: Float in [-13, 13] {
            for z: Float in [-39, -19, 5, 29, 48] { addLamp(group, x: x, z: z) }
            for z: Float in [-28, 17] {
                railBox(group, SCNVector3(x + 0.8, 1.1, z), SCNVector3(0.61, 0.12, 2.7), timber, bevel: 0.035)
                railBox(group, SCNVector3(x + 1.05, 1.42, z), SCNVector3(0.12, 0.48, 2.7), timber, bevel: 0.035)
                for dz: Float in [-0.95, 0.95] {
                    railBox(group, SCNVector3(x + 0.8, 0.86, z + dz), SCNVector3(0.18, 0.46, 0.21), roof)
                }
            }
            for i in 0..<3 {
                let coats = [0xAD6748, 0x476166, 0x545277, 0x857150, 0x485668]
                let person = RailPerson(coat: coats[(i + index + (x < 0 ? 2 : 0)) % coats.count], cap: 0x2B353E)
                scene.rootNode.addChildNode(person.node)
                walkers.append(Walker(person: person, stop: stop, side: x < 0 ? -1 : 1,
                                      offset: Float(i) * 18 - 45, start: Float(i) * 0.33 + 0.18))
            }
        }
        buildRoom(group, at: stop.z, x: 21.2, z: 8, width: 9.4, length: 26, skin: boards, sign: stop.name)
        buildRoom(group, at: stop.z, x: 20.2, z: -25, width: 6.2, length: 10, skin: boards, sign: "Пункт связи")
        railBox(group, SCNVector3(16.7, 4.25, 8), SCNVector3(6, 0.25, 18), roof, bevel: 0.07)
        for z: Float in [1, 15] {
            railBox(group, SCNVector3(14.1, 2.22, z), SCNVector3(0.18, 3.66, 0.18), metal)
        }
        scene.rootNode.addChildNode(group.flattenedClone())
    }

    private func addLamp(_ group: SCNNode, x: Float, z: Float) {
        railBox(group, SCNVector3(x, 2.6, z), SCNVector3(0.10, 4.0, 0.10), roof)
        railBox(group, SCNVector3(x, 4.52, z), SCNVector3(0.60, 0.10, 0.36), window, bevel: 0.03)
        railBox(group, SCNVector3(x, 4.62, z), SCNVector3(0.65, 0.09, 0.42), roof, bevel: 0.03)
    }

    private func buildRoom(_ group: SCNNode, at station: Float, x: Float, z: Float, width: Float,
                           length: Float, skin: SCNMaterial, sign: String) {
        let h: Float = 3.60
        let halfW = width / 2
        let halfL = length / 2
        rooms.append(StationRoom(bounds: RailRect(x: x, z: station + z, halfWidth: halfW, halfLength: halfL), door: 0))
        railBox(group, SCNVector3(x, 0.06, z), SCNVector3(width, 0.14, length), timber)
        railBox(group, SCNVector3(x, h + 0.13, z), SCNVector3(width + 0.7, 0.28, length + 0.8), roof, bevel: 0.10)
        railBox(group, SCNVector3(x, h + 0.29, z), SCNVector3(width + 0.62, 0.09, length + 0.72), powder)
        for side: Float in [-1, 1] {
            railBox(group, SCNVector3(x, h / 2, z + side * halfL), SCNVector3(width, h, 0.22), skin)
            railBox(group, SCNVector3(x - halfW, h / 2, z + side * (halfL + 0.95) / 2),
                    SCNVector3(0.23, h, halfL - 0.95), skin)
            let lightZ = z + side * (halfL + 1.1) / 2
            railBox(group, SCNVector3(x - halfW, 2.08, lightZ), SCNVector3(0.28, 1.1, min(2.4, halfL - 1.1)), window, bevel: 0.04)
            railBox(group, SCNVector3(x + halfW - 0.64, 0.65, lightZ), SCNVector3(0.65, 0.18, 2.25), roof, bevel: 0.06)
            railBox(group, SCNVector3(x + halfW - 0.39, 0.96, lightZ), SCNVector3(0.13, 0.52, 2.25), timber)
        }
        railBox(group, SCNVector3(x - halfW, 2.96, z), SCNVector3(0.23, 1.28, 1.94), skin)
        railBox(group, SCNVector3(x + halfW, h / 2, z), SCNVector3(0.23, h, length), skin)
        railBox(group, SCNVector3(x, h - 0.08, z), SCNVector3(width * 0.69, 0.08, 0.14), window)
        let canvas = CGSize(width: 560, height: 110)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            railColor(0x233640).setFill()
            context.fill(CGRect(origin: .zero, size: canvas))
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            (sign as NSString).draw(in: CGRect(x: 0, y: 29, width: canvas.width, height: 52), withAttributes: [
                .font: UIFont.systemFont(ofSize: 44, weight: .semibold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph
            ])
        }
        let signMaterial = railMaterial(0xFFFFFF, light: 0x202C34)
        signMaterial.diffuse.contents = image
        let face = SCNPlane(width: 3.5, height: 0.69)
        face.materials = [signMaterial]
        let signNode = SCNNode(geometry: face)
        signNode.position = SCNVector3(x - halfW - 0.13, 2.91, z)
        signNode.eulerAngles.y = -.pi / 2
        group.addChildNode(signNode)
    }

    private func buildLandmarks() {
        let root = scene.rootNode
        let iron = railMaterial(0x724F44, metal: 0.24)
        let icedWater = railMaterial(0x667F92, metal: 0.18, rough: 0.18)
        for stop in Stop.route {
            let z = stop.z
            for i in 0..<4 {
                let sign: Float = stop.z == 0 ? 1 : -1
                let x: Float = 32 + Float(i) * 5 + sign * 2
                railBox(root, SCNVector3(x, 0.29, z - Float(i) * 9), SCNVector3(2.2, 0.55, 1.7), timber, bevel: 0.07)
                railBox(root, SCNVector3(x, 0.63, z - Float(i) * 9), SCNVector3(2.2, 0.17, 1.72), powder, bevel: 0.07)
            }
        }
        let harbor = Stop.route[1].z
        railBox(root, SCNVector3(77, 0.014, harbor), SCNVector3(71, 0.025, 166), icedWater, bevel: 0.008)
        for x: Float in [57, 78, 99] {
            railBox(root, SCNVector3(x, 5, harbor - 32), SCNVector3(0.48, 10, 0.53), iron)
            railBox(root, SCNVector3(x - 5, 10, harbor - 32), SCNVector3(11, 0.37, 0.48), iron)
            railBox(root, SCNVector3(x - 9, 7.5, harbor - 32), SCNVector3(0.10, 4.7, 0.11), metal)
        }
        for id in 0..<12 {
            let z = -2_100 - Float(id) * 29
            railBox(root, SCNVector3(0, 5.2, z), SCNVector3(21, 0.43, 0.63), stone, bevel: 0.085)
            for x: Float in [-10.2, 10.2] {
                railBox(root, SCNVector3(x, 2.61, z), SCNVector3(0.62, 5.21, 0.64), stone, bevel: 0.058)
            }
        }
        railBox(root, SCNVector3(0, 6.1, -2_260), SCNVector3(24, 1.54, 351), stone, bevel: 0.16)
    }

    private func configureSnow() {
        let flake = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in
            UIColor.white.withAlphaComponent(0.85).setFill()
            UIBezierPath(ovalIn: CGRect(x: 5, y: 5, width: 14, height: 14)).fill()
        }
        snow.particleImage = flake
        snow.emitterShape = SCNBox(width: 29, height: 3, length: 31, chamferRadius: 0)
        snow.particleLifeSpan = 5.2
        snow.particleLifeSpanVariation = 1.4
        snow.particleSize = 0.066
        snow.particleSizeVariation = 0.047
        snow.particleVelocity = 2.2
        snow.particleVelocityVariation = 0.8
        snow.emittingDirection = SCNVector3(0.32, -1, 0.15)
        snow.spreadingAngle = 22
        snow.particleColor = UIColor.white.withAlphaComponent(0.84)
        snow.blendMode = .alpha
        snow.isLocal = true
        snowNode.addParticleSystem(snow)
        scene.rootNode.addChildNode(snowNode)
    }
}

@MainActor
private func texturedSnow() -> SCNMaterial {
    let size = CGSize(width: 128, height: 128)
    let image = UIGraphicsImageRenderer(size: size).image { context in
        railColor(0xD2DFE6).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        var random = RailRandom(seed: 230)
        for _ in 0..<900 {
            let x = CGFloat(random.next() * 128), y = CGFloat(random.next() * 128)
            let length = CGFloat(0.75 + random.next() * 2.2)
            railColor(random.next() < 0.42 ? 0xB7CAD9 : 0xF5FAFC).withAlphaComponent(0.32).setFill()
            context.fill(CGRect(x: x, y: y, width: length, height: length * 0.65))
        }
    }
    let material = railMaterial(0xD2DFE6)
    material.diffuse.contents = image
    material.diffuse.wrapS = .repeat
    material.diffuse.wrapT = .repeat
    material.diffuse.contentsTransform = SCNMatrix4MakeScale(9, 12, 1)
    return material
}
