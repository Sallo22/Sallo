import SceneKit

@MainActor
final class RailTrain {
    enum Phase { case stopped, warning, closing, running }

    static let floor: Float = 0.99
    static let roof: Float = 3.48
    static let halfWidth: Float = 1.44
    static let halfLength: Float = 37.38
    static let ladderMask = 1 << 4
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
    private let furnishings = SCNNode()
    private var interiorMesh: SCNNode?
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
    private let driver = RailPerson(coat: 0x294456, cap: 0x172C3A, uniform: true)
    private var complaint: RailPerson?
    private var complaintUntil: Float = 0
    private var complaintBump = false
    private var spark: SCNNode?
    private var lastComplaint: Float = -30
    private var warning: Float = 0
    private var emergency: Float = 0
    private var lastArrival = -1
    private var latestVisitor = 0
    private var indicatorColor = -1
    private var passengersNeedReset = false
    private var visual = true
    private var shownDoorTravel: Float = 0
    private(set) var manual = false
    var lever: Float = 0
    var doorWarning: Bool { phase == .warning }
    var arrivalMinutes: Float { abs(nextStop.z - z) / max(8, speed) / 60 }
    var wheelJolt: Float { acceleration }
    var type: String { limit < 90 ? "Электричка" : limit < 180 ? "Региональный" : "Экспресс" }
    var character: String {
        switch type {
        case "Электричка": "Широкие двери, общий салон и мягкий разгон."
        case "Региональный": "Электропоезд с мягкими сиденьями и тихими тамбурами."
        default: "Меньше времени в пути. Шум и качка сильнее ощущаются в тамбуре."
        }
    }
    private let rearMarker: SCNMaterial
    private let trim: SCNMaterial
    private let steel = RailSurface.steel.material(tint: 0xD8E9EF, repeatU: 2, repeatV: 5, shiny: true)
    private let dark = railMaterial(0x2B3D47, metal: 0.18)
    private let cabin = RailSurface.concrete.material(tint: 0xCBD3CB, repeatU: 2, repeatV: 8)
    private let glass = railMaterial(0x96BBCC, metal: 0.05, rough: 0.20)
    private let lamp = railMaterial(0xF9DA9B, light: 0xD5A562)
    private let doorIndicator = railMaterial(0xDBBB77, light: 0x665238)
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

    func removeFromScene() {
        for guest in shore { guest.person.node.removeFromParentNode() }
        node.removeFromParentNode()
    }

    func driverNear(_ player: SCNVector3) -> Bool {
        abs(player.x - track) < 1.44 && abs(player.z - z) >= Self.halfLength - 5.3
    }

    func nearestTraveler(_ player: SCNVector3) -> RailPerson.Traveler? {
        let nearby = settled + riders.filter { $0.person.node.parent === node }.map { $0.person }
        let localZ = player.z - z, localX = player.x - track
        let matches = nearby.filter { person in
            abs(person.node.position.x - localX) < 1.8 && abs(person.node.position.z - localZ) < 1.7
        }
        return matches.min { abs($0.node.position.z - localZ) < abs($1.node.position.z - localZ) }?.profile
    }

    func permitsInterior(from old: SCNVector3, to new: SCNVector3) -> Bool {
        let local = new.z - z
        for car in Self.cars where abs(local - car) < 12.6 {
            let seats: [Float] = limit < 90 ? [-3.35, 3.35] : [-9.5, -4.4, -2.7, -1.0, 0.7, 2.4, 4.1, 9.1]
            for row in seats {
                for side: Float in [-1, 1] {
                    let seat = RailRect(x: track + side * 1.075, z: z + car + row,
                                        halfWidth: 0.30, halfLength: limit < 90 ? 1.77 : 0.43)
                    if !WalkingBarrier(area: seat, top: 2.02).letsThrough(from: old, to: new, padding: 0.13) { return false }
                }
            }
        }
        for side: Float in [-1, 1] {
            let desk = RailRect(x: track - 0.49, z: z + side * (Self.halfLength - 0.54), halfWidth: 0.56, halfLength: 0.21)
            if !WalkingBarrier(area: desk, top: 1.82).letsThrough(from: old, to: new, padding: 0.13) { return false }
        }
        return true
    }

    func seatNear(_ player: SCNVector3) -> SCNVector3? {
        guard abs(player.x - track) < 1.3, !driverNear(player) else { return nil }
        let row: [Float] = limit < 90 ? [-3.35, 3.35] : [-9.5, -4.4, -2.7, -1.0, 0.7, 4.1, 9.1]
        let seats = Self.cars.flatMap { car in row.map { z + car + $0 } }
        guard let nearest = seats.min(by: { abs($0 - player.z) < abs($1 - player.z) }), abs(nearest - player.z) < 1.25 else { return nil }
        return SCNVector3(track + (player.x < track ? -0.95 : 0.95), Self.floor, nearest)
    }

    func rungPosition(_ y: Float, end: Float) -> SCNVector3 {
        SCNVector3(track + 0.62, y, z + end * (Self.halfLength + 0.20))
    }

    func nearDoor(_ player: SCNVector3) -> Bool {
        abs(abs(player.x - track) - Self.halfWidth) < 0.34
            && Self.doorways.contains { abs(player.z - z - $0) < 0.82 }
    }

    func canReachRoofRail(_ player: SCNVector3) -> Bool {
        Self.cars.contains { abs(player.z - z - $0) < 7.8 } && abs(player.x - track) > 0.64
    }

    func setManual(_ enabled: Bool) {
        manual = enabled
        lever = 0
        positionDriver()
    }

    func requestDoor(emergency useEmergency: Bool) {
        if phase == .stopped {
            if doorsOpen {
                phase = .warning
                warning = 1.5
            } else { setDoorTravel(1) }
        } else if useEmergency && phase == .running {
            emergency = 3.8
        }
    }

    func redirect(to destination: Stop, offset: Float) {
        guard !manual, let index = calls.firstIndex(where: { Stop.route[$0].z == destination.z }) else { return }
        call = index == 0 ? calls.count - 1 : 0
        target = index
        routeDirection = target > call ? 1 : -1
        node.position.z = destination.z - travelSign * offset
        speed = min(limit / 3.6 * 0.73, 24)
        acceleration = 0
        emergency = 0
        setDoorTravel(0)
        prepareDeparture()
        positionDriver()
    }

    func react(to player: SCNVector3, time: Float) -> String? {
        guard time > lastComplaint + 15, emergency > 0 || (manual && abs(acceleration) > 0.79) else { return nil }
        lastComplaint = time
        complaintUntil = time + 6
        complaintBump = manual
        complaint?.node.removeFromParentNode()
        latestVisitor += 1
        let passenger = RailPerson.traveler(latestVisitor + lastArrival + Int(limit))
        passenger.node.position = SCNVector3(-0.74, Self.floor, min(32, max(-32, player.z - z - 3.8)))
        node.addChildNode(passenger.node)
        complaint = passenger
        let name = passenger.profile?.name ?? "Пассажир"
        if emergency > 0 {
            let replies = ["Дверь открылась! Позовите машиниста.", "Тамбур продувает. Закройте, пожалуйста!", "Эй, у двери люди стоят!"]
            return "\(name) · \(replies[latestVisitor % replies.count])"
        }
        let slow = ["Полегче с тормозом!", "Сумка упала. Остановите плавнее!", "Предупредите перед резкой остановкой!"]
        let fast = ["Я ещё не сел!", "Дайте людям взяться за поручни!", "Куда так резко? Здесь люди стоят!"]
        let replies = acceleration < 0 ? slow : fast
        return "\(name) · \(replies[latestVisitor % replies.count])"
    }

    private func updatePeopleDetail(near player: SCNVector3) {
        let local = SCNVector3(player.x - track, player.y, player.z - z)
        driver.detail(for: local, at: driver.node.position)
        for person in settled { person.detail(for: local, at: person.node.position) }
        for rider in riders where rider.person.node.parent === node {
            rider.person.detail(for: local, at: rider.person.node.position)
        }
    }

    func passengerBumped(_ player: SCNVector3, time: Float) -> Bool {
        guard complaintBump, time < complaintUntil, let complaint else { return false }
        let point = complaint.node.position
        guard hypotf(player.x - track - point.x, player.z - z - point.z) < 1.10 else { return false }
        complaintBump = false
        return true
    }

    func update(_ dt: Float, time: Float, player: SCNVector3? = nil) {
        let nearby = player.map { abs($0.z - z) < 392 && abs($0.x - track) < 310 } ?? true
        if visual != nearby {
            visual = nearby
            node.isHidden = !nearby
            if nearby { showDoors() }
        }
        let animatePeople = player.map { abs($0.z - z) < 78 && abs($0.x - track) < 47 } ?? true
        let showInterior = player.map { abs($0.z - z) < 75 && abs($0.x - track) < 22 } ?? true
        if let interiorMesh, interiorMesh.isHidden == showInterior { interiorMesh.isHidden = !showInterior }
        if let player, animatePeople { updatePeopleDetail(near: player) }
        let blocked = player.map(nearDoor) ?? false
        switch phase {
        case .stopped:
            dwell -= dt
            dwellElapsed += dt
            setDoorTravel(min(1, doorTravel + dt * 0.88))
            if animatePeople {
                if passengersNeedReset {
                    passengersNeedReset = false
                    planPassengers(time: time)
                } else { updatePassengers(time: time) }
            }
            if (manual ? lever > 0.12 : dwell <= 0) {
                phase = .warning
                warning = 1.7
            }
        case .warning:
            warning -= dt
            if warning <= 0 { phase = .closing }
        case .closing:
            if blocked {
                phase = .stopped
                dwell = max(dwell, 3.2)
                lever = 0
                return
            }
            setDoorTravel(max(0, doorTravel - dt * 0.79))
            if doorTravel == 0 { prepareDeparture() }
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
            let demand: Float
            if emergency > 0 {
                emergency = max(0, emergency - dt)
                setDoorTravel(min(1, doorTravel + dt * 1.6))
                demand = -1.32
            } else {
                setDoorTravel(max(0, doorTravel - dt * 0.92))
                let requested = lever > 0 ? lever * traction : lever * 1.30 - 0.045
                let safety = (min(cruise, brakeSpeed) - speed) * 1.22
                demand = manual ? min(requested, safety) : (desired - speed) * 1.22
            }
            let required = max(-1.32, min(traction, demand))
            acceleration += max(-0.74 * dt, min(0.74 * dt, required - acceleration))
            let previous = speed
            speed = max(0, speed + acceleration * dt)
            let travel = (previous + speed) * 0.5 * dt
            if distanceLeft <= max(0.24, travel) {
                node.position.z = nextStop.z
                arrive(showPassengers: animatePeople, time: time)
            } else {
                node.position.z += travelSign * travel
            }
        }
        let flash = time.truncatingRemainder(dividingBy: 0.75) < 0.36
        let signal = doorWarning || phase == .closing ? (flash ? 0xFF9650 : 0x55382B)
            : doorsOpen ? 0x53AC6A : 0x524538
        if visual && signal != indicatorColor {
            doorIndicator.emission.contents = railColor(signal)
            indicatorColor = signal
        }
        if visual, let spark {
            let pulse = (time + track * 0.13).truncatingRemainder(dividingBy: 8.7)
            spark.opacity = speed > 16 && pulse > 8.58 ? CGFloat((8.70 - pulse) / 0.12) : 0
        }
        if animatePeople, let complaint {
            if time >= complaintUntil {
                complaint.node.isHidden = true
            } else if let player {
                let current = complaint.node.position
                let dx = min(0.65, max(-0.65, player.x - track)) - current.x
                let dz = player.z - z - current.z
                let length = hypotf(dx, dz)
                if length > 0.90 {
                    let stride = dt * min(2, length)
                    complaint.pose(at: SCNVector3(current.x + stride * dx / length, Self.floor, current.z + stride * dz / length),
                                   angle: atan2f(-dx, -dz), step: sin(time * 10) * 0.43)
                }
            }
        }
        for guest in shore {
            let shown = player.map { abs($0.z - guest.startingPoint.z) < 88 && abs($0.x - guest.startingPoint.x) < 65 } ?? true
            if guest.person.node.isHidden == shown { guest.person.node.isHidden = !shown }
            guard shown else { continue }
            if let player { guest.person.detail(for: player, at: guest.person.node.position) }
            let progress = min(9, max(0, time - guest.arrived))
            var position = guest.startingPoint
            position.z -= progress * 0.78
            guest.person.pose(at: position, angle: 0, step: progress < 9 ? sin(time * 7) * 0.43 : 0)
        }
    }

    private func prepareDeparture() {
        phase = .running
        // The waiting and alighting actors only use train-local positions during a stop.
        for rider in riders where rider.person.node.parent === node {
            if rider.person.node.position.x >= Self.halfWidth - 0.04 {
                rider.person.node.removeFromParentNode()
            }
        }
    }

    private func arrive(showPassengers: Bool, time: Float) {
        speed = 0
        acceleration = 0
        lever = 0
        emergency = 0
        call = target
        if call == 0 || call == calls.count - 1 { routeDirection *= -1 }
        target = call + routeDirection
        phase = .stopped
        dwellElapsed = 0
        dwell = limit <= 90 ? 22 : 18
        positionDriver()
        passengersNeedReset = !showPassengers
        if showPassengers { planPassengers(time: time) }
    }

    private func setDoorTravel(_ progress: Float) {
        guard doorTravel != progress else { return }
        doorTravel = progress
        if visual { showDoors() }
    }

    private func showDoors() {
        guard shownDoorTravel != doorTravel else { return }
        shownDoorTravel = doorTravel
        let travel = doorTravel * doorTravel * (3 - 2 * doorTravel) * 0.79
        for slider in sliders { slider.panel.position.z = slider.center + travel * slider.direction }
    }

    private func planPassengers(time: Float = 0) {
        for rider in riders { rider.person.node.removeFromParentNode() }
        for passenger in settled { passenger.node.removeFromParentNode() }
        settled.removeAll()
        shore.removeAll { guest in
            guard abs(guest.startingPoint.z - currentStop.z) < 70 else { return false }
            guest.person.node.removeFromParentNode()
            return true
        }
        lastArrival += 1
        let locations: [Float] = [-18.2, 6.8, 18.2, 31.8]
        let group = (Int(limit) / 19 + call * 2 + lastArrival * 3) % RailPerson.travelers.count
        riders = locations.enumerated().map { index, door in
            let person = RailPerson.traveler(group + index)
            node.addChildNode(person.node)
            return Rider(person: person, door: door, offset: index.isMultiple(of: 2) ? 5.2 + Float(index) * 0.5 : 1.6 + Float(index) * 0.76, boards: index.isMultiple(of: 2))
        }
        for (index, car) in Self.cars.enumerated() {
            let passenger = RailPerson.traveler(group + 4 + index)
            node.addChildNode(passenger.node)
            let side: Float = index.isMultiple(of: 2) ? -1 : 1
            let seatZ: Float = limit < 90 ? 3.35 : 2.4
            passenger.pose(at: SCNVector3(side * 1.03, Self.floor - 0.37, car + seatZ), angle: -side * .pi / 2, step: 0)
            passenger.seated()
            settled.append(passenger)
        }
        updatePassengers(time: time)
    }

    private func updatePassengers(time: Float) {
        for rider in riders where rider.person.node.parent === node {
            let raw = (dwellElapsed - rider.offset) / 4.7
            let progress = min(1, max(0, raw))
            let crossing = rider.boards ? 1 - progress : progress
            let x = 0.63 + 2.51 * crossing
            let y = Self.floor - (Self.floor - 0.65) * min(1, max(0, crossing * 2 - 0.45))
            let bend = max(0, crossing - 0.67) * 2.7
            let z = rider.door - bend
            let nextX: Float = rider.boards ? -1 : 1
            let nextZ: Float = crossing > 0.67 ? -nextX * 0.86 : 0
            let yaw = atan2f(-nextX, -nextZ)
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
        let position = SCNVector3(manual ? 0.92 : -0.50, Self.floor, travelSign * (Self.halfLength - (manual ? 2.0 : 1.13)))
        driver.pose(at: position, angle: travelSign < 0 ? 0 : .pi, step: 0)
    }

    private func buildBody() {
        for car in Self.cars {
            railBox(body, SCNVector3(0, 0.75, car), SCNVector3(2.98, 0.45, 24.86), dark, bevel: 0.11)
            railBox(body, SCNVector3(0, Self.floor - 0.042, car), SCNVector3(2.81, 0.083, 24.96), cabin)
            railBox(body, SCNVector3(0, 3.33, car), SCNVector3(2.97, 0.30, 24.85), steel, bevel: 0.13)
            railBox(furnishings, SCNVector3(0, 3.173, car), SCNVector3(0.15, 0.04, 20.25), lamp, bevel: 0.022)
            railBox(body, SCNVector3(0, 3.52, car - 2), SCNVector3(0.76, 0.16, 1.9), dark, bevel: 0.055)
            for i in 0..<7 {
                railBox(body, SCNVector3(0, 3.61, car - 2.65 + Float(i) * 0.20), SCNVector3(0.61, 0.025, 0.046), steel)
            }
            for side: Float in [-1, 1] {
                railBox(body, SCNVector3(side * 0.96, 3.59, car), SCNVector3(0.08, 0.11, 15.6), rearMarker, bevel: 0.026)
            }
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
                if limit < 90 {
                    for z: Float in [-3.35, 3.35] {
                        railBox(furnishings, SCNVector3(side * 1.06, 1.43, car + z), SCNVector3(0.57, 0.16, 3.54), trim, bevel: 0.055)
                        railBox(furnishings, SCNVector3(side * 1.29, 1.72, car + z), SCNVector3(0.15, 0.58, 3.54), trim, bevel: 0.055)
                    }
                    continue
                }
                for z: Float in [-9.5, -4.4, -2.7, -1.0, 0.7, 2.4, 4.1, 9.1] {
                    railBox(furnishings, SCNVector3(side * 1.015, 1.42, car + z), SCNVector3(0.48, 0.16, 0.82), trim, bevel: 0.045)
                    railBox(furnishings, SCNVector3(side * 1.28, 1.70, car + z), SCNVector3(0.17, 0.60, 0.82), trim, bevel: 0.045)
                    railBox(furnishings, SCNVector3(side * 1.03, 1.17, car + z), SCNVector3(0.10, 0.36, 0.21), dark)
                    if limit > 180 {
                        railBox(furnishings, SCNVector3(side * 1.15, 2.86, car + z), SCNVector3(0.26, 0.065, 0.5), lamp, bevel: 0.023)
                        railBox(furnishings, SCNVector3(side * 0.76, 1.59, car + z + 0.13), SCNVector3(0.055, 0.10, 0.65), dark, bevel: 0.026)
                    }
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
        let interior = furnishings.flattenedClone()
        interiorMesh = interior
        node.addChildNode(interior)
        node.addChildNode(driver.node)
        if limit < 190 { buildCurrentCollector() }
    }

    private func buildCurrentCollector() {
        railBox(node, SCNVector3(0, 3.55, -0.65), SCNVector3(0.94, 0.18, 1.7), dark, bevel: 0.05)
        for side: Float in [-1, 1] {
            let low = railBox(node, SCNVector3(side * 0.25, 3.88, -0.61), SCNVector3(0.07, 0.64, 0.08), rearMarker)
            low.eulerAngles.x = side * 0.69
            let high = railBox(node, SCNVector3(side * 0.25, 4.35, -0.61), SCNVector3(0.07, 0.62, 0.08), rearMarker)
            high.eulerAngles.x = -side * 0.69
        }
        railBox(node, SCNVector3(0, 4.73, -0.61), SCNVector3(1.02, 0.065, 0.22), steel)
        let glow = railMaterial(0xDBF6FF, light: 0xFFFFFF)
        spark = railBox(node, SCNVector3(0.04, 4.79, -0.61), SCNVector3(0.17, 0.16, 0.09), glow, bevel: 0.055)
        spark?.opacity = 0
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
            railBox(body, SCNVector3(x + side * 0.08, 3.12, z + 0.65), SCNVector3(0.049, 0.095, 0.14), doorIndicator, bevel: 0.02)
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
            railBox(body, SCNVector3(0.62 + side * 0.24, 2.13, end + sign * 0.16), SCNVector3(0.065, 3.48, 0.07), rearMarker)
        }
        for step in 0..<11 {
            let bar = railBox(node, SCNVector3(0.62, 0.55 + Float(step) * 0.34, end + sign * 0.19),
                              SCNVector3(0.47, 0.093, 0.095), rearMarker, bevel: 0.018)
            bar.categoryBitMask = Self.ladderMask | 1
        }
    }
}
