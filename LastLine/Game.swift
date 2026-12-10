import SceneKit
import SwiftUI
import UIKit

@main struct LastLine: App {
    var body: some Scene { WindowGroup { Screen().ignoresSafeArea().statusBarHidden() } }
}

private struct Screen: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> GameController { GameController() }
    func updateUIViewController(_ controller: GameController, context: Context) {}
}

final class GameController: UIViewController {
    private enum Place {
        case ground
        case inside(RailTrain)
        case ladder(RailTrain, Float)
        case roof(RailTrain)

        var train: RailTrain? {
            switch self {
            case let .inside(train), let .ladder(train, _), let .roof(train): train
            case .ground: nil
            }
        }
    }

    private enum Hand: Int { case left, right }

    private struct Reach {
        let hand: Hand
        let started: Float
        let from: Float
        let to: Float
        let oldGrip: Float
        let newGrip: Float
    }

    private let world = RailWorld()
    private let viewport = SCNView()
    private let eye = SCNNode()
    private let hands = SCNNode()
    private let leftHand = SCNNode()
    private let rightHand = SCNNode()
    private var ladderHands: [SCNNode] = []
    private let beam = SCNNode()
    private let thumbPad = UIView()
    private let thumb = UIView()
    private let lookArea = UIView()
    private let status = UILabel()
    private let prompt = UILabel()
    private let climb = UIButton(type: .system)
    private let descend = UIButton(type: .system)
    private let phoneButton = UIButton(type: .system)
    private let phone = RidePhoneState()
    private let release = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private var phoneHost: UIHostingController<RidePhone>?
    private var trains: [RailTrain] = []
    private var place = Place.ground
    private var feet = SCNVector3(12.8, 0.65, 27.5)
    private var cameraHeight: Float = 2.27
    private var yaw: Float = 0.30
    private var pitch: Float = 0
    private var verticalSpeed: Float = 0
    private var movement = CGPoint.zero
    private var walkingVelocity = SIMD2<Float>.zero
    private var gaitStrength: Float = 0
    private var impact: Float = 0
    private var fallDrift: Float = 0
    private var ladderDirection: Float = 1
    private var gripHeights: [Float] = [0.55, 0.89]
    private var lastGrip: Hand?
    private var reach: Reach?
    private var elapsed: Float = 0
    private var lastTime: CFTimeInterval = 0
    private var nextReadout: Float = 0
    private var step: Float = 0
    private var isGrounded = true
    private var timer: CADisplayLink?

    override func viewDidLoad() {
        super.viewDidLoad()
        let root = world.scene.rootNode
        trains = [
            RailTrain(name: "Полюс", limit: 80, track: 7, tint: 0x965B42, calls: [0, 1, 2, 3], initial: 0, dwell: 42, parent: root),
            RailTrain(name: "Прилив", limit: 160, track: 0, tint: 0x527681, calls: [0, 2, 3], initial: 1, dwell: 13, parent: root),
            RailTrain(name: "Стриж", limit: 250, track: -7, tint: 0x4D688A, calls: [0, 3], initial: 0, dwell: 60, parent: root),
        ]
        configureCamera()
        configureControls()
        updateReadouts()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 10, dy: 8)
        viewport.frame = view.bounds
        lookArea.frame = view.bounds
        status.frame = CGRect(x: safe.minX, y: safe.minY, width: min(390, safe.width - 66), height: 48)
        prompt.frame = CGRect(x: safe.midX - min(safe.width - 140, 400) / 2, y: safe.maxY - 38,
                              width: min(safe.width - 140, 400), height: 38)
        thumbPad.frame = CGRect(x: safe.minX + 6, y: safe.maxY - 106, width: 98, height: 98)
        thumb.center = CGPoint(x: 49, y: 49)
        climb.frame = CGRect(x: safe.maxX - 56, y: safe.maxY - 65, width: 56, height: 54)
        descend.frame = CGRect(x: safe.maxX - 118, y: safe.maxY - 65, width: 56, height: 54)
        phoneButton.frame = CGRect(x: safe.maxX - 50, y: safe.minY, width: 50, height: 48)
        if let phoneHost {
            let width = min(safe.width - 70, 315)
            phoneHost.view.frame = CGRect(x: safe.midX - width / 2, y: safe.minY, width: width, height: safe.height)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        lastTime = 0
        timer?.invalidate()
        let display = CADisplayLink(target: self, selector: #selector(frame(_:)))
        display.add(to: .main, forMode: .common)
        timer = display
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
        timer = nil
    }

    private func configureCamera() {
        viewport.scene = world.scene
        viewport.preferredFramesPerSecond = 60
        viewport.isPlaying = true
        viewport.rendersContinuously = true
        viewport.antialiasingMode = .multisampling2X
        viewport.backgroundColor = railColor(0x9FB3C2)
        view.addSubview(viewport)
        eye.camera = SCNCamera()
        eye.camera?.fieldOfView = 72
        eye.camera?.zNear = 0.024
        eye.camera?.zFar = 440
        eye.position = SCNVector3(feet.x, cameraHeight, feet.z)
        eye.eulerAngles.y = yaw
        world.scene.rootNode.addChildNode(eye)
        viewport.pointOfView = eye
        eye.addChildNode(hands)
        let sleeve = railMaterial(0x354A58)
        let mitten = railMaterial(0x4F5556)
        let cuff = railMaterial(0x192A34)
        for (index, arm) in [leftHand, rightHand].enumerated() {
            let side: Float = index == 0 ? -1 : 1
            arm.eulerAngles = SCNVector3(-0.2, -side * 0.26, side * 0.22)
            railBox(arm, SCNVector3(0, -0.024, 0.085), SCNVector3(0.092, 0.076, 0.23), sleeve, bevel: 0.032)
            railBox(arm, SCNVector3(0, -0.008, -0.011), SCNVector3(0.085, 0.073, 0.059), cuff, bevel: 0.033)
            railBox(arm, SCNVector3(0, 0.008, -0.064), SCNVector3(0.071, 0.057, 0.105), mitten, bevel: 0.027)
            railBox(arm, SCNVector3(-side * 0.035, -0.012, -0.056), SCNVector3(0.03, 0.036, 0.05), mitten, bevel: 0.013)
            hands.addChildNode(arm)
            let grip = arm.clone()
            grip.isHidden = true
            world.scene.rootNode.addChildNode(grip)
            ladderHands.append(grip)
        }
        beam.light = SCNLight()
        beam.light?.type = .spot
        beam.light?.color = railColor(0xFFEACD)
        beam.light?.spotInnerAngle = 24
        beam.light?.spotOuterAngle = 49
        beam.light?.attenuationStartDistance = 3
        beam.light?.attenuationEndDistance = 36
        beam.light?.intensity = 0
        beam.position = SCNVector3(0.13, -0.12, -0.18)
        eye.addChildNode(beam)
    }

    private func configureControls() {
        lookArea.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(turn(_:))))
        view.addSubview(lookArea)
        thumbPad.backgroundColor = railColor(0x1C2932).withAlphaComponent(0.58)
        thumbPad.layer.cornerRadius = 49
        thumbPad.layer.borderWidth = 1
        thumbPad.layer.borderColor = UIColor.white.withAlphaComponent(0.45).cgColor
        thumbPad.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(walk(_:))))
        view.addSubview(thumbPad)
        thumb.frame = CGRect(x: 0, y: 0, width: 39, height: 39)
        thumb.layer.cornerRadius = 19.5
        thumb.backgroundColor = railColor(0xD2E7EF).withAlphaComponent(0.54)
        thumb.isUserInteractionEnabled = false
        thumbPad.addSubview(thumb)
        thumbPad.accessibilityLabel = "Движение"
        lookArea.accessibilityLabel = "Обзор"
        for label in [status, prompt] {
            label.layer.cornerRadius = 11
            label.clipsToBounds = true
            label.backgroundColor = railColor(0x18272F).withAlphaComponent(0.80)
            label.textColor = railColor(0xEDF5F8)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.70
            view.addSubview(label)
        }
        status.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        status.numberOfLines = 2
        prompt.font = .systemFont(ofSize: 13, weight: .semibold)
        prompt.textAlignment = .center
        for button in [climb, descend, phoneButton] {
            button.tintColor = .white
            button.backgroundColor = railColor(0x20333F).withAlphaComponent(0.90)
            button.layer.cornerRadius = 15
            view.addSubview(button)
        }
        for button in [climb, descend] {
            button.titleLabel?.font = .monospacedSystemFont(ofSize: 22, weight: .bold)
        }
        climb.addTarget(self, action: #selector(leftAction), for: .touchDown)
        descend.addTarget(self, action: #selector(rightAction), for: .touchDown)
        phoneButton.setImage(UIImage(systemName: "iphone"), for: .normal)
        phoneButton.accessibilityLabel = "Телефон"
        phoneButton.addTarget(self, action: #selector(togglePhone), for: .touchUpInside)
    }

    @objc private func togglePhone() {
        if let host = phoneHost {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            phoneHost = nil
            thumbPad.isHidden = false
            phoneButton.setImage(UIImage(systemName: "iphone"), for: .normal)
        } else {
            movement = .zero
            updateReadouts()
            let host = UIHostingController(rootView: RidePhone(state: phone))
            host.view.backgroundColor = .clear
            host.view.layer.cornerRadius = 23
            host.view.clipsToBounds = true
            addChild(host)
            view.insertSubview(host.view, belowSubview: phoneButton)
            host.didMove(toParent: self)
            phoneHost = host
            thumbPad.isHidden = true
            phoneButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        }
        phoneButton.accessibilityLabel = phoneHost == nil ? "Телефон" : "Убрать телефон"
        view.setNeedsLayout()
        updateReadouts()
    }

    @objc private func walk(_ gesture: UIPanGestureRecognizer) {
        let delta = gesture.translation(in: thumbPad)
        let norm = max(31, hypot(delta.x, delta.y))
        movement = gesture.state == .changed ? CGPoint(x: delta.x / norm, y: delta.y / norm) : .zero
        thumb.center = CGPoint(x: 49 + movement.x * 26, y: 49 + movement.y * 26)
    }

    @objc private func turn(_ gesture: UIPanGestureRecognizer) {
        guard phoneHost == nil else { return }
        let delta = gesture.translation(in: lookArea)
        yaw = (yaw - Float(delta.x) * 0.0045).truncatingRemainder(dividingBy: 2 * .pi)
        pitch = min(1.37, max(-1.37, pitch - Float(delta.y) * 0.0045))
        gesture.setTranslation(.zero, in: lookArea)
    }

    @objc private func leftAction() { handle(.left) }
    @objc private func rightAction() { handle(.right) }

    private func handle(_ hand: Hand) {
        guard phoneHost == nil else { return }
        switch place {
        case .ladder:
            if abs(movement.y) > 0.38 { ladderDirection = movement.y > 0 ? -1 : 1 }
        case .ground:
            guard isGrounded else { return }
            guard let (train, end) = nearbyLadder() else {
                if hand == .left { jump() }
                return
            }
            mount(train, end: end, direction: 1)
        case let .roof(train):
            guard isGrounded else { return }
            guard let end = train.ladderNear(feet) else {
                if hand == .left { jump() }
                return
            }
            mount(train, end: end, direction: -1)
        case .inside:
            if hand == .left, isGrounded { jump() }
            return
        }
        guard reach == nil, hand != lastGrip else { return }
        let nextHeight = feet.y + ladderDirection * 0.34
        let targetGrip = rung(near: nextHeight + (ladderDirection > 0 ? 1.37 : 0.84))
        reach = Reach(hand: hand, started: elapsed, from: feet.y, to: nextHeight,
                      oldGrip: gripHeights[hand.rawValue], newGrip: targetGrip)
        lastGrip = hand
        updateReadouts()
    }

    private func jump() {
        verticalSpeed = 4.25
        isGrounded = false
    }

    private func rung(near height: Float) -> Float {
        0.55 + min(8, max(0, ((height - 0.55) / 0.34).rounded())) * 0.34
    }

    private func nearbyLadder() -> (RailTrain, Float)? {
        for train in trains where train.isAtPlatform {
            if let end = train.ladderNear(feet) { return (train, end) }
        }
        return nil
    }

    private func mount(_ train: RailTrain, end: Float, direction: Float) {
        place = .ladder(train, end)
        feet.x = train.track + 0.62
        feet.z = train.z + end * (RailTrain.halfLength + 0.48)
        ladderDirection = direction
        verticalSpeed = 0
        walkingVelocity = .zero
        lastGrip = nil
        reach = nil
        gripHeights = [rung(near: feet.y + 0.94), rung(near: feet.y + 1.22)]
        pitch = min(pitch, -0.20)
    }

    @objc private func frame(_ link: CADisplayLink) {
        let dt: Float = lastTime == 0 ? 0 : Float(min(0.06, link.timestamp - lastTime))
        lastTime = link.timestamp
        guard dt > 0 else { return }
        elapsed += dt
        let carried = place.train
        let previousZ = carried?.z
        for train in trains { train.update(dt, time: elapsed) }
        if let carried, let previousZ { feet.z += carried.z - previousZ }
        if case let .ladder(train, end) = place {
            moveOnLadder(train, end: end, dt: dt)
        } else {
            walkWithCollisions(dt)
            updateElevation(dt)
        }
        world.update(around: feet, time: elapsed)
        if case .inside = place { world.setSnowHidden(true) }
        else { world.setSnowHidden(world.indoors(feet)) }
        updateCamera(dt)
        if elapsed >= nextReadout {
            nextReadout = elapsed + 0.14
            updateReadouts()
        }
    }

    private func moveOnLadder(_ train: RailTrain, end: Float, dt: Float) {
        let heading: Float = end > 0 ? 0 : .pi
        let difference = atan2f(sin(yaw - heading), cos(yaw - heading))
        let target = min(0.82, max(-0.82, difference))
        yaw = heading + difference + (target * 0.35 - difference) * min(1, dt * 13)
        guard let reach else { return }
        let progress = min(1, (elapsed - reach.started) / 0.34)
        let pull = max(0, (progress - 0.28) / 0.72)
        let ease = pull * pull * (3 - 2 * pull)
        let bottom = world.floor(at: feet)
        feet.y = min(RailTrain.roof, max(bottom, reach.from + (reach.to - reach.from) * ease))
        guard progress >= 1 else { return }
        gripHeights[reach.hand.rawValue] = reach.newGrip
        self.reach = nil
        if reach.to >= RailTrain.roof {
            feet.z = train.z + end * (RailTrain.halfLength - 0.44)
            place = .roof(train)
            isGrounded = true
        } else if reach.to <= bottom {
            feet.z += end * 0.30
            place = .ground
            isGrounded = true
        }
    }

    private func walkWithCollisions(_ dt: Float) {
        let x = Float(movement.x)
        let z = Float(movement.y)
        let walkingSpeed: Float
        switch place {
        case .inside, .roof: walkingSpeed = 3.25
        default: walkingSpeed = world.indoors(feet) ? 3.6 : 5.3
        }
        let desired = SIMD2<Float>((x * cos(yaw) + z * sin(yaw)) * walkingSpeed,
                                   (z * cos(yaw) - x * sin(yaw)) * walkingSpeed)
        walkingVelocity += (desired - walkingVelocity) * min(1, dt * (isGrounded ? 9 : 3.3))
        let previous = feet
        let dx = walkingVelocity.x * dt
        let dz = walkingVelocity.y * dt
        if abs(dx) > 0.0001 { move(to: SCNVector3(feet.x + dx, feet.y, feet.z)) }
        if abs(dz) > 0.0001 { move(to: SCNVector3(feet.x, feet.y, feet.z + dz)) }
        let travelled = hypotf(feet.x - previous.x, feet.z - previous.z)
        let pace = isGrounded ? min(1, travelled / (walkingSpeed * dt)) : 0
        gaitStrength += (pace - gaitStrength) * min(1, dt * 12)
        step += travelled * 3.4
    }

    private func move(to destination: SCNVector3) {
        switch place {
        case let .inside(train):
            if abs(destination.z - train.z) >= RailTrain.halfLength - 0.30 { return }
            if abs(destination.x - train.track) >= RailTrain.halfWidth - 0.12 {
                guard train.isDoor(at: destination) else { return }
                if abs(destination.x - train.track) >= RailTrain.halfWidth + 0.075 {
                    place = .ground
                    isGrounded = false
                    verticalSpeed = 0
                }
            }
        case let .roof(train):
            if !train.containsBody(destination) {
                place = .ground
                if isGrounded { verticalSpeed = 0 }
                isGrounded = false
                fallDrift = train.speed * train.travelSign
            }
        case .ground:
            guard world.permits(destination) else { return }
            if let train = trains.first(where: { $0.containsBody(destination, margin: 0.07) }), feet.y < RailTrain.roof - 0.05 {
                guard train.isDoor(at: destination), abs(destination.z - train.z) < RailTrain.halfLength - 0.40,
                      feet.y >= RailTrain.floor - 1.02 else { return }
                place = .inside(train)
                feet.y = RailTrain.floor
                verticalSpeed = 0
                isGrounded = true
            }
        case .ladder:
            return
        }
        feet.x = destination.x
        feet.z = destination.z
    }

    private func updateElevation(_ dt: Float) {
        let floor: Float
        switch place {
        case .inside: floor = RailTrain.floor
        case .roof: floor = RailTrain.roof
        case .ground:
            if !isGrounded && abs(fallDrift) > 0.02 {
                let proposed = SCNVector3(feet.x, feet.y, feet.z + fallDrift * dt)
                if world.permits(proposed) { feet.z = proposed.z }
            }
            if let train = trains.first(where: { $0.speed > 0.25 && $0.containsBody(feet, margin: 0.03) }), feet.y < RailTrain.roof - 0.10 {
                let side: Float = feet.x >= train.track ? 1 : -1
                feet.x = train.track + side * (RailTrain.halfWidth + 0.37)
            }
            floor = world.floor(at: feet)
        case .ladder: return
        }
        if isGrounded {
            if feet.y - floor > 0.11 { isGrounded = false }
            else { feet.y = floor }
            return
        }
        let previous = feet.y
        verticalSpeed -= 9.81 * dt
        feet.y += verticalSpeed * dt
        if case .inside = place, feet.y > 1.47 {
            feet.y = 1.47
            verticalSpeed = min(0, verticalSpeed)
        }
        if case .ground = place, verticalSpeed <= 0, previous >= RailTrain.roof, feet.y <= RailTrain.roof,
           let train = trains.first(where: { $0.containsBody(feet) }) {
            place = .roof(train)
            land(on: RailTrain.roof)
        } else if feet.y <= floor, verticalSpeed <= 0 {
            land(on: floor)
        }
    }

    private func land(on floor: Float) {
        impact = min(0.13, abs(verticalSpeed) * 0.013)
        feet.y = floor
        verticalSpeed = 0
        fallDrift = 0
        isGrounded = true
    }

    private func updateCamera(_ dt: Float) {
        let speed = place.train?.speed ?? 0
        let gust = 0.55 + 0.27 * sin(elapsed * 1.1 + feet.z * 0.013) + 0.15 * sin(elapsed * 3.3)
        let exposure: Float
        switch place {
        case .inside: exposure = 0.15
        case .roof, .ladder: exposure = 1
        case .ground: exposure = world.indoors(feet) ? 0 : 0.42
        }
        let wind = exposure * (0.18 + gust * 0.83 + speed * 0.023)
        let railRumble = min(1, speed / 70)
        let bob = sin(step * 2) * gaitStrength * 0.030
        impact *= max(0, 1 - dt * 11)
        let vibration = sin(elapsed * (15 + speed * 0.30)) * (0.004 + railRumble * 0.014)
        let height = feet.y + (isOnLadder ? 1.34 : 1.62)
        cameraHeight += (height - cameraHeight) * min(1, dt * 15)
        eye.position = SCNVector3(feet.x, cameraHeight + bob + vibration - impact, feet.z)
        eye.eulerAngles = SCNVector3(pitch + wind * sin(elapsed * 10) * 0.005, yaw,
                                     wind * sin(elapsed * 7.4) * 0.009)
        hands.isHidden = phoneHost != nil || isOnLadder
        let shake = wind * 0.014 + railRumble * 0.006
        for (index, hand) in [leftHand, rightHand].enumerated() {
            let side: Float = index == 0 ? -1 : 1
            let wave = elapsed * 18 + side * 1.4
            let swing = sin(step + (index == 0 ? 0 : .pi)) * gaitStrength
            hand.position = SCNVector3(side * 0.235 + sin(wave) * shake,
                                      -0.235 + sin(wave * 0.67) * shake + swing * 0.044 + impact * 0.42,
                                      -0.45 + cos(wave) * shake * 0.67 - swing * 0.052)
            hand.eulerAngles.z = side * (0.22 + wind * 0.041) + sin(wave * 0.83) * shake * 2.9
            hand.eulerAngles.x = -0.2 + swing * 0.27
        }
        updateLadderHands()
        beam.light?.intensity = phone.flashlight ? 2_500 : 0
        let field: CGFloat = phone.binoculars ? 34 : 72
        if let camera = eye.camera { camera.fieldOfView += (field - camera.fieldOfView) * CGFloat(min(1, dt * 12)) }
    }

    private var isOnLadder: Bool {
        if case .ladder = place { return true }
        return false
    }

    private func updateLadderHands() {
        guard case let .ladder(train, end) = place, phoneHost == nil else {
            for hand in ladderHands { hand.isHidden = true }
            return
        }
        for (index, hand) in ladderHands.enumerated() {
            let side: Float = (index == 0 ? -1 : 1) * end
            var height = gripHeights[index]
            var lift: Float = 0
            if let reach, reach.hand.rawValue == index {
                let progress = min(1, (elapsed - reach.started) / 0.22)
                height = reach.oldGrip + (reach.newGrip - reach.oldGrip) * progress
                lift = sin(progress * .pi) * 0.21
            }
            hand.isHidden = height - feet.y < 0.16
            hand.position = SCNVector3(train.track + 0.62 + side * 0.20, height,
                                       train.z + end * (RailTrain.halfLength + 0.24 + lift))
            hand.eulerAngles = SCNVector3(-0.28, end > 0 ? 0 : .pi, -side * 0.17)
        }
    }

    private func updateReadouts() {
        let station = Stop.route.min { abs($0.z - feet.z) < abs($1.z - feet.z) } ?? Stop.route[0]
        let atStation = abs(station.z - feet.z) < 70
        let distance = max(0, -feet.z / 1_000)
        let train = place.train ?? trains.first { $0.containsBody(feet, margin: 3.3) }
        let kmh = train?.speedKMH ?? 0
        let onBoard = place.train != nil
        let stationLine = atStation ? station.name : String(format: "%.1f км от Северной бухты", distance)
        let speedLine = onBoard ? String(format: "%@  ·  %.1f км/ч", train?.name ?? "Поезд", kmh) : "Свободное исследование"
        let readout = "  \(stationLine) · v\(release)\n  \(speedLine)"
        if status.text != readout { status.text = readout }
        var instructions: String?
        let ladderControls: Bool
        switch place {
        case .ground:
            ladderControls = nearbyLadder() != nil
            if ladderControls { instructions = "Перехватывай перекладины Л и П по очереди" }
            else if let train, train.doorsOpen { instructions = "Двери открыты · зайди в вагон пешком" }
            else if elapsed < 13 { instructions = "Слева ходьба · справа обзор" }
        case .inside:
            ladderControls = false
            if train?.doorsOpen == true { instructions = "Двери открыты" }
        case let .roof(train):
            ladderControls = train.ladderNear(feet) != nil
            if ladderControls { instructions = "Л или П, чтобы начать спуск" }
        case .ladder:
            ladderControls = true
            instructions = ladderDirection > 0 ? "Л / П по очереди · вниз на стике для спуска"
                : "Л / П по очереди · вверх на стике для подъёма"
        }
        showControl(climb, grip: ladderControls ? .left : nil)
        showControl(descend, grip: .right)
        descend.isHidden = !ladderControls || phoneHost != nil
        if isOnLadder {
            climb.alpha = lastGrip == .left ? 0.47 : 1
            descend.alpha = lastGrip == .right ? 0.47 : 1
        } else {
            climb.alpha = 1
            descend.alpha = 1
        }
        prompt.text = instructions
        prompt.isHidden = instructions == nil || phoneHost != nil
        if phoneHost != nil {
            let force = max(0, 14 + (0.5 + 0.5 * sin(elapsed * 0.62 + feet.z * 0.01)) * 16)
            phone.reading = RidePhoneState.Reading(
                location: stationLine, distance: distance, temperature: -4 - Int(distance * 1.7),
                wind: Int(force), speed: kmh, onBoard: onBoard, service: train?.name,
                trains: trains.map { train in
                    RidePhoneState.Service(name: train.name, limit: Int(train.limit), speed: train.speedKMH,
                                           location: train.isAtPlatform ? train.currentStop.name : "К станции \(train.nextStop.name)",
                                           doorsOpen: train.doorsOpen)
                }
            )
        }
    }

    private func showControl(_ button: UIButton, grip: Hand?) {
        button.isHidden = phoneHost != nil
        let description: String
        switch grip {
        case .left: description = "Левая рука"
        case .right: description = "Правая рука"
        case nil: description = "Прыжок"
        }
        guard button.accessibilityLabel != description else { return }
        button.accessibilityLabel = description
        if let grip {
            button.setImage(nil, for: .normal)
            button.setTitle(grip == .left ? "Л" : "П", for: .normal)
        } else {
            button.setTitle(nil, for: .normal)
            button.setImage(UIImage(systemName: "arrow.up.circle"), for: .normal)
        }
    }
}
