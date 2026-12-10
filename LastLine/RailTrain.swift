import SceneKit

final class RailTrain {
    enum Phase { case stopped, closing, running }

    static let floor: Float = 0.99
    static let roof: Float = 3.48
    static let halfWidth: Float = 1.44
    static let halfLength: Float = 37.38
    static let cars: [Float] = [-25, 0, 25]
    static let doorways = cars.flatMap { [$0 - 6.8, $0 + 6.8] }

    private struct Slider {
        let panel: SCNNode
        let center: Float
        let direction: Float
    }

    private struct Rider {
        let person: RailPerson
        let door: Float
        let offset: Float
        let boards: Bool
    }

    private struct PlatformGuest {
        let person: RailPerson
        let startingPoint: SCNVector3
        let arrived: Float
    }

    let node = SCNNode()
    private let body = SCNNode()
    let name: String
    let limit: Float
    let track: Float
    private let calls: [Int]
    private var call: Int
    private var target: Int
    private var routeDirection = 1
    private var phase: Phase = .stopped
    private var dwell: Float
    private var dwellElapsed: Float = 0
    private var acceleration: Float = 0
    private var doorTravel: Float = 0
    private var sliders: [Slider] = []
    private var riders: [Rider] = []
    private var shore: [PlatformGuest] = []
    private var settled: [RailPerson] = []
    private let driver = RailPerson(coat: 0x294456, cap: 0x172C3A)
    private let rearMarker: SCNMaterial
    private let trim: SCNMaterial
    private let steel = railMaterial(0xADBCC6, metal: 0.25, rough: 0.44)
    private let dark = railMaterial(0x2B3D47, metal: 0.18)
    private let cabin = railMaterial(0xA6ACAA, rough: 0.65)
    private let glass = railMaterial(0x96BBCC, metal: 0.05, rough: 0.20)
    private let lamp = railMaterial(0xF9DA9B, light: 0xD5A562)
    private(set) var speed: Float = 0

    var z: Float { node.position.z }
    var doorsOpen: Bool { doorTravel > 0.87 }
    var isAtPlatform: Bool { phase != .running }
    var speedKMH: Float { speed * 3.6 }
    var currentStop: Stop { Stop.route[calls[call]] }
    var nextStop: Stop { Stop.route[calls[target]] }
    var travelSign: Float { routeDirection > 0 ? -1 : 1 }

    init(name: String, limit: Float, track: Float, tint: Int, calls: [Int], initial: Int, dwell: Float, parent: SCNNode) {
        self.name = name
        self.limit = limit
        self.track = track
        self.calls = calls
        call = initial
        target = initial == calls.count - 1 ? initial - 1 : initial + 1
        routeDirection = target > call ? 1 : -1
        self.dwell = dwell
        trim = railMaterial(tint, metal: 0.14, rough: 0.42)
        rearMarker = railMaterial(0xECBD63, metal: 0.16)
        node.position = SCNVector3(track, 0, Stop.route[calls[initial]].z)
        parent.addChildNode(node)
        glass.transparency = 0.24
        glass.writesToDepthBuffer = false
        buildBody()
        planPassengers()
        positionDriver()
    }

    func containsBody(_ position: SCNVector3, margin: Float = 0) -> Bool {
        abs(position.x - track) < Self.halfWidth + margin && abs(position.z - z) < Self.halfLength + margin
    }

    func isDoor(at position: SCNVector3) -> Bool {
        doorsOpen && Self.doorways.contains { abs(position.z - z - $0) < 0.80 }
    }

    func ladderNear(_ point: SCNVector3) -> Float? {
        guard abs(point.x - track - 0.62) < 0.87 else { return nil }
        let offset = point.z - z
        return abs(abs(offset) - Self.halfLength) < 0.98 ? (offset < 0 ? -1 : 1) : nil
    }

    func update(_ dt: Float, time: Float) {
        switch phase {
        case .stopped:
            dwell -= dt
            dwellElapsed += dt
            setDoorTravel(min(1, doorTravel + dt * 0.88))
            updatePassengers(time: time)
            if dwell <= 0 { phase = .closing }
        case .closing:
            setDoorTravel(max(0, doorTravel - dt * 0.79))
            if doorTravel == 0 { phase = .running }
        case .running:
            let distanceLeft = abs(nextStop.z - z)
            let distanceFromStop = abs(currentStop.z - z)
            let cruise = (limit - 2.2 + sin(time * 0.12 + track) * 2.2) / 3.6
            let approach = 10 + distanceFromStop * 0.25
            let anticipatedDistance = max(0, distanceLeft - speed * 0.80)
            let approachBrake = sqrt(2 * 0.82 * anticipatedDistance)
            let brakeSpeed = min(approachBrake, max(0.14, distanceLeft * 0.68))
            let desired = min(cruise, min(approach, brakeSpeed))
            let traction = 0.57 + 0.42 * max(0, 1 - speed / (limit / 3.6))
            let required = max(-1.17, min(traction, (desired - speed) * 1.22))
            acceleration += max(-0.74 * dt, min(0.74 * dt, required - acceleration))
            let previous = speed
            speed = max(0, speed + acceleration * dt)
            let travel = (previous + speed) * 0.5 * dt
            if distanceLeft <= max(0.24, travel) {
                node.position.z = nextStop.z
                arrive()
            } else {
                node.position.z += travelSign * travel
            }
        }
        for guest in shore {
            let progress = min(9, max(0, time - guest.arrived))
            var position = guest.startingPoint
            position.z -= progress * 0.78
            guest.person.pose(at: position, angle: 0, step: progress < 9 ? sin(time * 7) * 0.43 : 0)
        }
    }

    private func arrive() {
        speed = 0
        acceleration = 0
        call = target
        if call == 0 || call == calls.count - 1 { routeDirection *= -1 }
        target = call + routeDirection
        phase = .stopped
        dwellElapsed = 0
        dwell = limit <= 90 ? 30 : 23
        positionDriver()
        planPassengers()
    }

    private func setDoorTravel(_ progress: Float) {
        guard doorTravel != progress else { return }
        doorTravel = progress
        let travel = progress * progress * (3 - 2 * progress) * 0.79
        for slider in sliders { slider.panel.position.z = slider.center + travel * slider.direction }
    }

    private func planPassengers() {
        for rider in riders { rider.person.node.removeFromParentNode() }
        for passenger in settled { passenger.node.removeFromParentNode() }
        settled.removeAll()
        shore.removeAll { guest in
            guard abs(guest.startingPoint.z - currentStop.z) < 70 else { return false }
            guest.person.node.removeFromParentNode()
            return true
        }
        let locations: [Float] = [-18.2, 6.8, 18.2, 31.8]
        let coats = [0x6B7E85, 0xB07854, 0x576786, 0x657659]
        riders = locations.enumerated().map { index, door in
            let person = RailPerson(coat: coats[(index + call) % coats.count], cap: 0x374852)
            node.addChildNode(person.node)
            return Rider(person: person, door: door, offset: Float(index) * 1.1 + 1.3, boards: index.isMultiple(of: 2))
        }
        for (index, car) in Self.cars.enumerated() {
            let passenger = RailPerson(coat: coats[(index + 2) % coats.count], cap: 0x48565A)
            node.addChildNode(passenger.node)
            passenger.pose(at: SCNVector3(-0.83, Self.floor, car + 2.4), angle: 1.57, step: 0)
            settled.append(passenger)
        }
        updatePassengers(time: 0)
    }

    private func updatePassengers(time: Float) {
        for rider in riders where rider.person.node.parent === node {
            let raw = (dwellElapsed - rider.offset) / 4.7
            let progress = min(1, max(0, raw))
            let crossing = rider.boards ? 1 - progress : progress
            let x = 0.63 + 2.51 * crossing
            let y = Self.floor - (Self.floor - 0.65) * min(1, max(0, crossing * 2 - 0.45))
            let z = rider.door + max(0, abs(crossing - 0.50) - 0.24) * (rider.boards ? 4.7 : -4.7)
            let yaw: Float = rider.boards ? .pi / 2 : -.pi / 2
            rider.person.pose(at: SCNVector3(x, y, z), angle: yaw, step: raw > 0 && raw < 1 ? sin(time * 9) * 0.51 : 0)
            if progress == 1, !rider.boards, let root = node.parent {
                let world = node.convertPosition(rider.person.node.position, to: root)
                root.addChildNode(rider.person.node)
                rider.person.node.position = world
                shore.append(PlatformGuest(person: rider.person, startingPoint: world, arrived: time))
            }
        }
    }

    private func positionDriver() {
        let position = SCNVector3(-0.50, Self.floor, travelSign * (Self.halfLength - 1.13))
        driver.pose(at: position, angle: travelSign < 0 ? 0 : .pi, step: 0)
    }

    private func buildBody() {
        for car in Self.cars {
            railBox(body, SCNVector3(0, 0.75, car), SCNVector3(2.98, 0.45, 24.86), dark, bevel: 0.11)
            railBox(body, SCNVector3(0, Self.floor - 0.042, car), SCNVector3(2.81, 0.083, 24.96), cabin)
            railBox(body, SCNVector3(0, 3.33, car), SCNVector3(2.97, 0.30, 24.85), steel, bevel: 0.13)
            railBox(body, SCNVector3(0, 3.173, car), SCNVector3(0.15, 0.04, 20.25), lamp, bevel: 0.022)
            railBox(body, SCNVector3(0, 3.49, car - 2), SCNVector3(0.76, 0.11, 1.9), dark, bevel: 0.05)
            for side: Float in [-1, 1] {
                buildSide(car: car, side: side)
                for z: Float in [-8.9, -7.5, 7.5, 8.9] {
                    let wheel = SCNCylinder(radius: 0.39, height: 0.18)
                    wheel.radialSegmentCount = 14
                    wheel.materials = [dark]
                    let wheelNode = SCNNode(geometry: wheel)
                    wheelNode.position = SCNVector3(0.76 * side, 0.43, car + z)
                    wheelNode.eulerAngles.z = .pi / 2
                    body.addChildNode(wheelNode)
                }
                for z: Float in [-9.5, -4.4, -2.7, -1.0, 0.7, 2.4, 4.1, 9.1] {
                    railBox(body, SCNVector3(side * 1.015, 1.42, car + z), SCNVector3(0.48, 0.16, 0.82), trim, bevel: 0.045)
                    railBox(body, SCNVector3(side * 1.28, 1.70, car + z), SCNVector3(0.17, 0.60, 0.82), trim, bevel: 0.045)
                    railBox(body, SCNVector3(side * 1.03, 1.17, car + z), SCNVector3(0.10, 0.36, 0.21), dark)
                }
            }
        }
        for connector: Float in [-12.5, 12.5] {
            railBox(body, SCNVector3(0, Self.floor - 0.04, connector), SCNVector3(2.78, 0.10, 0.25), dark)
            for side: Float in [-1, 1] {
                railBox(body, SCNVector3(side * 1.43, 2.08, connector), SCNVector3(0.12, 2.3, 0.30), dark)
            }
        }
        for sign: Float in [-1, 1] { buildCab(at: sign * Self.halfLength, sign: sign) }
        node.addChildNode(body.flattenedClone())
        node.addChildNode(driver.node)
    }

    private func buildSide(car: Float, side: Float) {
        let x = side * Self.halfWidth
        let spans: [(Float, Float)] = [(-12.4, -7.64), (-5.96, 5.96), (7.64, 12.4)]
        for (start, end) in spans {
            let z = car + (start + end) / 2
            let length = end - start
            railBox(body, SCNVector3(x, 1.36, z), SCNVector3(0.11, 0.76, length), steel)
            railBox(body, SCNVector3(x + side * 0.055, 1.48, z), SCNVector3(0.02, 0.21, length), trim)
            railBox(body, SCNVector3(x, 2.23, z), SCNVector3(0.07, 0.98, length), glass)
            railBox(body, SCNVector3(x, 2.99, z), SCNVector3(0.11, 0.55, length), steel)
            let sections = Int(length / 1.58)
            for section in 0...sections {
                let distance = Float(section) / Float(sections) * length
                railBox(body, SCNVector3(x, 2.22, car + start + distance), SCNVector3(0.12, 1.05, 0.13), steel)
            }
        }
        for doorway: Float in [-6.8, 6.8] {
            let z = car + doorway
            railBox(body, SCNVector3(x, 3.18, z), SCNVector3(0.15, 0.23, 1.68), trim)
            railBox(body, SCNVector3(x + side * 0.16, Self.floor - 0.105, z), SCNVector3(0.32, 0.12, 1.62), dark)
            for direction: Float in [-1, 1] {
                let center = z + direction * 0.40
                let panel = SCNNode()
                panel.position = SCNVector3(x - 0.095 * side, 0, center)
                railBox(panel, SCNVector3(0, 1.38, 0), SCNVector3(0.09, 0.79, 0.79), trim, bevel: 0.023)
                railBox(panel, SCNVector3(0, 2.25, 0), SCNVector3(0.07, 0.97, 0.65), glass)
                railBox(panel, SCNVector3(0, 2.88, 0), SCNVector3(0.09, 0.29, 0.79), trim)
                for edge: Float in [-0.36, 0.36] {
                    railBox(panel, SCNVector3(0, 2.23, edge), SCNVector3(0.10, 1.01, 0.07), trim)
                }
                node.addChildNode(panel)
                sliders.append(Slider(panel: panel, center: center, direction: direction))
            }
        }
    }

    private func buildCab(at end: Float, sign: Float) {
        railBox(body, SCNVector3(0, 1.31, end), SCNVector3(2.90, 0.63, 0.16), trim, bevel: 0.045)
        railBox(body, SCNVector3(0, 2.35, end), SCNVector3(2.76, 0.94, 0.075), glass)
        railBox(body, SCNVector3(0, 2.94, end), SCNVector3(2.95, 0.29, 0.15), steel, bevel: 0.035)
        railBox(body, SCNVector3(0, 2.22, end), SCNVector3(0.11, 1.18, 0.12), dark)
        railBox(body, SCNVector3(-0.49, 1.61, end - sign * 0.54), SCNVector3(1.09, 0.21, 0.42), dark, bevel: 0.045)
        railBox(body, SCNVector3(-0.49, 1.73, end - sign * 0.54), SCNVector3(0.46, 0.03, 0.16), lamp)
        for side: Float in [-1, 1] {
            railBox(body, SCNVector3(side * 0.99, 1.34, end + sign * 0.12), SCNVector3(0.33, 0.19, 0.11), lamp, bevel: 0.038)
            railBox(body, SCNVector3(0.62 + side * 0.24, 1.88, end + sign * 0.16), SCNVector3(0.065, 2.9, 0.07), rearMarker)
        }
        for step in 0..<9 {
            railBox(body, SCNVector3(0.62, 0.55 + Float(step) * 0.34, end + sign * 0.16), SCNVector3(0.47, 0.06, 0.076), rearMarker)
        }
    }
}
