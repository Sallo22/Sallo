import SceneKit
import simd

@MainActor
final class RailTrain {
    enum Phase { case stopped, warning, closing, running }

    static let floor: Float = 0.99
    static let roof: Float = 3.48
    static let halfWidth: Float = 1.44
    static let halfLength: Float = 37.38
    static let ladderMask = 1 << 4
    static let rungStart: Float = 0.51
    static let rungStep: Float = 0.32
    static let rungCount = 10
    static let cabWall: Float = 33.2
    static var topRung: Float { rungStart + Float(rungCount - 1) * rungStep }

    enum Amenity: String {
        case radio = "Послушать радио"
        case kettle = "Взять горячий чай"
        case bulletin = "Читать бортовой журнал"
    }

    private struct CabDoor {
        let panel: SCNNode
        var open: Float = 0
        var opening = false
    }
    static let cars: [Float] = [-25, 0, 25]
    static let doorways = cars.flatMap { [$0 - 6.8, $0 + 6.8] }

    private struct Slider {
        let panel: SCNNode
        let center: Float
        let direction: Float
    }

    private struct Seat: Hashable {
        let side: Float
        let z: Float

        @MainActor var position: SCNVector3 { SCNVector3(side * 1.02, RailTrain.floor, z) }
        var facing: Float { side * .pi / 2 }
    }

    private struct Sitter {
        let person: RailPerson
        let seat: Seat
    }

    private struct Rider {
        let person: RailPerson
        let offset: Float
        let assignment: Seat
        let boards: Bool
        let path: [SCNVector3]
        let segments: [Float]
        let distance: Float
        let doorway: Float
        let travelSeconds: Float
    }

    private struct PlatformGuest {
        let person: RailPerson
        let startingPoint: SCNVector3
        let arrived: Float
    }

    let node = SCNNode()
    private let body = SCNNode()
    private let furnishings = SCNNode()
    private let distantShell = SCNNode()
    private var modelReady = false
    private var interiorMesh: SCNNode?
    private var outerMesh: SCNNode?
    private var cabDoors: [CabDoor] = []
    private var wheelHubs: [SCNNode] = []
    private var spin: Float = 0
    private var collector: SCNNode?
    private var driverOffset: Float = 0
    private var nextAppearanceUpdate: Float = -1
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
    private var settled: [Sitter] = []
    private var allSeats: [Seat] = []
    private var initialPassengers = true
    private var playerSeat: Seat?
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
    private var passengersNeedReset = true
    private var visual = true
    private var shownDoorTravel: Float = 0
    private(set) var manual = false
    var lever: Float = 0
    var boostActive: Bool { manual && lever > 1.01 }
    var doorWarning: Bool { phase == .warning }
    var arrivalMinutes: Float { abs(nextStop.z - z) / max(8, speed) / 60 }
    var wheelJolt: Float { acceleration }
    var type: String {
        if limit == 115 { return "Местный" }
        if limit == 210 { return "Межгород" }
        return limit < 90 ? "Электричка" : limit < 180 ? "Региональный" : "Экспресс"
    }
    var character: String {
        switch type {
        case "Электричка": "Широкие двери, общий салон и мягкий разгон."
        case "Региональный": "Электропоезд с мягкими сиденьями и тихими тамбурами."
        case "Местный": "Короткий пригородный рейс с охристой полосой и багажными полками."
        case "Межгород": "Зелёный состав с низкими боковыми юбками и отдельными светильниками."
        default: "Меньше времени в пути. Шум и качка сильнее ощущаются в тамбуре."
        }
    }
    private let rearMarker: SCNMaterial
    private let trim: SCNMaterial
    private let steel = RailSurface.steel.material(tint: 0xD8E9EF, repeatU: 2, repeatV: 5, shiny: true, relief: true)
    private let dark = railMaterial(0x2B3D47, metal: 0.18)
    private let saltedSteel = RailSurface.saltSteel.material(tint: 0xC2CACC, repeatU: 2, repeatV: 9)
    private let windowFrost = RailSurface.ice.material(tint: 0xD5F1F4, repeatU: 1, repeatV: 5)
    private let doorSeal = railMaterial(0x273238)
    private let seatTrim: SCNMaterial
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
        seatTrim = RailSurface.fabric.material(tint: limit < 90 ? 0x879B94 : tint, repeatU: 2, repeatV: 2)
        rearMarker = railMaterial(0xECBD63, metal: 0.16)
        node.position = SCNVector3(track, 0, Stop.route[calls[initial]].z)
        parent.addChildNode(node)
        glass.transparency = 0.24
        glass.writesToDepthBuffer = false
        windowFrost.transparency = 0.37
        windowFrost.writesToDepthBuffer = false
        buildDistantShell()
        allSeats = Self.cars.flatMap { car in
            seatRows.flatMap { row in [-1 as Float, 1].map { Seat(side: $0, z: car + row) } }
        }
        positionDriver()
    }

    func needsModel(near player: SCNVector3) -> Bool {
        !modelReady && abs(player.x - track) < 17 && abs(player.z - z) < 79
    }

    func prepareModel() {
        guard !modelReady else { return }
        modelReady = true
        buildBody()
        positionDriver()
        shownDoorTravel = -1
        showDoors()
        distantShell.removeFromParentNode()
    }

    private func buildDistantShell() {
        let mesh = SCNNode()
        for car in Self.cars {
            railBox(mesh, SCNVector3(0, 1.24, car), SCNVector3(2.82, 1.38, 24.62), trim, bevel: 0.10)
            railBox(mesh, SCNVector3(0, 2.37, car), SCNVector3(2.83, 0.95, 24.63), dark, bevel: 0.09)
            railBox(mesh, SCNVector3(0, 3.13, car), SCNVector3(2.88, 0.61, 24.65), trim, bevel: 0.12)
            railBox(mesh, SCNVector3(0, 0.52, car), SCNVector3(2.37, 0.48, 23.8), dark, bevel: 0.065)
        }
        distantShell.addChildNode(mesh.flattenedClone())
        node.addChildNode(distantShell)
    }

    func containsBody(_ position: SCNVector3, margin: Float = 0) -> Bool {
        abs(position.x - track) < Self.halfWidth + margin && abs(position.z - z) < Self.halfLength + margin
    }

    func isDoor(at position: SCNVector3) -> Bool {
        doorsOpen && Self.doorways.contains { abs(position.z - z - $0) < 0.80 }
    }

    func ladderNear(_ point: SCNVector3) -> Float? {
        guard abs(abs(point.x - track) - 0.87) < 0.73 else { return nil }
        let offset = point.z - z
        return abs(abs(offset) - Self.halfLength) < 1.02 ? (offset < 0 ? -1 : 1) : nil
    }

    func removeFromScene() {
        for guest in shore { guest.person.node.removeFromParentNode() }
        node.removeFromParentNode()
    }

    func withinCab(_ player: SCNVector3) -> Bool {
        abs(player.x - track) < 1.44 && abs(player.z - z) > Self.cabWall + 0.16
    }

    func driverNear(_ player: SCNVector3) -> Bool {
        !driver.isDown && withinCab(player) && (manual || (player.z - z) * travelSign > 0)
    }

    func closedCabDoor(near player: SCNVector3) -> Float? {
        let offset = player.z - z
        guard abs(abs(offset) - Self.cabWall) < 1.48, abs(player.x - track) < 1.21,
              cabDoors.count == 2 else { return nil }
        let side: Float = offset < 0 ? -1 : 1
        return cabDoors[side < 0 ? 0 : 1].open < 0.87 ? side : nil
    }

    func openCabDoor(_ side: Float) {
        guard cabDoors.count == 2 else { return }
        cabDoors[side < 0 ? 0 : 1].opening = true
    }

    func amenityNear(_ player: SCNVector3) -> Amenity? {
        let localZ = player.z - z
        let localX = player.x - track
        guard localX > 0.26 else { return nil }
        if abs(localZ - Self.cars[0] - 11.1) < 0.92 { return .radio }
        if abs(localZ - Self.cars[1] - 11.1) < 0.92 { return .kettle }
        if abs(localZ - Self.cars[2] + 11.1) < 0.92 { return .bulletin }
        return nil
    }

    func nearestTraveler(_ player: SCNVector3) -> RailPerson.Traveler? {
        let nearby = settled.map(\.person) + riders.filter { $0.person.node.parent === node }.map { $0.person }
        let localZ = player.z - z, localX = player.x - track
        let matches = nearby.filter { person in
            !person.isDown && abs(person.node.position.x - localX) < 1.8 && abs(person.node.position.z - localZ) < 1.7
        }
        return matches.min { abs($0.node.position.z - localZ) < abs($1.node.position.z - localZ) }?.profile
    }

    private var seatRows: [Float] {
        limit < 90 ? [-3.35, 3.35] : [-9.5, -4.4, -2.7, -1.0, 0.7, 2.4, 4.1, 9.1]
    }

    func permitsInterior(from old: SCNVector3, to new: SCNVector3) -> Bool {
        let local = new.z - z
        if cabDoors.count == 2 {
            for (index, side) in ([-1 as Float, 1]).enumerated() {
                let bulkhead = z + side * Self.cabWall
                let passable = cabDoors[index].open >= 0.87 && abs(new.x - track) <= 0.49
                if !passable {
                    let wall = RailRect(x: track, z: bulkhead, halfWidth: 1.42, halfLength: 0.105)
                    if !WalkingBarrier(area: wall, top: 3.2).letsThrough(from: old, to: new, padding: 0.13) { return false }
                }
            }
        }
        for car in Self.cars where abs(local - car) < 12.6 {
            for row in seatRows {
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
        let side: Float = player.x < track ? -1 : 1
        let occupied = Set(settled.map(\.seat) + riders.filter(\.boards).map(\.assignment))
        let localZ = player.z - z
        guard let candidate = allSeats.filter({ $0.side == side && abs($0.z - localZ) < 1.07 && !occupied.contains($0) })
            .min(by: { abs($0.z - localZ) < abs($1.z - localZ) }) else { return nil }
        return SCNVector3(track + candidate.position.x, Self.floor, z + candidate.z)
    }

    func reservePlayerSeat(at point: SCNVector3) {
        let side: Float = point.x < track ? -1 : 1
        playerSeat = allSeats.first { $0.side == side && abs($0.z - (point.z - z)) < 0.02 }
    }

    func releasePlayerSeat() { playerSeat = nil }

    func rungPosition(_ y: Float, end: Float, side: Float) -> SCNVector3 {
        SCNVector3(track + side * 0.87, y, z + end * (Self.halfLength + 0.20))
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

    func redirect(to destination: Stop, offset: Float, time: Float) {
        guard !manual, let index = calls.firstIndex(where: { Stop.route[$0].z == destination.z }) else { return }
        prepareDeparture(time: time)
        call = index == 0 ? calls.count - 1 : 0
        target = index
        routeDirection = target > call ? 1 : -1
        node.position.z = destination.z - travelSign * offset
        speed = min(limit / 3.6 * 0.73, 24)
        acceleration = 0
        emergency = 0
        setDoorTravel(0)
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
        driver.detail(for: local, at: driver.node.position, faceRange: 9)
        for sitter in settled { sitter.person.detail(for: local, at: sitter.person.node.position, faceRange: 9) }
        for rider in riders where rider.person.node.parent === node {
            rider.person.detail(for: local, at: rider.person.node.position, faceRange: 9)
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
        let animatePeople = modelReady && (player.map { abs($0.z - z) < 66 && abs($0.x - track) < 13 } ?? true)
        let showInterior = player.map { abs($0.z - z) < 75 && abs($0.x - track) < 22 } ?? true
        if let interiorMesh, interiorMesh.isHidden == showInterior { interiorMesh.isHidden = !showInterior }
        let animateCosmetics = time >= nextAppearanceUpdate || time < nextAppearanceUpdate - 1
        if animateCosmetics {
            nextAppearanceUpdate = time + 0.085
            if let player, visual && modelReady { updatePeopleDetail(near: player) }
        }
        if visual && modelReady {
            let canSeeWheels = player.map { abs($0.z - z) < 70 && abs($0.x - track) > 1.65 && abs($0.x - track) < 26 } ?? true
            animateRolling(dt: dt, time: time, showInterior: showInterior, showWheels: canSeeWheels)
        }
        let riderAtDoor = animatePeople && riders.contains { rider in
            let x = abs(rider.person.node.position.x)
            return x > Self.halfWidth - 0.25 && x < Self.halfWidth + 0.24
        }
        let blocked = player.map(nearDoor) == true || riderAtDoor
        switch phase {
        case .stopped:
            dwell -= dt
            dwellElapsed += dt
            setDoorTravel(min(1, doorTravel + dt * 0.88))
            if animatePeople {
                if passengersNeedReset {
                    passengersNeedReset = false
                    planPassengers(time: time)
                }
                updatePassengers(time: time)
            }
            if (manual ? lever > 0.12 : dwell <= 0) {
                phase = .warning
                warning = 1.7
            }
        case .warning:
            dwellElapsed += dt
            if animatePeople { updatePassengers(time: time) }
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
            if doorTravel == 0 { prepareDeparture(time: time) }
        case .running:
            let distanceLeft = abs(nextStop.z - z)
            let distanceFromStop = abs(currentStop.z - z)
            let extra = boostActive ? min(1, (lever - 1) / 0.60) : 0
            let runningLimit = limit * (1 + 0.42 * extra)
            let cruise = (runningLimit - 2.2 + sin(time * 0.12 + track) * 2.2) / 3.6
            let approach = 10 + distanceFromStop * 0.25
            let anticipatedDistance = max(0, distanceLeft - speed * 0.80)
            let approachBrake = sqrt(2 * 0.82 * anticipatedDistance)
            let brakeSpeed = min(approachBrake, max(0.14, distanceLeft * 0.68))
            let desired = min(cruise, min(approach, brakeSpeed))
            let traction = (0.57 + 0.42 * max(0, 1 - speed / (runningLimit / 3.6))) * (1 + 0.42 * extra)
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

    private func prepareDeparture(time: Float) {
        phase = .running
        for rider in riders {
            let inside = abs(rider.person.node.position.x) < Self.halfWidth
            if inside {
                settle(rider.person, in: rider.assignment)
            } else {
                continueOnPlatform(rider.person, time: time)
            }
        }
        riders.removeAll(keepingCapacity: true)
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

    private func animateRolling(dt: Float, time: Float, showInterior: Bool, showWheels: Bool) {
        if wheelHubs.first?.isHidden == showWheels {
            for hub in wheelHubs { hub.isHidden = !showWheels }
        }
        if showWheels {
            spin = (spin + speed * dt / 0.39 * travelSign).truncatingRemainder(dividingBy: 2 * .pi)
            for hub in wheelHubs { hub.eulerAngles.x = spin }
        }
        if showInterior {
            let movement = min(1, speed / 59)
            outerMesh?.eulerAngles.z = sin(time * 9.2) * movement * 0.0019
            collector?.eulerAngles.z = sin(time * 7.7) * movement * 0.008
        }
        let target: Float = manual ? 1 : 0
        if abs(driverOffset - target) > 0.005 {
            driverOffset += (target - driverOffset) * min(1, dt * 7)
            positionDriver()
        }
        for index in cabDoors.indices where cabDoors[index].opening && cabDoors[index].open < 1 {
            cabDoors[index].open = min(1, cabDoors[index].open + dt * 1.44)
            let amount = cabDoors[index].open
            cabDoors[index].panel.position.x = 1.13 * amount * amount * (3 - 2 * amount)
        }
    }

    private func showDoors() {
        guard shownDoorTravel != doorTravel else { return }
        shownDoorTravel = doorTravel
        let travel = doorTravel * doorTravel * (3 - 2 * doorTravel) * 0.79
        for slider in sliders { slider.panel.position.z = slider.center + travel * slider.direction }
    }

    private func planPassengers(time: Float = 0) {
        guard !allSeats.isEmpty else { return }
        shore.removeAll { guest in
            guard abs(guest.startingPoint.z - currentStop.z) < 70 else { return false }
            guest.person.node.removeFromParentNode()
            return true
        }
        lastArrival += 1
        let seed = Int(limit) + call * 13 + lastArrival * 23
        var random = RailRandom(seed: seed)
        if initialPassengers {
            initialPassengers = false
            for (index, car) in Self.cars.enumerated() {
                let row: Float = limit < 90 ? 3.35 : (index.isMultiple(of: 2) ? 2.4 : -2.7)
                let seat = Seat(side: index.isMultiple(of: 2) ? -1 : 1, z: car + row)
                settle(RailPerson.traveler(seed + index), in: seat)
            }
        }
        let leaving = Array(settled.filter { !$0.person.isDown }.prefix(lastArrival.isMultiple(of: 2) ? 1 : 2))
        settled.removeAll { sitter in leaving.contains { $0.person === sitter.person } }
        for (index, sitter) in leaving.enumerated() {
            riders.append(makeRider(sitter.person, seat: sitter.seat, boards: false, delay: 1.30 + Float(index) * 1.05))
        }
        var taken = Set(settled.map(\.seat) + leaving.map(\.seat))
        if let playerSeat { taken.insert(playerSeat) }
        for index in 0..<3 {
            let car = Self.cars[(index + lastArrival) % Self.cars.count]
            let seats = allSeats.filter { abs($0.z - car) < 10 && !taken.contains($0) }
            guard !seats.isEmpty else { continue }
            let seat = seats[min(seats.count - 1, Int(random.next() * Float(seats.count)))]
            taken.insert(seat)
            let person = RailPerson.traveler(seed + 5 + index * 2)
            let door = doorway(for: seat)
            let clearAt: Float = riders.filter { abs($0.doorway - door) < 0.01 }.map { rider -> Float in
                let crossingTime = rider.boards ? 2.8 : rider.travelSeconds + 0.95
                return rider.offset + crossingTime
            }.max() ?? 0
            let rider = makeRider(person, seat: seat, boards: true, delay: max(clearAt, 4.05 + Float(index) * 0.94))
            node.addChildNode(person.node)
            if let start = rider.path.first { person.pose(at: start, angle: .pi / 2, step: 0) }
            riders.append(rider)
        }
    }

    private func doorway(for seat: Seat) -> Float {
        Self.doorways.min { abs($0 - seat.z) < abs($1 - seat.z) } ?? 6.8
    }

    private func makeRider(_ person: RailPerson, seat: Seat, boards: Bool, delay: Float) -> Rider {
        let door = doorway(for: seat)
        let approachZ = seat.z + (door < seat.z ? -0.24 : 0.24)
        let lane: Float = seat.side < 0 ? 0.16 : -0.16
        let points = [
            SCNVector3(3.20, 0.65, door + (boards ? -0.64 : 0.72)),
            SCNVector3(2.07, 0.65, door),
            SCNVector3(1.38, Self.floor - 0.12, door),
            SCNVector3(0.82, Self.floor, door),
            SCNVector3(lane, Self.floor, door),
            SCNVector3(lane, Self.floor, approachZ),
            SCNVector3(seat.side * 0.70, Self.floor, seat.z),
            seat.position,
        ]
        let path = boards ? points : Array(points.reversed())
        let segments = zip(path, path.dropFirst()).map { a, b in hypotf(b.x - a.x, b.z - a.z) }
        let length = segments.reduce(0, +)
        let speed: Float = [1.32, 1.20, 1.41, 1.26][person.posture]
        return Rider(person: person, offset: delay, assignment: seat, boards: boards,
                     path: path, segments: segments, distance: length, doorway: door, travelSeconds: length / speed)
    }

    private func updatePassengers(time: Float) {
        guard !riders.isEmpty else { return }
        for index in riders.indices.reversed() {
            let rider = riders[index]
            let age = dwellElapsed - rider.offset
            guard age >= 0 else { continue }
            if rider.person.isDown {
                if abs(rider.person.node.position.x) > Self.halfWidth { continueOnPlatform(rider.person, time: time) }
                else { settled.append(Sitter(person: rider.person, seat: rider.assignment)) }
                riders.remove(at: index)
                continue
            }
            if !rider.boards && age < 0.73 {
                rider.person.seated(progress: 1 - age / 0.73)
                continue
            }
            let walked = age - (rider.boards ? 0 : 0.73)
            if walked >= rider.travelSeconds {
                if rider.boards {
                    let p = min(1, (walked - rider.travelSeconds) / 0.76)
                    turnIntoSeat(rider, phase: p)
                    if p < 1 { continue }
                    settle(rider.person, in: rider.assignment)
                } else {
                    continueOnPlatform(rider.person, time: time)
                }
                riders.remove(at: index)
                continue
            }
            let sample = location(of: rider, fraction: walked / rider.travelSeconds)
            let angle = atan2f(-sample.direction.x, -sample.direction.z)
            let facing = rider.person.node.eulerAngles.y
            let turn = atan2f(sinf(angle - facing), cosf(angle - facing))
            rider.person.pose(at: sample.position, angle: facing + turn * 0.18, step: 0.28)
        }
    }

    private func location(of rider: Rider, fraction: Float) -> (position: SCNVector3, direction: SCNVector3) {
        var left = fraction * rider.distance
        for (index, length) in rider.segments.enumerated() {
            let a = rider.path[index], b = rider.path[index + 1]
            if left <= length || index == rider.segments.count - 1 {
                let p = min(1, left / max(0.001, length))
                let direction = SCNVector3(b.x - a.x, b.y - a.y, b.z - a.z)
                return (SCNVector3(a.x + direction.x * p, a.y + direction.y * p, a.z + direction.z * p), direction)
            }
            left -= length
        }
        return (rider.assignment.position, SCNVector3(0, 0, -1))
    }

    private func turnIntoSeat(_ rider: Rider, phase: Float) {
        let side = rider.assignment.side
        let angle = -side * .pi / 2 + side * .pi * min(1, phase * 1.62)
        rider.person.pose(at: rider.assignment.position, angle: angle, step: 0)
        rider.person.seated(progress: max(0, (phase - 0.28) / 0.72), height: 0.52)
    }

    private func settle(_ person: RailPerson, in seat: Seat) {
        if person.node.parent !== node { node.addChildNode(person.node) }
        person.pose(at: seat.position, angle: seat.facing, step: 0)
        person.seated(height: 0.52)
        settled.append(Sitter(person: person, seat: seat))
    }

    private func continueOnPlatform(_ person: RailPerson, time: Float) {
        guard let parent = node.parent else { return }
        let position = node.convertPosition(person.node.position, to: parent)
        parent.addChildNode(person.node)
        person.node.position = position
        shore.append(PlatformGuest(person: person, startingPoint: position, arrived: time))
    }

    private func positionDriver() {
        let position = SCNVector3(-0.50 + driverOffset * 1.35, Self.floor,
                                  travelSign * (Self.halfLength - 1.15 - driverOffset * 0.59))
        driver.pose(at: position, angle: travelSign < 0 ? 0 : .pi, step: 0)
    }

    private func buildBody() {
        for car in Self.cars {
            railBox(body, SCNVector3(0, 0.75, car), SCNVector3(2.98, 0.45, 24.86), saltedSteel, bevel: 0.11)
            railBox(body, SCNVector3(0, Self.floor - 0.042, car), SCNVector3(2.81, 0.083, 24.96), cabin)
            railBox(body, SCNVector3(0, 3.33, car), SCNVector3(2.97, 0.30, 24.85), steel, bevel: 0.13)
            railBox(furnishings, SCNVector3(0, 3.173, car), SCNVector3(0.15, 0.04, 20.25), lamp, bevel: 0.022)
            if limit == 210 {
                for side: Float in [-1, 1] {
                    railBox(body, SCNVector3(side * 1.355, 0.67, car), SCNVector3(0.30, 0.30, 24.44), trim, bevel: 0.085)
                    railBox(body, SCNVector3(side * 1.49, 0.78, car), SCNVector3(0.028, 0.048, 23.88), rearMarker, bevel: 0.008)
                }
            } else if limit == 115 {
                for z: Float in [-5.0, 4.6] {
                    for band in 0..<4 {
                        railBox(body, SCNVector3(0, 3.509 + Float(band) * 0.004, car + z + Float(band) * 0.178),
                                SCNVector3(1.09, 0.12, 0.10), saltedSteel, bevel: 0.025)
                    }
                }
                for side: Float in [-1, 1] {
                    railBox(furnishings, SCNVector3(side * 1.17, 2.59, car), SCNVector3(0.40, 0.074, 16.0), dark, bevel: 0.026)
                }
            }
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
                    buildWheel(at: SCNVector3(side * 0.76, 0.43, car + z), side: side)
                }
                if limit < 90 {
                    for z: Float in [-3.35, 3.35] {
                        railBox(furnishings, SCNVector3(side * 1.06, 1.43, car + z), SCNVector3(0.57, 0.16, 3.54), seatTrim, bevel: 0.055)
                        railBox(furnishings, SCNVector3(side * 1.29, 1.72, car + z), SCNVector3(0.15, 0.58, 3.54), seatTrim, bevel: 0.055)
                    }
                    continue
                }
                for z: Float in [-9.5, -4.4, -2.7, -1.0, 0.7, 2.4, 4.1, 9.1] {
                    railBox(furnishings, SCNVector3(side * 1.015, 1.42, car + z), SCNVector3(0.48, 0.16, 0.82), seatTrim, bevel: 0.045)
                    railBox(furnishings, SCNVector3(side * 1.28, 1.70, car + z), SCNVector3(0.17, 0.60, 0.82), seatTrim, bevel: 0.045)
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
        buildAmenities()
        let exterior = body.flattenedClone()
        outerMesh = exterior
        node.addChildNode(exterior)
        let interior = furnishings.flattenedClone()
        interiorMesh = interior
        node.addChildNode(interior)
        node.addChildNode(driver.node)
        if limit < 190 { buildCurrentCollector() }
    }

    private func buildWheel(at center: SCNVector3, side: Float) {
        let wheel = SCNCylinder(radius: 0.39, height: 0.17)
        wheel.radialSegmentCount = 14
        wheel.materials = [dark]
        let fixed = SCNNode(geometry: wheel)
        fixed.position = center
        fixed.eulerAngles.z = .pi / 2
        body.addChildNode(fixed)
        let hub = SCNNode()
        hub.position = SCNVector3(center.x + side * 0.093, center.y, center.z)
        for angle: Float in [0, .pi / 2, .pi, .pi * 1.5] {
            let spoke = railBox(hub, SCNVector3(0, cos(angle) * 0.19, sin(angle) * 0.19),
                                SCNVector3(0.034, 0.28, 0.036), steel, bevel: 0.008)
            spoke.eulerAngles.x = angle
        }
        let rim = railBox(hub, SCNVector3Zero, SCNVector3(0.072, 0.18, 0.18), dark, bevel: 0.035)
        rim.name = "wheel-hub"
        let rotatingHub = hub.flattenedClone()
        node.addChildNode(rotatingHub)
        wheelHubs.append(rotatingHub)
        railBox(body, SCNVector3(center.x + side * 0.19, center.y + 0.28, center.z),
                SCNVector3(0.18, 0.21, 0.23), saltedSteel, bevel: 0.05)
    }

    private func buildCurrentCollector() {
        let stand = SCNNode()
        stand.position = SCNVector3(0, 0, -0.65)
        railBox(stand, SCNVector3(0, 3.55, 0), SCNVector3(0.94, 0.18, 1.7), dark, bevel: 0.05)
        for x: Float in [-0.19, 0.19] {
            for side: Float in [-1, 1] {
                let knee = SIMD3<Float>(x, 4.12, side * 0.46)
                let foot = SIMD3<Float>(x, 3.66, 0)
                let apex = SIMD3<Float>(x, 4.70, 0)
                addCollectorRod(to: stand, from: foot, to: knee)
                addCollectorRod(to: stand, from: knee, to: apex)
                railBox(stand, SCNVector3(knee.x, knee.y, knee.z), SCNVector3(0.125, 0.09, 0.095), dark, bevel: 0.019)
            }
        }
        railBox(stand, SCNVector3(0, 4.737, 0), SCNVector3(1.02, 0.062, 0.18), steel)
        railBox(stand, SCNVector3(0, 4.775, 0), SCNVector3(0.87, 0.020, 0.15), dark)
        node.addChildNode(stand)
        collector = stand
        let glow = railMaterial(0xDBF6FF, light: 0xFFFFFF)
        spark = railBox(node, SCNVector3(0.04, 4.80, -0.65), SCNVector3(0.17, 0.16, 0.09), glow, bevel: 0.055)
        spark?.opacity = 0
    }

    private func addCollectorRod(to group: SCNNode, from start: SIMD3<Float>, to end: SIMD3<Float>) {
        let delta = end - start
        let cylinder = SCNCylinder(radius: 0.033, height: CGFloat(simd_length(delta)))
        cylinder.radialSegmentCount = 8
        cylinder.materials = [rearMarker]
        let rod = SCNNode(geometry: cylinder)
        rod.simdPosition = (start + end) / 2
        rod.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(delta))
        group.addChildNode(rod)
    }

    private func buildAmenities() {
        for (index, place) in zip(Self.cars.indices, [-13.9 as Float, 11.1, 13.9]) {
            let colors = [0x81B9A6, 0xD6AC73, 0xDAE9E8]
            let caseMaterial = railMaterial(colors[index], light: colors[index] >> 2 & 0x3F3F3F)
            railBox(furnishings, SCNVector3(1.28, 1.84, place), SCNVector3(0.19, 0.26, 0.34), dark, bevel: 0.031)
            railBox(furnishings, SCNVector3(1.174, 1.84, place), SCNVector3(0.018, 0.12, 0.23), caseMaterial, bevel: 0.018)
        }
    }

    private func buildSide(car: Float, side: Float) {
        let x = side * Self.halfWidth
        let spans: [(Float, Float)] = [(-12.4, -7.64), (-5.96, 5.96), (7.64, 12.4)]
        for (start, end) in spans {
            let z = car + (start + end) / 2
            let length = end - start
            railBox(body, SCNVector3(x, 1.36, z), SCNVector3(0.11, 0.76, length), steel)
            railBox(body, SCNVector3(x + side * 0.055, 1.48, z), SCNVector3(0.02, 0.21, length), trim)

            let pane = railBox(node, SCNVector3(x, 2.23, z), SCNVector3(0.07, 0.98, length), glass)
            pane.name = "breakable-pane"
            railBox(body, SCNVector3(x + side * 0.025, 1.77, z), SCNVector3(0.062, 0.14, length), windowFrost)
            railBox(body, SCNVector3(x + side * 0.055, 1.055, z), SCNVector3(0.016, 0.16, length), saltedSteel)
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

                let pane = railBox(panel, SCNVector3(0, 2.25, 0), SCNVector3(0.07, 0.97, 0.65), glass)
                pane.name = "breakable-pane"
                railBox(panel, SCNVector3(0, 2.88, 0), SCNVector3(0.09, 0.29, 0.79), trim)
                railBox(panel, SCNVector3(0, 1.944, direction * -0.399), SCNVector3(0.104, 1.90, 0.028), doorSeal, bevel: 0.006)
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
        let divider = sign * Self.cabWall
        let frame = SCNNode()
        for side: Float in [-1, 1] {
            railBox(frame, SCNVector3(side * 0.973, 2.08, divider), SCNVector3(0.88, 2.16, 0.17), cabin)
            railBox(frame, SCNVector3(side * 0.535, 2.05, divider), SCNVector3(0.092, 2.13, 0.21), doorSeal, bevel: 0.013)
        }
        railBox(frame, SCNVector3(0, 3.085, divider), SCNVector3(1.10, 0.19, 0.17), dark, bevel: 0.016)
        railBox(frame, SCNVector3(0, 3.01, divider - sign * 0.098), SCNVector3(0.42, 0.065, 0.019), lamp)
        furnishings.addChildNode(frame.flattenedClone())
        let panel = SCNNode()
        panel.position.z = divider
        railBox(panel, SCNVector3(0, 1.72, 0), SCNVector3(1.07, 1.46, 0.12), dark, bevel: 0.028)
        railBox(panel, SCNVector3(0, 2.59, 0), SCNVector3(0.82, 0.38, 0.085), glass, bevel: 0.025)
        railBox(panel, SCNVector3(0.433, 2.59, 0), SCNVector3(0.16, 0.45, 0.13), dark, bevel: 0.017)
        railBox(panel, SCNVector3(-0.433, 2.59, 0), SCNVector3(0.16, 0.45, 0.13), dark, bevel: 0.017)
        railBox(panel, SCNVector3(0, 2.857, 0), SCNVector3(1.07, 0.14, 0.12), dark, bevel: 0.026)
        railBox(panel, SCNVector3(0.36, 1.98, -sign * 0.09), SCNVector3(0.16, 0.035, 0.068), steel, bevel: 0.014)
        let doorMesh = panel.flattenedClone()
        node.addChildNode(doorMesh)
        cabDoors.append(CabDoor(panel: doorMesh))
        for index in 0..<4 {
            let c = railMaterial(index.isMultiple(of: 2) ? 0x8EC6A6 : 0xD4A56B, light: index.isMultiple(of: 2) ? 0x518167 : 0x886141)
            railBox(furnishings, SCNVector3(-0.83 + Float(index) * 0.15, 1.747, end - sign * 0.61),
                    SCNVector3(0.07, 0.016, 0.054), c, bevel: 0.009)
        }
        for side: Float in [-1, 1] {
            railBox(body, SCNVector3(side * 0.99, 1.34, end + sign * 0.12), SCNVector3(0.33, 0.19, 0.11), lamp, bevel: 0.038)
            let middle = side * 0.87
            for edge: Float in [-0.22, 0.22] {
                railBox(body, SCNVector3(middle + edge, 1.93, end + sign * 0.19), SCNVector3(0.056, 3.01, 0.07), rearMarker)
            }
            let ladder = SCNNode()
            for step in 0..<Self.rungCount {
                let y = Self.rungStart + Float(step) * Self.rungStep
                railBox(ladder, SCNVector3(middle, y, end + sign * 0.19),
                        SCNVector3(0.45, 0.086, 0.090), rearMarker, bevel: 0.016)
            }
            node.addChildNode(ladder.flattenedClone())
        }
    }
}

extension RailTrain {
    var diagnosticModelReady: Bool { modelReady }
    var diagnosticAtDoor: Bool { riders.contains { abs($0.person.node.position.x - Self.halfWidth) < 0.21 } }
    var diagnosticInAisle: Bool {
        riders.contains { $0.boards && abs($0.person.node.position.x) < 0.41 &&
            abs($0.person.node.position.z - $0.assignment.z) > 0.55 }
    }
    var diagnosticSeating: Bool {
        riders.contains { $0.boards && dwellElapsed - $0.offset >= $0.travelSeconds &&
            dwellElapsed - $0.offset < $0.travelSeconds + 0.76 }
    }
    var diagnosticSeatedCount: Int { settled.count }
    var diagnosticSeatsUnique: Bool { Set(settled.map(\.seat)).count == settled.count }
}
