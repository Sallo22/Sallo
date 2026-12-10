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

    private let world = RailWorld()
    private let viewport = SCNView()
    private let eye = SCNNode()
    private let hands = SCNNode()
    private let leftHand = SCNNode()
    private let rightHand = SCNNode()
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
    private var phoneHost: UIHostingController<RidePhone>?
    private var trains: [RailTrain] = []
    private var place = Place.ground
    private var feet = SCNVector3(12.8, 0.65, 27.5)
    private var cameraHeight: Float = 2.27
    private var yaw: Float = 0.30
    private var pitch: Float = 0
    private var verticalSpeed: Float = 0
    private var movement = CGPoint.zero
    private var climbDirection: Float = 0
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
        climb.addTarget(self, action: #selector(startClimb), for: .touchDown)
        descend.addTarget(self, action: #selector(startDescent), for: .touchDown)
        for button in [climb, descend] {
            button.addTarget(self, action: #selector(stopClimb), for: [.touchCancel, .touchUpInside, .touchUpOutside, .touchDragExit])
        }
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
            climbDirection = 0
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

    @objc private func startClimb() {
        if case .ladder = place {
            climbDirection = 1
        } else if case .ground = place, isGrounded {
            if let (train, end) = nearbyLadder() { mount(train, end: end, direction: 1) }
            else {
                verticalSpeed = 4.1
                isGrounded = false
            }
        }
    }

    @objc private func startDescent() {
        if case .ladder = place {
            climbDirection = -1
        } else if case let .roof(train) = place, let end = train.ladderNear(feet) {
            mount(train, end: end, direction: -1)
        }
    }

    @objc private func stopClimb() { climbDirection = 0 }

    private func nearbyLadder() -> (RailTrain, Float)? {
        for train in trains where train.isAtPlatform {
            if let end = train.ladderNear(feet) { return (train, end) }
        }
        return nil
    }

    private func mount(_ train: RailTrain, end: Float, direction: Float) {
        place = .ladder(train, end)
        feet.x = train.track + 0.62
        feet.z = train.z + end * (RailTrain.halfLength + 0.37)
        climbDirection = direction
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
            updateGround(dt)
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
        let bottom = world.floor(at: feet)
        feet.y += climbDirection * dt * 1.49
        if climbDirection > 0 && feet.y >= RailTrain.roof {
            feet.y = RailTrain.roof
            feet.z = train.z + end * (RailTrain.halfLength - 0.32)
            place = .roof(train)
            climbDirection = 0
        } else if climbDirection < 0 && feet.y <= bottom {
            feet.y = bottom
            feet.z += end * 0.28
            place = .ground
            isGrounded = true
            verticalSpeed = 0
            climbDirection = 0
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
        if x != 0 || z != 0 {
            let dx = (x * cos(yaw) + z * sin(yaw)) * walkingSpeed * dt
            let dz = (z * cos(yaw) - x * sin(yaw)) * walkingSpeed * dt
            if dx != 0 { move(to: SCNVector3(feet.x + dx, feet.y, feet.z)) }
            if dz != 0 { move(to: SCNVector3(feet.x, feet.y, feet.z + dz)) }
            step += dt * min(1, hypotf(x, z)) * 11.5
        }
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
                isGrounded = false
                verticalSpeed = 0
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

    private func updateGround(_ dt: Float) {
        guard case .ground = place else { return }
        if let train = trains.first(where: { $0.speed > 0.25 && $0.containsBody(feet, margin: 0.03) }), feet.y < RailTrain.roof - 0.10 {
            let side: Float = feet.x >= train.track ? 1 : -1
            feet.x = train.track + side * (RailTrain.halfWidth + 0.37)
        }
        let floor = world.floor(at: feet)
        if isGrounded {
            if feet.y - floor > 0.11 { isGrounded = false }
            else { feet.y = floor }
            return
        }
        let previous = feet.y
        verticalSpeed -= 9.81 * dt
        feet.y += verticalSpeed * dt
        if verticalSpeed <= 0, previous >= RailTrain.roof,
           let train = trains.first(where: { $0.containsBody(feet) }), feet.y <= RailTrain.roof {
            place = .roof(train)
            feet.y = RailTrain.roof
            verticalSpeed = 0
            isGrounded = true
        } else if feet.y <= floor, verticalSpeed <= 0 {
            feet.y = floor
            verticalSpeed = 0
            isGrounded = true
        }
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
        let stride = hypotf(Float(movement.x), Float(movement.y))
        let bob = sin(step) * stride * 0.026
        let vibration = sin(elapsed * (15 + speed * 0.30)) * (0.004 + railRumble * 0.014)
        let height = feet.y + 1.62
        cameraHeight += (height - cameraHeight) * min(1, dt * 15)
        eye.position = SCNVector3(feet.x, cameraHeight + bob + vibration, feet.z)
        eye.eulerAngles = SCNVector3(pitch + wind * sin(elapsed * 10) * 0.005, yaw,
                                     wind * sin(elapsed * 7.4) * 0.009)
        let ladderMotion: Float
        if case .ladder = place { ladderMotion = climbDirection == 0 ? 0.38 : 0.56 + 0.2 * sin(elapsed * 10) }
        else { ladderMotion = 0 }
        hands.isHidden = phoneHost != nil
        let shake = wind * 0.014 + railRumble * 0.006
        for (index, hand) in [leftHand, rightHand].enumerated() {
            let side: Float = index == 0 ? -1 : 1
            let wave = elapsed * 18 + side * 1.4
            hand.position = SCNVector3(side * (0.235 - ladderMotion * 0.069) + sin(wave) * shake,
                                      -0.235 + ladderMotion * 0.25 + sin(wave * 0.67) * shake + bob * side,
                                      -0.45 - ladderMotion * 0.12 + cos(wave) * shake * 0.67)
            hand.eulerAngles.z = side * (0.22 + wind * 0.041) + sin(wave * 0.83) * shake * 2.9
        }
        beam.light?.intensity = phone.flashlight ? 2_500 : 0
        let field: CGFloat = phone.binoculars ? 34 : 72
        if let camera = eye.camera { camera.fieldOfView += (field - camera.fieldOfView) * CGFloat(min(1, dt * 12)) }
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
        let readout = "  \(stationLine)\n  \(speedLine)"
        if status.text != readout { status.text = readout }
        var instructions: String?
        var ascent: String?
        var descent: String?
        switch place {
        case .ground:
            if nearbyLadder() != nil {
                instructions = "Удерживай ↑, чтобы подняться"
                ascent = "arrow.up"
            } else {
                if let train, train.doorsOpen { instructions = "Двери открыты · зайди в вагон пешком" }
                else if elapsed < 13 { instructions = "Слева ходьба · справа обзор" }
                ascent = "arrow.up.circle"
            }
        case .inside:
            if train?.doorsOpen == true { instructions = "Двери открыты" }
        case let .roof(train):
            if train.ladderNear(feet) != nil {
                instructions = "Удерживай ↓, чтобы спуститься"
                descent = "arrow.down"
            }
        case .ladder:
            instructions = "Отпусти кнопку, чтобы остановиться"
            ascent = "arrow.up"
            descent = "arrow.down"
        }
        showControl(climb, icon: ascent, description: ascent == "arrow.up" ? "Подняться" : "Прыжок")
        showControl(descend, icon: descent, description: "Спуститься")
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

    private func showControl(_ button: UIButton, icon: String?, description: String) {
        button.isHidden = icon == nil || phoneHost != nil
        guard button.accessibilityLabel != description, let icon else { return }
        button.setImage(UIImage(systemName: icon), for: .normal)
        button.accessibilityLabel = description
    }
}
