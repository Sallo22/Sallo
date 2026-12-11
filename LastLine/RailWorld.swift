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
    material.lightingModel = metal > 0.05 || rough < 0.25 ? .physicallyBased : .lambert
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
        insetDepth(at: point, padding: 0) > 0
    }

    func insetDepth(at point: SCNVector3, padding: Float) -> Float {
        min(halfWidth + padding - abs(point.x - x), halfLength + padding - abs(point.z - z))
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

@MainActor
final class RailWorld {
    private struct Walker {
        let person: RailPerson
        let stop: Stop
        let side: Float
        let offset: Float
        let start: Float
    }

    private static let runningTracks: [Float] = [-27, -20, -7, 0, 7]
    let scene = SCNScene()
    let snow = SCNParticleSystem()
    private let snowNode = SCNNode()
    private let sun = SCNNode()
    private let platformGlow = SCNNode()
    private var useLocalLights = false
    private var nightMix: CGFloat = 0.24
    private var previousSnowTint = -1
    private var refreshSky: Float = -1
    private var refreshWeather: Float = -1
    private var snowDensity: Float = 0.74
    private var fogLimit: Float = 290
    private var crowdDetail: Float = 14
    private var snowBanks: [RailRect] = []
    private var tracks: [SCNNode] = []
    private var trackIndex = 0
    private var previousPrint: SCNVector3?
    private let tiles = SCNNode()
    private let tileLength: Float = 155
    private var loadedTiles: [Int: SCNNode] = [:]
    private var forest: [SCNNode] = []
    private var clearing: SCNNode?
    private var sleepers: SCNNode?
    private var lastTile: Int?
    private var rooms: [RailRect] = []
    private var fixtures: [WalkingBarrier] = []
    private var destinations: [StationDetails] = []
    private var loadedStations: Set<Int> = []
    private var platforms: [RailRect] = []
    private var walkers: [Walker] = []
    private let timber = RailSurface.boards.material(tint: 0xCDBAA2)
    private let ballast = RailSurface.ballast.material(tint: 0xC5D0D6, repeatU: 1, repeatV: 1750)
    private let powder = RailSurface.snow.material(tint: 0xE2ECF4, repeatU: 91, repeatV: 1055)
    private let packedSnow = RailSurface.snow.material(tint: 0xCEDFEB, repeatU: 2, repeatV: 5)
    private let bark = railMaterial(0x555859)
    private let needles = RailSurface.needles.material(tint: 0xB9C9C0, repeatU: 2, repeatV: 2)
    private let icyNeedles = RailSurface.snow.material(tint: 0xADBCC9, repeatU: 1, repeatV: 2)
    private let stone = RailSurface.concrete.material(tint: 0xCAD3DB, repeatU: 2, repeatV: 10)
    private let wetIce = RailSurface.ice.material(tint: 0xDAEAED, repeatU: 2, repeatV: 2, shiny: true)
    private let trackside = RailSurface.saltSteel.material(tint: 0xB7C7CA)
    private let metal = RailSurface.steel.material(tint: 0xBFC8CB, repeatU: 1, repeatV: 2, shiny: true)
    private let window = railMaterial(0xD7AC72, light: 0x695030)
    private let roof = RailSurface.steel.material(tint: 0x7E949F, repeatU: 3, repeatV: 6)

    init() {
        buildLighting()
        buildTerrain()
        buildTileTemplates()
        makeFootprints()
        loadStation(at: 0)
        buildLandmarks()
        for vista in RideVista.allCases { vista.install(in: scene) }
        configureSnow()
        update(around: SCNVector3(12, 0, 18), time: 0)
    }

    func floor(at point: SCNVector3) -> Float {
        if platforms.contains(where: { $0.contains(point) }) { return 0.65 }
        if rooms.contains(where: { $0.contains(point) }) { return 0.13 }
        for destination in destinations {
            let height = destination.floor(at: point)
            if height > 0 { return height }
        }
        return 0
    }

    func permits(from old: SCNVector3, to new: SCNVector3) -> Bool {
        guard abs(new.x) < 340, new.z < 210, new.z > -8_380 else { return false }
        return fixtures.allSatisfy { $0.letsThrough(from: old, to: new) }
            && destinations.allSatisfy { $0.permits(from: old, to: new) }
    }

    func nearbyPoint(_ player: SCNVector3) -> StationDetails.Point? {
        destinations.lazy.compactMap { $0.point(at: player) }.first
    }

    func nearbyTraveler(_ player: SCNVector3) -> RailPerson.Traveler? {
        for walker in walkers where abs(walker.stop.z - player.z) < 65 && !walker.person.node.isHidden && !walker.person.isDown {
            let point = walker.person.node.position
            if hypotf(point.x - player.x, point.z - player.z) < 1.8 { return walker.person.profile }
        }
        return nil
    }

    func switchHarborBeacon() -> Bool { destinations.last?.toggleBeacon() ?? false }

    func indoors(_ point: SCNVector3) -> Bool {
        rooms.contains { $0.contains(point) }
    }

    private func block(_ x: Float, _ z: Float, width: Float, length: Float, top: Float) {
        let area = RailRect(x: x, z: z, halfWidth: width / 2, halfLength: length / 2)
        fixtures.append(WalkingBarrier(area: area, top: top))
    }

    func setDetail(_ value: SceneQuality) {
        switch value {
        case .fast: snowDensity = 0.46; fogLimit = 238; crowdDetail = 6.5
        case .automatic: snowDensity = 0.74; fogLimit = 280; crowdDetail = 9
        case .detailed: snowDensity = 1.0; fogLimit = 315; crowdDetail = 22
        }
        useLocalLights = value == .detailed
        sun.light?.castsShadow = value == .detailed
        sun.light?.shadowMapSize = CGSize(width: 768, height: 768)
        sun.light?.shadowRadius = 1.4
        sun.light?.maximumShadowDistance = 36
        sun.light?.shadowSampleCount = 4
    }

    func adjustSnow(density: Float) { snowDensity = density }

    func clearFootprints() {
        for print in tracks { print.isHidden = true }
        trackIndex = 0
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
        let foot = tracks[trackIndex]
        foot.position = printPosition
        foot.eulerAngles = SCNVector3(-.pi / 2, 0, heading)
        foot.isHidden = false
        trackIndex = (trackIndex + 1) % tracks.count
    }

    func update(around player: SCNVector3, time: Float, slipstream: Float = 0) {
        for index in Stop.route.indices where !loadedStations.contains(index) && abs(player.z - Stop.route[index].z) < 540 {
            loadStation(at: index)
        }
        let tile = Int(floorf(player.z / tileLength))
        if tile != lastTile {
            lastTile = tile
            let visible = (tile - 2)...(tile + 2)
            for id in Array(loadedTiles.keys) where !visible.contains(id) {
                loadedTiles.removeValue(forKey: id)?.removeFromParentNode()
            }
            for id in visible where loadedTiles[id] == nil { showTile(id) }
        }
        let storm = min(1, max(0, -player.z / 7_000))
        if time > refreshSky || time < refreshSky - 4 {
            refreshSky = time + 0.85
            nightMix = CGFloat(0.50 + 0.5 * sin(time / 221 - 1.1))
            sun.light?.intensity = 970 - nightMix * 510
            if RailSurface.sky.image != nil { scene.background.intensity = 0.95 - nightMix * 0.31 }
            else {
                scene.background.contents = UIColor(red: 0.61 - nightMix * 0.17, green: 0.70 - nightMix * 0.20,
                                                    blue: 0.77 - nightMix * 0.12, alpha: 1)
            }
        }
        snowNode.position = SCNVector3(player.x, player.y + 5.8, player.z)
        if time >= refreshWeather || time < refreshWeather - 1 {
            refreshWeather = time + 0.16
            let gust = 0.5 + 0.5 * sin(time * 0.92 + player.z * 0.012)
            scene.fogEndDistance = CGFloat(fogLimit - 83 * storm - 27 * gust)
            let cold = CGFloat(0.30 + storm * 0.27)
            scene.fogColor = UIColor(red: cold + 0.17, green: cold + 0.24, blue: min(0.96, cold + 0.34), alpha: 1)
            let shielded = Stop.route.contains { abs($0.z - player.z - 8) < 10 && (13.8...19.5).contains(player.x) }
            let wash = min(1.5, max(0, slipstream))
            snow.birthRate = CGFloat(((shielded ? 28 : 84) + (shielded ? 45 : 148) * storm + 42 * gust + wash * 30) * snowDensity)
            snow.acceleration = SCNVector3(1.0 + 1.65 * gust + storm * 2.8 + wash * 2.3, -0.35, 0.55 + storm + wash)
            updatePlatformGlow(player)
        }
        for walker in walkers {
            let cycle = (time * (0.033 + walker.start * 0.010) + walker.start).truncatingRemainder(dividingBy: 1)
            let outward = cycle < 0.46
            let walking = cycle < 0.42 || (cycle >= 0.50 && cycle < 0.92)
            let segment = min(1, max(0, (cycle - (outward ? 0 : 0.50)) / 0.42))
            let distance = (outward ? segment : 1 - segment) * (18 + walker.start * 5)
            let lane = walker.side * 13.1 - 0.64 + sin(distance * 0.15 + walker.start * 3) * 0.26
            let position = SCNVector3(lane, 0.65, walker.stop.z + walker.offset + distance)
            let visible = abs(position.z - player.z) < 86 && abs(position.x - player.x) < 60
            if walker.person.node.isHidden == visible { walker.person.node.isHidden = !visible }
            if visible {
                walker.person.detail(for: player, at: position, faceRange: crowdDetail)
                var heading: Float = outward ? .pi : 0
                if cycle > 0.42 && cycle < 0.50 { heading = .pi * (1 - (cycle - 0.42) / 0.08) }
                if cycle >= 0.92 { heading = .pi * ((cycle - 0.92) / 0.08) }
                walker.person.pose(at: position, angle: heading, step: walking ? 0.27 : 0)
            }
        }
    }

    func setSnowHidden(_ hidden: Bool) {
        if snowNode.isHidden != hidden { snowNode.isHidden = hidden }
    }

    private func makeFootprints() {
        let geometry = SCNPlane(width: 0.15, height: 0.27)
        let material = SCNMaterial()
        material.lightingModel = .constant
        let path = Bundle.main.path(forResource: "tread", ofType: "png", inDirectory: "Materials")
        let tread = path.flatMap { UIImage(contentsOfFile: $0) }
        if let tread { material.diffuse.contents = tread }
        else { material.diffuse.contents = railColor(0xA8BECA) }
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        geometry.materials = [material]
        tracks = (0..<40).map { _ in
            let foot = SCNNode(geometry: geometry)
            foot.isHidden = true
            scene.rootNode.addChildNode(foot)
            return foot
        }
    }

    private func updatePlatformGlow(_ player: SCNVector3) {
        let station = Stop.route.first { abs($0.z - player.z) < 70 }
        let close = station != nil && abs(abs(player.x) - 13) < 10
        let warm = close && abs(abs(player.x) - 13) < 4.0
        let tint = warm ? 0xF5E9D7 : 0xEDF6FF
        if previousSnowTint != tint {
            previousSnowTint = tint
            snow.particleColor = railColor(tint).withAlphaComponent(0.83)
        }
        if let station, close && useLocalLights {
            let fixtures: [Float] = [-39, -19, 5, 29, 48]
            let nearest = fixtures.min { abs(station.z + $0 - player.z) < abs(station.z + $1 - player.z) } ?? 5
            platformGlow.position = SCNVector3(player.x < 0 ? -13 : 13, 4.39, station.z + nearest)
            platformGlow.light?.intensity = 430 + nightMix * 410
            if platformGlow.isHidden { platformGlow.isHidden = false }
        } else if !platformGlow.isHidden { platformGlow.isHidden = true }
    }

    private func buildLighting() {
        if let sky = RailSurface.sky.image { scene.background.contents = sky }
        else { scene.background.contents = railColor(0x9FB3C2) }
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
        platformGlow.light = SCNLight()
        platformGlow.light?.type = .omni
        platformGlow.light?.color = railColor(0xFFE0A6)
        platformGlow.light?.attenuationStartDistance = 1
        platformGlow.light?.attenuationEndDistance = 13
        platformGlow.isHidden = true
        scene.rootNode.addChildNode(platformGlow)
    }

    private func buildTerrain() {
        let root = scene.rootNode
        railBox(root, SCNVector3(0, -0.30, -4_080), SCNVector3(775, 0.60, 8_970), powder)
        for track in Self.runningTracks {
            railBox(root, SCNVector3(track, 0.015, -4_080), SCNVector3(3.0, 0.04, 8_525), ballast)
            for side: Float in [-1, 1] {
                railBox(root, SCNVector3(track + side * 0.73, 0.16, -4_080), SCNVector3(0.085, 0.12, 8_525), metal)
            }
        }
        for x: Float in [-20, 0, 7] {
            railBox(root, SCNVector3(x, 4.81, -4_080), SCNVector3(0.041, 0.048, 8_525), metal)
        }
        root.addChildNode(tiles)
    }

    private func buildTileTemplates() {
        let rails = SCNNode()
        let tie = SCNBox(width: 2.26, height: 0.10, length: 0.26, chamferRadius: 0)
        tie.materials = [timber]
        let clamp = SCNBox(width: 0.21, height: 0.041, length: 0.25, chamferRadius: 0.009)
        clamp.materials = [railMaterial(0x5E4E46, metal: 0.24)]
        for track in Self.runningTracks {
            for step in 0..<72 {
                let node = SCNNode(geometry: tie)
                node.position = SCNVector3(track, 0.075, Float(step) * 2.15)
                rails.addChildNode(node)
                if step.isMultiple(of: 3) {
                    for side: Float in [-1, 1] {
                        let fastener = SCNNode(geometry: clamp)
                        fastener.position = SCNVector3(track + side * 0.73, 0.135, node.position.z)
                        rails.addChildNode(fastener)
                    }
                }
            }
        }
        sleepers = rails.flattenedClone()
        forest = (0..<3).map { makeForest(seed: 3_014 + $0 * 823, byStation: false) }
        clearing = makeForest(seed: 752, byStation: true)
    }

    private func makeForest(seed: Int, byStation: Bool) -> SCNNode {
        var random = RailRandom(seed: seed)
        let tile = SCNNode()
        let trunk = SCNCylinder(radius: 0.035, height: 0.50)
        trunk.radialSegmentCount = 5
        trunk.materials = [bark]
        let branches = (0..<6).map { pattern in
            (0..<4).map { tier in
                spruceTier(variant: pattern + tier, radius: 0.27 - Float(tier) * 0.049,
                           material: tier == 1 || (pattern == 3 && tier == 3) ? icyNeedles : needles)
            }
        }
        for _ in 0..<34 {
            let z = random.next() * tileLength
            let side: Float = random.next() < 0.5 ? -1 : 1
            let x = side * ((byStation ? 107 : side < 0 ? 34 : 16) + random.next() * 109)
            let height = 4.4 + random.next() * 7.2
            let tree = SCNNode()
            tree.position = SCNVector3(x, 0, z)
            tree.scale = SCNVector3(height, height, height)
            let trunkNode = SCNNode(geometry: trunk)
            trunkNode.position.y = 0.25
            tree.addChildNode(trunkNode)
            let variant = min(branches.count - 1, Int(random.next() * Float(branches.count)))
            tree.eulerAngles.y = random.next() * .pi * 2
            for (tier, geometry) in branches[variant].enumerated() {
                let branch = SCNNode(geometry: geometry)
                branch.position = SCNVector3((random.next() - 0.5) * 0.027,
                                             0.42 + Float(tier) * 0.148, (random.next() - 0.5) * 0.041)
                let width = 0.84 + random.next() * 0.24
                branch.scale = SCNVector3(width, 0.97, 1.91 - width)
                tree.addChildNode(branch)
            }
            tile.addChildNode(tree)
        }
        for side: Float in [-1, 1] {
            let drift = SCNSphere(radius: CGFloat(20 + random.next() * 30))
            drift.segmentCount = 11
            drift.materials = [packedSnow]
            let hill = SCNNode(geometry: drift)
            hill.position = SCNVector3(side * (130 + random.next() * 70), -3, 32 + random.next() * 90)
            hill.scale = SCNVector3(1.8, 0.34 + random.next() * 0.55, 2.0)
            tile.addChildNode(hill)
        }
        if !byStation {
            for i in 0..<5 {
                let z = Float(i) * 31 + 1.6
                let x: Float = i.isMultiple(of: 2) ? 10.1 : -10.1
                railBox(tile, SCNVector3(x, 0.57, z), SCNVector3(0.10, 1.14, 0.115), trackside)
                railBox(tile, SCNVector3(x, 1.04, z), SCNVector3(0.14, 0.17, 0.14), icyNeedles)
                if i.isMultiple(of: 2) {
                    railBox(tile, SCNVector3(-17.3, 2.77, z), SCNVector3(0.14, 5.54, 0.16), trackside)
                    railBox(tile, SCNVector3(-18.69, 5.16, z), SCNVector3(2.94, 0.11, 0.13), metal)
                    railBox(tile, SCNVector3(-20, 4.99, z), SCNVector3(0.09, 0.39, 0.09), metal)
                }
            }
        }
        return tile.flattenedClone()
    }

    private func showTile(_ id: Int) {
        let base = Float(id) * tileLength
        let nearStation = Stop.route.contains { $0.z + 75 >= base && $0.z - 75 <= base + tileLength }
        let tile = SCNNode()
        tile.position.z = base
        if let trees = nearStation ? clearing : forest[abs(id) % forest.count] {
            tile.addChildNode(trees.clone())
        }
        if let sleepers { tile.addChildNode(sleepers.clone()) }
        tiles.addChildNode(tile)
        loadedTiles[id] = tile
    }

    private func buildStation(_ stop: Stop, index: Int) {
        let group = SCNNode()
        group.position.z = stop.z
        let boards = index == 0 ? RailSurface.boards.material(tint: 0xB69B85, repeatU: 4, repeatV: 2, relief: true)
            : RailSurface.concrete.material(tint: 0xC1CBD0, repeatU: 4, repeatV: 2, relief: true)
        let markings = railMaterial(index == 0 ? 0xE2B664 : 0xD4855C)
        snowBanks.append(RailRect(x: 12.8, z: stop.z - 16, halfWidth: 3.4, halfLength: 4.8))
        railBox(group, SCNVector3(12.8, 0.664, -16), SCNVector3(6.7, 0.045, 9.6), wetIce, bevel: 0.06)
        for (x, z) in [(16.7 as Float, -4 as Float), (10.4, 45), (24.5, -34), (-14.6, 8)] {
            let drift = SCNSphere(radius: 0.58)
            drift.segmentCount = 10
            drift.materials = [packedSnow]
            let mound = SCNNode(geometry: drift)
            mound.position = SCNVector3(x, abs(x) < 16.8 ? 0.65 : -0.04, z)
            mound.scale = SCNVector3(1.0, 0.37, 2.7)
            group.addChildNode(mound)
        }
        let deckWidths: [(Float, Float)] = [(-30.45, 3.25), (-23.5, 2.84), (-13.64, 8.86),
                                             (-3.5, 2.5), (3.5, 2.5), (13, 7.6)]
        for (x, width) in deckWidths {
            platforms.append(RailRect(x: x, z: stop.z, halfWidth: width / 2, halfLength: 56))
            railBox(group, SCNVector3(x, 0.30, 0), SCNVector3(width, 0.60, 112), stone, bevel: 0.07)
            railBox(group, SCNVector3(x, 0.626, 0), SCNVector3(width - 0.12, 0.05, 111.8), packedSnow)
            for side: Float in [-1, 1] {
                railBox(group, SCNVector3(x + side * (width / 2 - 0.23), 0.665, 0), SCNVector3(0.12, 0.025, 110), markings)
            }
        }
        for z: Float in [-54, 54] {
            railBox(group, SCNVector3(-7.3, 0.10, z), SCNVector3(50, 0.16, 2.65), timber)
            for x: Float in [-30.3, -23.45, -16.3, -9.1] {
                railBox(group, SCNVector3(x, 0.191, z), SCNVector3(0.65, 0.021, 2.51), markings)
            }
        }
        for x: Float in [-13, 13] {
            for z: Float in [-39, -19, 5, 29, 48] {
                addLamp(group, x: x, z: z)
                block(x, stop.z + z, width: 0.13, length: 0.13, top: 4.5)
            }
            for z: Float in [-28, 17] {
                block(x + 0.84, stop.z + z, width: 0.72, length: 2.7, top: 1.65)
                railBox(group, SCNVector3(x + 0.8, 1.1, z), SCNVector3(0.61, 0.12, 2.7), timber, bevel: 0.035)
                railBox(group, SCNVector3(x + 1.05, 1.42, z), SCNVector3(0.12, 0.48, 2.7), timber, bevel: 0.035)
                for dz: Float in [-0.95, 0.95] {
                    railBox(group, SCNVector3(x + 0.8, 0.86, z + dz), SCNVector3(0.18, 0.46, 0.21), roof)
                }
            }
            for i in 0..<3 {
                let person = RailPerson.traveler(index * 4 + i + (x < 0 ? 3 : 0))
                scene.rootNode.addChildNode(person.node)
                walkers.append(Walker(person: person, stop: stop, side: x < 0 ? -1 : 1,
                                      offset: Float(i) * 18 - 45, start: Float(i) * 0.33 + 0.18))
            }
        }
        addWestPlatforms(to: group, stop: stop)
        buildRoom(group, at: stop.z, x: 21.2, z: 8, width: 9.4, length: 26, skin: boards, sign: stop.name)
        buildRoom(group, at: stop.z, x: 20.2, z: -25, width: 6.2, length: 10, skin: boards, sign: "Пункт связи")
        railBox(group, SCNVector3(16.7, 4.25, 8), SCNVector3(6, 0.25, 18), roof, bevel: 0.07)
        for z: Float in [1, 15] {
            block(14.1, stop.z + z, width: 0.18, length: 0.18, top: 4.02)
            railBox(group, SCNVector3(14.1, 2.22, z), SCNVector3(0.18, 3.66, 0.18), metal)
        }
        scene.rootNode.addChildNode(group.flattenedClone())
    }

    private func addWestPlatforms(to group: SCNNode, stop: Stop) {
        let signalDark = railMaterial(0x323837, metal: 0.38)
        let red = railMaterial(0xA74537, light: 0x7C3029)
        let green = railMaterial(0x74A38C, light: 0x4C775E)
        let rust = railMaterial(0x744C40, metal: 0.23)
        let cream = railMaterial(0xDBCDB6)
        for (index, x) in [-30.45 as Float, -23.5].enumerated() {
            for z: Float in [-36, -4, 28, 48] {
                addLamp(group, x: x, z: z)
                block(x, stop.z + z, width: 0.15, length: 0.15, top: 4.62)
            }
            railBox(group, SCNVector3(x, 3.31, 12.6), SCNVector3(index == 0 ? 2.92 : 2.10, 0.16, 10.1), roof, bevel: 0.06)
            for z: Float in [8.2, 17.0] {
                railBox(group, SCNVector3(x, 1.98, z), SCNVector3(0.14, 2.73, 0.15), trackside)
                block(x, stop.z + z, width: 0.16, length: 0.18, top: 3.46)
            }
            railBox(group, SCNVector3(x - 0.42, 1.08, 12.6), SCNVector3(0.50, 0.12, 2.4), timber, bevel: 0.035)
            railBox(group, SCNVector3(x - 0.64, 1.40, 12.6), SCNVector3(0.12, 0.43, 2.4), timber)
            for z: Float in [11.77, 13.42] {
                railBox(group, SCNVector3(x - 0.42, 0.86, z), SCNVector3(0.18, 0.39, 0.17), signalDark)
            }
            block(x - 0.44, stop.z + 12.6, width: 0.62, length: 2.4, top: 1.61)
            addTrackSign(to: group, x: x + 0.22, z: 16.91, label: index == 0 ? "ПУТЬ  5" : "ПУТИ  4–5")
        }
        for (index, track) in Self.runningTracks.enumerated() {
            let x = track + 1.81
            let z: Float = index.isMultiple(of: 2) ? -61.5 : 63
            railBox(group, SCNVector3(x, 0.15, z), SCNVector3(0.62, 0.25, 0.56), stone, bevel: 0.039)
            railBox(group, SCNVector3(x, 1.27, z), SCNVector3(0.123, 2.45, 0.13), trackside)
            railBox(group, SCNVector3(x, 2.31, z), SCNVector3(0.43, 0.65, 0.17), signalDark, bevel: 0.063)
            let sign: Float = index.isMultiple(of: 2) ? 1 : -1
            railBox(group, SCNVector3(x, 2.42, z + sign * 0.106), SCNVector3(0.14, 0.14, 0.033), index < 3 ? green : red, bevel: 0.06)
            railBox(group, SCNVector3(x, 2.21, z + sign * 0.108), SCNVector3(0.14, 0.14, 0.033), signalDark, bevel: 0.06)
            railBox(group, SCNVector3(x, 1.51, z + sign * 0.084), SCNVector3(0.27, 0.16, 0.033), cream, bevel: 0.012)
            block(x, stop.z + z, width: 0.35, length: 0.34, top: 2.7)
            let cabinet = railBox(group, SCNVector3(track - 2.30, 0.44, z - sign * 3.26), SCNVector3(0.60, 0.85, 0.41), rust, bevel: 0.048)
            railBox(cabinet, SCNVector3(0, 0.29, 0.219), SCNVector3(0.29, 0.09, 0.025), cream, bevel: 0.005)
            block(track - 2.3, stop.z + z - sign * 3.26, width: 0.60, length: 0.41, top: 0.9)
        }
    }

    private func addTrackSign(to group: SCNNode, x: Float, z: Float, label: String) {
        let size = CGSize(width: 300, height: 96)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            railColor(0x46534F).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            (label as NSString).draw(in: CGRect(x: 0, y: 25, width: size.width, height: 47), withAttributes: [
                .font: UIFont.systemFont(ofSize: 33, weight: .semibold),
                .foregroundColor: railColor(0xEEE8D6), .paragraphStyle: style,
            ])
        }
        let material = railMaterial(0xE2DFD1, light: 0x35413E)
        material.diffuse.contents = image
        material.isDoubleSided = true
        let plate = SCNPlane(width: 1.24, height: 0.41)
        plate.materials = [material]
        let fixture = SCNNode(geometry: plate)
        fixture.position = SCNVector3(x, 2.64, z)
        group.addChildNode(fixture)
    }

    private func loadStation(at index: Int) {
        guard loadedStations.insert(index).inserted else { return }
        let stop = Stop.route[index]
        buildStation(stop, index: index)
        destinations.append(StationDetails(stop: stop, port: index == 1, parent: scene.rootNode))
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
        rooms.append(RailRect(x: x, z: station + z, halfWidth: halfW, halfLength: halfL))
        block(x + halfW, station + z, width: 0.23, length: length, top: h)
        for side: Float in [-1, 1] {
            block(x, station + z + side * halfL, width: width, length: 0.22, top: h)
            block(x - halfW, station + z + side * (halfL + 0.95) / 2, width: 0.28, length: halfL - 0.95, top: h)
            block(x + halfW - 0.61, station + z + side * (halfL + 1.1) / 2, width: 0.67, length: 2.25, top: 1.25)
        }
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
        let icedWater = RailSurface.ice.material(tint: 0xB1C9DA, repeatU: 10, repeatV: 26, shiny: true)
        let harbor = Stop.route[1].z
        railBox(root, SCNVector3(77, 0.014, harbor), SCNVector3(71, 0.025, 166), icedWater, bevel: 0.008)
        for x: Float in [57, 78, 99] {
            block(x, harbor - 32, width: 0.48, length: 0.53, top: 10)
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
        snow.emitterShape = SCNBox(width: 23, height: 3, length: 24, chamferRadius: 0)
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
