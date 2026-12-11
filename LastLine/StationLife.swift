import AVFoundation
import SceneKit
import UIKit

struct PocketItem: Identifiable, Hashable {
    enum Tool: String, CaseIterable {
        case lantern, binocular, gloves, warmer, tea, monocular, crowbar, signal, keepsake

        var name: String {
            switch self {
            case .lantern: "Фонарь"
            case .binocular: "Бинокль"
            case .gloves: "Перчатки"
            case .warmer: "Грелка"
            case .tea: "Термос"
            case .monocular: "Монокуляр"
            case .crowbar: "Лом"
            case .signal: "Сигнальный пистолет"
            case .keepsake: "Жетон смотрителя"
            }
        }

        var icon: String {
            switch self {
            case .lantern: "flashlight.on.fill"
            case .binocular: "binoculars.fill"
            case .gloves: "hand.raised.fill"
            case .warmer: "sun.max"
            case .tea: "cup.and.saucer.fill"
            case .monocular: "scope"
            case .crowbar: "wrench.adjustable"
            case .signal: "sparkle"
            case .keepsake: "circle.hexagongrid"
            }
        }

        var summary: String {
            switch self {
            case .lantern: "Подсвечивает путь"
            case .binocular: "Приближает дальние детали"
            case .gloves: "Уменьшают дрожь рук"
            case .warmer: "Согревает руки на ветру"
            case .tea: "На время согревает в мороз"
            case .monocular: "Узкий обзор с сильным приближением"
            case .crowbar: "Игровое действие у служебной двери"
            case .signal: "Игровые сигнальные заряды выбивают стекло и сбивают персонажей с ног"
            case .keepsake: "На обороте выбит номер старого маяка. Можно оставить в рюкзаке."
            }
        }
    }

    let tool: Tool
    var id: Tool { tool }
}

@MainActor
final class StationLife {
    private struct Find {
        let gear: PocketItem.Tool
        let node: SCNNode
    }

    let stop: Stop
    let root = SCNNode()
    let fare: Int
    private let gateX: Float = 27.5
    private let gateZ: Float
    private let inspector = RailPerson(coat: 0x315066, cap: 0x263645, role: .inspector)
    private let commuter = RailPerson(coat: 0x985D47, cap: 0x5E4E52, shorter: true)
    private let attendant = RailPerson(coat: 0x675E7C, cap: 0x9A8B83, role: .attendant)
    private let inspectorSign = SCNNode()
    private var gateFlaps: [SCNNode] = []
    private var finds: [Find] = []
    private var paidEntry = false
    private var solids: [WalkingBarrier] = []
    private var gateUntil: Float = 0
    private var pursuitUntil: Float = 0
    private var fareReportAt: Float?
    private var caught = false
    private var opened: Float = 0
    private var commuterAngle: Float = -.pi / 2
    private var lastTime: Float = 0

    var spawn: SCNVector3 { SCNVector3(gateX + 4.3, 0, gateZ + 0.9) }
    var trackingPassenger: Bool { pursuitUntil > lastTime }

    init(stop: Stop, port: Bool, seed: Int, parent: SCNNode) {
        self.stop = stop
        fare = port ? 38 : 32
        gateZ = stop.z + (port ? -20 : 26)
        parent.addChildNode(root)
        let steel = railMaterial(0x687A81, metal: 0.36, rough: 0.47)
        let body = railMaterial(port ? 0x5C565E : 0x354A58, metal: 0.18)
        let glass = railMaterial(0x7EA4B0, rough: 0.24)
        glass.transparency = 0.52
        let green = railMaterial(0xD4EDA0, light: 0x698D38)
        let base = railMaterial(port ? 0x829499 : 0xA7B3B7)
        railBox(root, SCNVector3(gateX, 0.016, gateZ), SCNVector3(10, 0.032, 5), base)
        for side: Float in [-1, 1] {
            let start: Float = side < 0 ? stop.z - 53 : gateZ + 1.05
            let end: Float = side < 0 ? gateZ - 1.05 : stop.z + 53
            let length = end - start
            railBox(root, SCNVector3(gateX, 1.14, (start + end) / 2), SCNVector3(0.10, 0.09, length), steel)
            railBox(root, SCNVector3(gateX, 0.24, (start + end) / 2), SCNVector3(0.08, 0.09, length), steel)
            for i in 0...Int(length / 1.5) {
                let z = start + Float(i) * 1.5
                railBox(root, SCNVector3(gateX, 0.65, z), SCNVector3(0.085, 1.30, 0.095), steel)
            }
            railBox(root, SCNVector3(gateX, 0.53, gateZ + side * 0.96), SCNVector3(1.34, 1.06, 0.31), body, bevel: 0.075)
            railBox(root, SCNVector3(gateX + 0.12, 1.08, gateZ + side * 0.96), SCNVector3(0.24, 0.023, 0.18), green, bevel: 0.008)
            let hinge = SCNNode()
            hinge.position = SCNVector3(gateX, 0, gateZ + side * 0.82)
            railBox(hinge, SCNVector3(0, 0.69, -side * 0.39), SCNVector3(0.09, 0.68, 0.78), glass, bevel: 0.035)
            root.addChildNode(hinge)
            gateFlaps.append(hinge)
            solids.append(WalkingBarrier(area: RailRect(x: gateX, z: gateZ + side * 0.96, halfWidth: 0.67, halfLength: 0.16), top: 1.06))
        }
        for person in [inspector, commuter, attendant] { root.addChildNode(person.node) }
        inspector.pose(at: inspectorRest, angle: -.pi / 2, step: 0)
        addInspectorSign()
        railBox(root, SCNVector3(gateX + 2.6, 0.43, gateZ + 3.5), SCNVector3(0.64, 0.13, 1.45), body, bevel: 0.04)
        railBox(root, SCNVector3(gateX + 2.9, 0.76, gateZ + 3.5), SCNVector3(0.12, 0.62, 1.45), body)
        attendant.pose(at: SCNVector3(gateX + 2.55, 0, gateZ + 3.5), angle: .pi / 2, step: 0)
        attendant.seated()
        solids.append(WalkingBarrier(area: RailRect(x: gateX + 2.67, z: gateZ + 3.5, halfWidth: 0.39, halfLength: 0.73), top: 1.04))
        let platformGear: [PocketItem.Tool] = [.lantern, .binocular, .gloves, .warmer, .tea, .monocular]
        let candidates = platformGear.shuffled(using: seed + (port ? 79 : 13))
        let positions = [SCNVector3(12.1, 0.74, stop.z + 20), SCNVector3(22.7, 0.20, stop.z - 25),
                         SCNVector3(13.9, 0.74, stop.z - 38)]
        for (index, point) in positions.enumerated() {
            let box = railBox(root, point, SCNVector3(0.55, 0.19, 0.39), body, bevel: 0.045)
            railBox(box, SCNVector3(0, 0.106, 0), SCNVector3(0.41, 0.029, 0.06), green, bevel: 0.007)
            finds.append(Find(gear: candidates[index], node: box))
        }
    }

    func update(player: SCNVector3, time: Float, dt: Float) {
        lastTime = time
        let nearby = abs(player.z - stop.z) < 112 && abs(player.x - gateX) < 125
        if root.isHidden == nearby { root.isHidden = !nearby }
        guard nearby else { return }
        let showInspector = inspectorDistance(player) < 9
        if inspectorSign.isHidden == showInspector { inspectorSign.isHidden = !showInspector }
        let phase = time.truncatingRemainder(dividingBy: 10)
        let distance = phase < 5 ? (2.5 - phase) * 1.45 : (phase - 7.5) * 1.45
        let target: Float = phase < 5 ? .pi / 2 : -.pi / 2
        let turn = atan2f(sin(target - commuterAngle), cos(target - commuterAngle))
        commuterAngle += turn * min(1, dt * 10)
        let travelerLocation = SCNVector3(gateX + distance, 0, gateZ - 0.22)
        commuter.detail(for: player, at: travelerLocation)
        commuter.pose(at: travelerLocation, angle: commuterAngle, step: sin(time * 8) * 0.45)
        inspector.detail(for: player, at: inspector.node.position)
        attendant.detail(for: player, at: attendant.node.position)
        if abs(distance) < 0.66 { gateUntil = max(gateUntil, time + 0.98) }
        if inspectorNear(player), caught { gateUntil = max(gateUntil, time + 0.3) }
        let wantsOpen: Float = time < gateUntil ? 1 : 0
        opened += (wantsOpen - opened) * min(1, dt * 9)
        for (index, flap) in gateFlaps.enumerated() { flap.eulerAngles.y = opened * (index == 0 ? -.pi / 2 : .pi / 2) }
        guard !inspector.isDown else { return }
        let destination = trackingPassenger ? player : inspectorRest
        let current = inspector.node.position
        let dx = destination.x - current.x, dz = destination.z - current.z
        let range = hypotf(dx, dz)
        guard range > (trackingPassenger ? 1.05 : 0.2) else {
            if trackingPassenger { caught = true }
            inspector.pose(at: current, angle: atan2f(-dx, -dz), step: 0)
            return
        }
        let step = min(range, dt * (trackingPassenger ? 5.15 : 1.45))
        let point = SCNVector3(current.x + dx / range * step, abs(current.x) < 16.7 ? 0.65 : 0, current.z + dz / range * step)
        inspector.pose(at: point, angle: atan2f(-dx, -dz), step: sin(time * (trackingPassenger ? 13 : 7)) * 0.49)
    }

    func permits(from old: SCNVector3, to new: SCNVector3) -> Bool {
        guard abs(new.z - stop.z) < 58 else { return true }
        guard solids.allSatisfy({ $0.letsThrough(from: old, to: new) }) else { return false }
        for find in finds {
            let point = find.node.position
            let object = WalkingBarrier(area: RailRect(x: point.x, z: point.z, halfWidth: 0.275, halfLength: 0.20), top: point.y + 0.095)
            if !object.letsThrough(from: old, to: new, padding: 0.14) { return false }
        }
        guard abs(new.z - stop.z) < 53 else { return true }
        let entering = old.x >= gateX && new.x < gateX
        let exiting = old.x <= gateX && new.x > gateX
        guard entering || exiting else { return true }
        guard abs(new.z - gateZ) < 0.81 else { return false }
        if exiting {
            gateUntil = max(gateUntil, lastTime + 1.1)
            return true
        }
        guard opened > 0.60 else { return false }
        if paidEntry {
            paidEntry = false
        } else {
            caught = false
            pursuitUntil = lastTime + 15
            fareReportAt = lastTime + 8
        }
        return true
    }

    func nearGate(_ point: SCNVector3) -> Bool {
        abs(point.x - gateX) < 2.15 && abs(point.z - gateZ) < 1.85
    }

    func pay() {
        if trackingPassenger {
            settle()
            return
        }
        paidEntry = true
        gateUntil = lastTime + 5.5
    }

    func settle() {
        pursuitUntil = 0
        fareReportAt = nil
        caught = false
    }

    func takeFareReport(time: Float) -> Bool {
        guard let fareReportAt, time >= fareReportAt else { return false }
        self.fareReportAt = nil
        return true
    }

    func inspectorNear(_ point: SCNVector3) -> Bool {
        !inspector.isDown && inspectorDistance(point) < 2.30
    }

    private func inspectorDistance(_ point: SCNVector3) -> Float {
        hypotf(point.x - inspector.node.position.x, point.z - inspector.node.position.z)
    }

    private func addInspectorSign() {
        let size = CGSize(width: 336, height: 74)
        let font = UIFont.systemFont(ofSize: 33, weight: .semibold)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            railColor(0x243442).withAlphaComponent(0.94).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 19).fill()
            let title = "Контролёр" as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: railColor(0xFFDE9C)]
            let width = title.size(withAttributes: attributes).width
            title.draw(at: CGPoint(x: (size.width - width) / 2, y: 16), withAttributes: attributes)
        }
        let surface = SCNMaterial()
        surface.lightingModel = .constant
        surface.diffuse.contents = image
        surface.isDoubleSided = true
        surface.writesToDepthBuffer = false
        let panel = SCNPlane(width: 0.88, height: 0.194)
        panel.materials = [surface]
        inspectorSign.geometry = panel
        inspectorSign.position.y = 1.98
        inspectorSign.constraints = [SCNBillboardConstraint()]
        inspectorSign.isHidden = true
        inspector.node.addChildNode(inspectorSign)
    }

    func attendantNear(_ point: SCNVector3) -> Bool {
        hypotf(point.x - attendant.node.position.x, point.z - attendant.node.position.z) < 2.25
    }

    func nearbyFind(_ point: SCNVector3) -> PocketItem.Tool? {
        finds.first { hypotf($0.node.position.x - point.x, $0.node.position.z - point.z) < 1.45 }?.gear
    }

    func take(_ gear: PocketItem.Tool) {
        guard let index = finds.firstIndex(where: { $0.gear == gear }) else { return }
        finds.remove(at: index).node.removeFromParentNode()
    }

    private var inspectorRest: SCNVector3 { SCNVector3(gateX - 1.6, 0, gateZ + 2.6) }
}

private extension Array where Element == PocketItem.Tool {
    func shuffled(using seed: Int) -> [Element] {
        var copy = self
        var random = RailRandom(seed: seed)
        for index in copy.indices.dropLast() {
            let offset = Int(random.next() * Float(copy.count - index))
            copy.swapAt(index, index + offset)
        }
        return copy
    }
}

@MainActor
final class RailAudio {
    var volume: Float = 0.8
    private var wind: AVAudioPlayer?
    private var wheels: AVAudioPlayer?
    private var tone: AVAudioPlayer?
    private var step: AVAudioPlayer?

    init() {
        wind = makeSound(seconds: 2, looping: true, mode: 0)
        wheels = makeSound(seconds: 2, looping: true, mode: 1)
        tone = makeSound(seconds: 0.30, looping: false, mode: 2)
        step = makeSound(seconds: 0.17, looping: false, mode: 3)
    }

    func update(wind air: Float, speed: Float) {
        wind?.volume = min(0.43, air * 0.16) * volume
        wheels?.volume = min(0.31, speed / 164) * volume
        wheels?.rate = min(1.8, 0.72 + speed / 61)
    }

    func start() { wind?.play(); wheels?.play() }
    func suspend() { wind?.pause(); wheels?.pause() }
    func chime() { tone?.volume = volume; tone?.currentTime = 0; tone?.play() }
    func footstep(outside: Bool) { step?.volume = volume; step?.rate = outside ? 0.85 : 1.23; step?.currentTime = 0; step?.play() }

    private func makeSound(seconds: Double, looping: Bool, mode: Int) -> AVAudioPlayer? {
        let rate = 16_000
        let sampleCount = Int(Double(rate) * seconds)
        var bytes = Data("RIFF".utf8)
        func put<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { bytes.append(contentsOf: $0) }
        }
        put(UInt32(sampleCount * 2 + 36)); bytes.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        bytes.append(contentsOf: "data".utf8); put(UInt32(sampleCount * 2))
        var random = RailRandom(seed: 8122 + mode)
        var low: Float = 0
        for index in 0..<sampleCount {
            let t = Float(index) / Float(rate)
            let noise = random.next() * 2 - 1
            low = low * 0.92 + noise * 0.08
            let fade = min(1, min(t * 40, Float(seconds - Double(t)) * 40))
            let value: Float
            switch mode {
            case 0: value = low * 0.81 + noise * 0.11
            case 1: value = sin(t * 2 * .pi * 50) * 0.26 + low * 0.34 + sin(t * 2 * .pi * 9) * noise * 0.19
            case 2: value = sin(t * 2 * .pi * (t < 0.14 ? 630 : 840)) * 0.20
            default: value = (low * 0.57 + noise * 0.16) * max(0, 1 - t * 5.5)
            }
            put(Int16(value * fade * 23_000))
        }
        guard let player = try? AVAudioPlayer(data: bytes) else { return nil }
        player.enableRate = true
        player.volume = looping ? 0 : 0.55
        player.numberOfLoops = looping ? -1 : 0
        player.prepareToPlay()
        return player
    }
}
