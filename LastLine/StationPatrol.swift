import SceneKit
import UIKit

@MainActor
final class StationPatrol {
    struct EscortView {
        let feet: SCNVector3
        let heading: Float
        let seated: Bool
    }

    enum Event {
        case spotted, escaped, caught, entered, released
    }

    private struct Report {
        var count: Int
        let stop: Stop
    }

    private enum Phase {
        case idle, waiting, pursuit, escort, cell, release
    }

    private let scene: SCNNode
    private var report: Report?
    private var phase = Phase.idle
    private var officers: [RailPerson] = []
    private var car: PatrolCar?
    private var precinct: Precinct?
    private var phaseAt: Float = 0
    private var walkToCar: Float = 6
    private var sentence: Float = 0
    private var nextReply: Float = 0
    private var extraTime = 0
    private var apprehendedAt = SCNVector3Zero
    private var groundHeight: Float = 0
    private var nextSceneUpdate: Float = 0
    private(set) var event: Event?
    private(set) var gearTaken = false
    private(set) var tokenTaken = false
    private(set) var chargesTaken = false

    var constrained: Bool { phase == .escort || phase == .release }
    var detained: Bool { phase == .cell }
    var rightsRestricted: Bool { constrained || detained }
    var phaseLabel: String? {
        switch phase {
        case .escort: "Задержание"
        case .release: "Выпускают"
        case .pursuit: "Патруль ищет тебя"
        case .idle, .waiting, .cell: nil
        }
    }

    init(parent: SCNNode) { scene = parent }

    func reset() {
        clearPatrol()
        precinct?.root.removeFromParentNode()
        precinct = nil
        report = nil
        phase = .idle
        event = nil
        gearTaken = false
        tokenTaken = false
        chargesTaken = false
    }

    @discardableResult
    func complaint(from origin: Stop, toward destination: Stop? = nil, severity: Int = 1) -> Stop? {
        guard !rightsRestricted else { return nil }
        if let report {
            let count = min(3, report.count + severity)
            self.report?.count = count
            if phase == .waiting, car != nil { addOfficers(amount: count) }
            return report.stop
        }
        let next = destination.flatMap { $0.z != origin.z ? $0 : nil }
            ?? Stop.route.first { $0.z != origin.z } ?? origin
        report = Report(count: min(3, severity), stop: next)
        phase = .waiting
        return next
    }

    func tick(player: SCNVector3, grounded: Bool, time: Float, dt: Float, world: RailWorld) -> EscortView? {
        event = nil
        if let precinct {
            precinct.root.isHidden = abs(player.z - precinct.origin.z) > 160
            if !precinct.root.isHidden && time >= nextSceneUpdate {
                nextSceneUpdate = time + 0.045
                precinct.update(time: time, viewer: player)
            }
        }
        switch phase {
        case .idle:
            return nil
        case .waiting, .pursuit:
            updatePatrol(player: player, grounded: grounded, time: time, dt: dt, world: world)
        case .escort:
            return escort(time: time)
        case .cell:
            if time >= sentence {
                phaseAt = time
                phase = .release
                apprehendedAt = player
                precinct?.setCellOpen(true)
            }
        case .release:
            guard let precinct else { return nil }
            let t = min(1, (time - phaseAt) / 3)
            let turn = precinct.at(0, -3.72)
            let entry = precinct.at(0, 3.9)
            let point = t < 0.32 ? mix(apprehendedAt, turn, t / 0.32) : mix(turn, entry, (t - 0.32) / 0.68)
            if t >= 1 {
                phase = .idle
                event = .released
                clearPatrol()
            }
            return EscortView(feet: point, heading: .pi, seated: false)
        }
        return nil
    }

    func timeLeft(at time: Float) -> Int { max(0, Int(ceil(sentence - time))) }

    func speakFromCell(at time: Float) -> Int? {
        guard detained, time >= nextReply, extraTime < 60 else { return nil }
        nextReply = time + 5.5
        extraTime += 15
        sentence += 15
        return 15
    }

    func nearCellGate(_ point: SCNVector3) -> Bool {
        detained && precinct.map { distance(point, $0.at(0, -2.85)) < 2 } == true
    }

    func nearToken(_ point: SCNVector3) -> Bool {
        !tokenTaken && precinct.map { distance(point, $0.at(-2.2, -5.8)) < 1.6 } == true
    }

    func takeToken() {
        tokenTaken = true
        precinct?.token.isHidden = true
    }

    func nearEquipment(_ point: SCNVector3) -> Bool {
        !rightsRestricted && precinct.map { distance(point, $0.at(3.55, 1.3)) < 1.45 } == true
    }

    func takeGear() {
        gearTaken = true
        precinct?.equipBox.isHidden = true
    }

    func nearCharges(_ point: SCNVector3) -> Bool {
        !rightsRestricted && !chargesTaken && precinct.map { distance(point, $0.at(3.55, -0.17)) < 1.15 } == true
    }

    func takeCharges() {
        chargesTaken = true
        precinct?.chargeBox.isHidden = true
    }

    func floor(at point: SCNVector3) -> Float { precinct?.contains(point) == true ? 0.14 : 0 }

    func permits(from old: SCNVector3, to new: SCNVector3) -> Bool {
        if let car, distance(new, car.root.position) < 3.5,
           !WalkingBarrier(area: RailRect(x: car.root.position.x, z: car.root.position.z, halfWidth: 2.43, halfLength: 1.11),
                           top: 1.92).letsThrough(from: old, to: new) { return false }
        return precinct?.permits(from: old, to: new, detained: detained) ?? true
    }

    func indoors(_ point: SCNVector3) -> Bool { precinct?.contains(point) == true }

    private func updatePatrol(player: SCNVector3, grounded: Bool, time: Float, dt: Float, world: RailWorld) {
        guard let report else { return }
        let stationDistance = abs(player.z - report.stop.z)
        guard stationDistance < 170 else {
            if phase == .pursuit && time - phaseAt > 10 { escape() }
            return
        }
        if car == nil, stationDistance < 105, abs(player.x) < 86 {
            car = PatrolCar(parent: scene, at: parkingSpot(for: report.stop))
            addOfficers(amount: report.count)
        }
        guard !officers.isEmpty else { return }
        car?.lights(time: time)
        let nearest = officers.filter { !$0.isDown }.map { distance(player, $0.node.position) }.min()
        if nearest == nil {
            if phase == .pursuit { escape() }
            return
        }
        if phase == .waiting, grounded, let nearest, nearest < 17, stationDistance < 64 {
            phase = .pursuit
            phaseAt = time
            event = .spotted
        }
        guard phase == .pursuit else {
            for officer in officers { officer.detail(for: player, at: officer.node.position) }
            return
        }
        let span = time - phaseAt
        if (span > 28 && (nearest ?? 0) > 7) || stationDistance > 97 || abs(player.x) > 102 {
            escape()
            return
        }
        guard grounded else { return }
        for (index, officer) in officers.enumerated() where !officer.isDown {
            let old = officer.node.position
            let range = distance(player, old)
            if range < 1.22 && abs(player.y - old.y) < 0.83 && span > 0.92 {
                apprehendedAt = player
                phase = .escort
                phaseAt = time
                if let car { walkToCar = min(13, max(4, distance(player, car.root.position) / 4.1)) }
                event = .caught
                groundHeight = player.y
                let origin = SCNVector3(84, 0, report.stop.z + 68)
                if precinct?.origin.z != origin.z {
                    precinct?.root.removeFromParentNode()
                    precinct = Precinct(parent: scene, origin: origin)
                    tokenTaken = false
                    gearTaken = false
                    chargesTaken = false
                }
                precinct?.setCellOpen(true)
                return
            }
            let lead: Float = index == 0 ? 0 : (index.isMultiple(of: 2) ? 1.6 : -1.6)
            let target = SCNVector3(player.x + (range > 4 ? lead : 0), player.y, player.z)
            let speed: Float = 4.45 + Float(officers.count - 1) * 0.32
            let candidate = advance(old, toward: target, amount: min(range, speed * dt))
            let lateral = SCNVector3(candidate.x, old.y, old.z)
            let forward = SCNVector3(old.x, old.y, candidate.z)
            let step = [candidate, lateral, forward].first { world.permits(from: old, to: $0) } ?? old
            let point = SCNVector3(step.x, world.floor(at: step), step.z)
            officer.detail(for: player, at: point)
            officer.pose(at: point, angle: heading(from: old, to: target), step: sin(time * 13 + Float(index)) * 0.53)
        }
    }

    private func addOfficers(amount: Int) {
        guard let stop = report?.stop, amount > officers.count else { return }
        let positions: [(Float, Float)] = [(13, 15), (3.4, -10), (-11.6, 12)]
        for index in officers.count..<amount {
            let colors = [0x273745, 0x323C46, 0x364959]
            let officer = RailPerson(coat: colors[index], cap: 0x25343D, shorter: index == 1, role: .officer)
            let point = SCNVector3(positions[index].0, 0.65, stop.z + positions[index].1)
            officer.pose(at: point, angle: index == 1 ? .pi / 2 : 0, step: 0)
            scene.addChildNode(officer.node)
            officers.append(officer)
        }
    }

    private func escape() {
        phase = .idle
        event = .escaped
        clearPatrol()
    }

    private func clearPatrol() {
        for officer in officers { officer.node.removeFromParentNode() }
        officers.removeAll()
        car?.root.removeFromParentNode()
        car = nil
        report = nil
    }

    private func parkingSpot(for stop: Stop) -> SCNVector3 { SCNVector3(23, 0, stop.z + 43) }

    private func escort(time: Float) -> EscortView? {
        guard let car, let precinct, let report else { return nil }
        let elapsed = time - phaseAt
        let t = elapsed - walkToCar + 3.55
        let base = parkingSpot(for: report.stop)
        let door = car.at(1.63, 0, 0.80)
        let seat = car.at(0.44, 0.42, 0.78)
        if t < 4.5 {
            car.setDoor(2, open: min(1, max(0, (t - 3.55) * 2.25)))
            let walking = min(1, max(0, (elapsed - 0.95) / max(0.5, walkToCar - 0.56)))
            let point = mix(SCNVector3(apprehendedAt.x, groundHeight, apprehendedAt.z), door, walking)
            for (index, officer) in officers.enumerated() where !officer.isDown {
                let position = mix(officer.node.position, SCNVector3(point.x - 0.9 + Float(index) * 0.76, point.y, point.z - 0.68), 0.16)
                officer.pose(at: position, angle: heading(from: point, to: door), step: sin(t * 11) * walking * 0.46)
            }
            return EscortView(feet: point, heading: walking >= 0.99 ? heading(from: door, to: seat) : heading(from: apprehendedAt, to: door), seated: false)
        }
        if t < 7.5 {
            let entering = min(1, (t - 4.5) / 0.68)
            car.setDoor(2, open: 1 - min(1, max(0, (t - 5.2) / 0.55)))
            for (index, officer) in officers.enumerated() where !officer.isDown {
                let side: Float = index == 1 ? 1 : -1
                let z: Float = index == 2 ? 0.78 : -0.78
                let timer = t - 5.45 - Float(index) * 0.16
                let nearDoor = car.at(side * 1.40, 0, z)
                let officerSeat = car.at(side * 0.52, 0.39, z)
                if timer < 0.55 {
                    officer.pose(at: mix(officer.node.position, nearDoor, 0.13), angle: heading(from: nearDoor, to: officerSeat), step: sin(t * 12) * 0.42)
                } else {
                    let progress = min(1, (timer - 0.55) / 0.82)
                    car.setDoor(index == 0 ? 0 : index == 1 ? 1 : 3, open: sin(progress * .pi))
                    officer.pose(at: mix(nearDoor, officerSeat, progress), angle: -.pi / 2, step: 0)
                    if progress > 0.6 { officer.seated() }
                }
            }
            return EscortView(feet: mix(door, seat, entering), heading: -.pi / 2, seated: entering > 0.45)
        }
        let parking = SCNVector3(precinct.origin.x - 7.6, 0, precinct.origin.z + 8.2)
        if t < 13.9 {
            car.root.position = mix(base, parking, ease((t - 7.5) / 6.4))
            car.lights(time: time)
            for (index, officer) in officers.enumerated() where !officer.isDown {
                let location = car.at(index == 1 ? 0.52 : -0.52, 0.39, index == 2 ? 0.78 : -0.78)
                officer.pose(at: location, angle: -.pi / 2, step: 0)
                officer.seated()
            }
            return EscortView(feet: car.at(0.44, 0.42, 0.78), heading: -.pi / 2, seated: true)
        }
        car.root.position = parking
        let exit = car.at(1.62, 0, 0.78)
        let entry = precinct.at(0, 6.45)
        let cell = precinct.at(0.2, -4.85)
        let point: SCNVector3
        if t < 14.85 {
            car.setDoor(2, open: min(1, (t - 13.9) * 2))
            point = mix(car.at(0.44, 0.42, 0.78), exit, min(1, (t - 13.9) / 0.95))
        } else if t < 16.65 {
            car.setDoor(2, open: max(0, 1 - (t - 14.85) * 2.3))
            point = mix(exit, entry, (t - 14.85) / 1.8)
        } else {
            point = mix(entry, cell, min(1, (t - 16.65) / 3.35))
        }
        for (index, officer) in officers.enumerated() where !officer.isDown {
            if t > 14.8 + Float(index) * 0.4 {
                officer.pose(at: SCNVector3(point.x - 0.68 + Float(index) * 0.61, point.y, point.z + 0.87),
                             angle: heading(from: point, to: t < 16.65 ? entry : cell), step: sin(t * 12) * 0.39)
            }
        }
        if t >= 20 {
            precinct.setCellOpen(false)
            sentence = time + 120
            extraTime = 0
            nextReply = time + 2
            phase = .cell
            event = .entered
        }
        let angle = t < 14.85 ? heading(from: seat, to: exit) : t < 16.65 ? heading(from: exit, to: entry) : 0
        return EscortView(feet: point, heading: angle, seated: t < 14.3)
    }
}

private func mix(_ a: SCNVector3, _ b: SCNVector3, _ t: Float) -> SCNVector3 {
    SCNVector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
}

private func ease(_ t: Float) -> Float { t * t * (3 - 2 * t) }

private func distance(_ a: SCNVector3, _ b: SCNVector3) -> Float { hypotf(a.x - b.x, a.z - b.z) }

private func heading(from a: SCNVector3, to b: SCNVector3) -> Float { atan2f(a.x - b.x, a.z - b.z) }

private func advance(_ origin: SCNVector3, toward target: SCNVector3, amount: Float) -> SCNVector3 {
    mix(origin, target, min(1, amount / max(0.01, distance(origin, target))))
}

@MainActor
private final class PatrolCar {
    let root = SCNNode()
    private let blueLamp = railMaterial(0x488FD7, light: 0x386BAA)
    private let amberLamp = railMaterial(0xD85E38, light: 0x6B3429)
    private var doors: [SCNNode] = []

    init(parent: SCNNode, at position: SCNVector3) {
        root.position = position
        root.eulerAngles.y = -.pi / 2
        parent.addChildNode(root)
        let paint = RailSurface.saltSteel.material(tint: 0xB9C9CF, shiny: true)
        let strip = railMaterial(0x335B86)
        let dark = railMaterial(0x242D34)
        let cloth = RailSurface.fabric.material(tint: 0x505A63)
        let tire = railMaterial(0x23272B, rough: 1)
        let rim = railMaterial(0x7C858D, metal: 0.62)
        let glass = railMaterial(0x748D9C, rough: 0.18)
        glass.transparency = 0.38
        glass.writesToDepthBuffer = false
        railBox(root, SCNVector3(0, 0.53, 0), SCNVector3(1.91, 0.43, 4.61), paint, bevel: 0.10)
        railBox(root, SCNVector3(0, 0.89, -1.58), SCNVector3(1.86, 0.47, 1.25), paint, bevel: 0.14)
        railBox(root, SCNVector3(0, 0.86, 1.76), SCNVector3(1.84, 0.37, 1.01), paint, bevel: 0.12)
        railBox(root, SCNVector3(0, 1.92, 0.08), SCNVector3(1.77, 0.18, 2.62), paint, bevel: 0.09)
        railBox(root, SCNVector3(0, 2.06, 0.04), SCNVector3(1.24, 0.10, 0.23), dark, bevel: 0.025)
        railBox(root, SCNVector3(-0.45, 2.135, 0.04), SCNVector3(0.40, 0.065, 0.22), blueLamp, bevel: 0.025)
        railBox(root, SCNVector3(0.45, 2.135, 0.04), SCNVector3(0.40, 0.065, 0.22), amberLamp, bevel: 0.025)
        railBox(root, SCNVector3(0, 1.49, -1.15), SCNVector3(1.70, 0.73, 0.065), glass, bevel: 0.02)
        railBox(root, SCNVector3(0, 1.46, 1.41), SCNVector3(1.69, 0.73, 0.065), glass, bevel: 0.02)
        railBox(root, SCNVector3(0, 0.93, -0.98), SCNVector3(1.75, 0.29, 0.26), dark, bevel: 0.05)
        for side: Float in [-1, 1] {
            for z: Float in [-1.46, 1.40] {
                let wheel = SCNCylinder(radius: 0.39, height: 0.22)
                wheel.radialSegmentCount = 15
                wheel.materials = [tire]
                let node = SCNNode(geometry: wheel)
                root.addChildNode(node)
                node.position = SCNVector3(side * 0.91, 0.39, z)
                node.eulerAngles.z = .pi / 2
                let hub = SCNCylinder(radius: 0.19, height: 0.025)
                hub.materials = [rim]
                let cap = SCNNode(geometry: hub)
                cap.position.y = side * -0.12
                node.addChildNode(cap)
            }
            for z: Float in [-0.62, 0.72] {
                railBox(root, SCNVector3(side * 0.49, 0.79, z), SCNVector3(0.69, 0.22, 0.56), cloth, bevel: 0.06)
                railBox(root, SCNVector3(side * 0.49, 1.23, z + 0.29), SCNVector3(0.68, 0.72, 0.18), cloth, bevel: 0.07)
            }
        }
        for (side, z) in [(-1 as Float, -1.13 as Float), (1, -1.13), (1, 0.192), (-1, 0.192)] {
            let door = SCNNode()
            root.addChildNode(door)
            door.position = SCNVector3(side * 0.921, 0, z)
            railBox(door, SCNVector3(0, 0.96, 0.61), SCNVector3(0.10, 0.53, 1.17), paint, bevel: 0.065)
            railBox(door, SCNVector3(side * 0.058, 0.98, 0.61), SCNVector3(0.027, 0.095, 1.09), strip)
            let pane = railBox(door, SCNVector3(0, 1.48, 0.61), SCNVector3(0.055, 0.54, 1.09), glass, bevel: 0.028)
            pane.name = "breakable-pane"
            railBox(door, SCNVector3(side * 0.08, 1.14, 0.97), SCNVector3(0.041, 0.05, 0.16), dark)
            doors.append(door)
        }
    }

    func at(_ x: Float, _ y: Float, _ z: Float) -> SCNVector3 {
        root.convertPosition(SCNVector3(x, y, z), to: nil)
    }

    func setDoor(_ index: Int, open: Float) {
        doors[index].eulerAngles.y = open * (index == 1 || index == 2 ? 1.08 : -1.08)
    }

    func lights(time: Float) {
        let blue = time.truncatingRemainder(dividingBy: 0.82) < 0.41
        blueLamp.emission.intensity = blue ? 1 : 0.13
        amberLamp.emission.intensity = blue ? 0.13 : 1
    }
}

extension StationPatrol {
    var diagnosticOfficerCount: Int { officers.count }
}
