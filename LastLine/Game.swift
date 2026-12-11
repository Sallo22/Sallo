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
    private enum Stance: CaseIterable {
        case standing, crouching, prone
        var height: Float { self == .standing ? 1.62 : self == .crouching ? 1.06 : 0.53 }
        var speed: Float { self == .standing ? 1 : self == .crouching ? 0.65 : 0.33 }
        var title: String { self == .standing ? "Стоя" : self == .crouching ? "Пригнувшись" : "Лёжа" }
    }

    private enum Interaction {
        case ladder(RailTrain, Float, Float), letGo, roofRail, driver(RailTrain), door(RailTrain), service(RailTrain)
        case fare(StationLife), inspector(StationLife), attendant, pickup(StationLife, PocketItem.Tool)
        case destination(StationDetails.Point), traveler(RailPerson.Traveler), seat(RailTrain, SCNVector3), stand
        case cabDoor(RailTrain, Float), amenity(RailTrain.Amenity, RailTrain)
        case detentionReply, token, signalPickup, charges

        var title: String {
            switch self {
            case .ladder(_, _, let direction): direction > 0 ? "Взяться за лестницу" : "Спуститься по лестнице"
            case .letGo: "Отпустить"
            case .roofRail: "Поручень"
            case .driver: "Пульт машиниста"
            case .door: "Дверь"
            case .service: "О составе"
            case .fare: "Приложить карту"
            case .inspector: "Контролёр"
            case .attendant: "Поговорить"
            case .pickup(_, let item): "Взять: \(item.name)"
            case let .destination(point): point.action
            case let .traveler(profile): "Поговорить · \(profile.name)"
            case .seat: "Сесть у окна"
            case .stand: "Встать"
            case .cabDoor: "Ломом открыть кабину"
            case let .amenity(item, _): item.rawValue
            case .detentionReply: "Позвать дежурного"
            case .token: "Поднять жетон"
            case .signalPickup: "Взять сигнальный пистолет"
            case .charges: "Взять заряды"
            }
        }
    }

    private struct Reach {
        let hand: Hand
        let started: Float
        let from: Float
        let to: Float
        let oldGrip: Float
        let newGrip: Float
    }

    private let diagnostic = ProcessInfo.processInfo.arguments.contains("--verify-rail09")
    private var diagnosticSamples: [FrameSample] = []
    private var diagnosticFrames = 0
    private let diagnosticLaunch = CACurrentMediaTime()
    private var diagnosticFirstRender: CFTimeInterval?
    private lazy var world = RailWorld()
    private lazy var playerBody = PlayerBody(parent: world.scene.rootNode)
    private lazy var patrol = StationPatrol(parent: world.scene.rootNode)
    private lazy var signalEffects = SignalEffects(parent: world.scene.rootNode)
    private var escortSeated = false
    private var lastSignal: Float = -10
    private let signalButton = UIButton(type: .system)
    private let sight = UIImageView(image: UIImage(systemName: "plus"))
    private let custodyStatus = UILabel()
    private var cuffs: [SCNNode] = []
    private let viewport = SCNView()
    private var sceneReady = false
    private weak var loadingCover: UIView?
    private var frameMonitor: SceneFrameMonitor?
    private var graphics = SceneQuality(rawValue: UserDefaults.standard.string(forKey: "lastLineGraphics") ?? "") ?? .automatic
    private var renderScale: CGFloat = 1.0
    private var renderRate = 60
    private var thermalClamp = false
    private var nextSample: CFTimeInterval = 0
    private var quietSamples = 0
    private var cooldown: CFTimeInterval = 0
    private var nextWorldUpdate: Float = 0
    private var nextTrainModel: Float = 0
    private let eye = SCNNode()
    private let hands = SCNNode()
    private let leftHand = SCNNode()
    private let rightHand = SCNNode()
    private var ladderHands: [SCNNode] = []
    private var elbows: [SCNNode] = []
    private var wrists: [SCNNode] = []
    private let handPhone = SCNNode()
    private let heldItem = SCNNode()
    private let aim = UIImageView(image: UIImage(systemName: "hand.tap.fill"))
    private let interact = UIButton(type: .system)
    private let bagButton = UIButton(type: .system)
    private let quickButton = UIButton(type: .system)
    private let menuButton = UIButton(type: .system)
    private let traction = UIButton(type: .system)
    private let coast = UIButton(type: .system)
    private let rungTarget = SCNNode()
    private var seated: RailTrain?
    private var visitedVistas: Set<RideVista> = []
    private let brake = UIButton(type: .system)
    private let contest = UIProgressView(progressViewStyle: .default)
    private let audio = RailAudio()
    private var stations: [StationLife] = []
    private var stance = Stance.standing
    private var roofGrip = false
    private var risk: Float = 0
    private var highFall = false
    private var recovery: Float?
    private var toastUntil: Float = 0
    private var arrivalCheck: Float = 0
    private var footstepAt: Float = 0
    private var warmthUntil: Float = 0
    private var phoneMotion: Float = 0
    private var cameraPreviewReady = false
    private var panel: RidePanelKind?
    private var currentDriver: RailTrain?
    private var resistance = 0
    private var resistantTrain: RailTrain?
    private weak var lastWarning: RailTrain?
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
    private var phoneHost: UIHostingController<RidePanel>?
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
    private var gripHeights: [Float] = [0.55, 0.89]
    private var lastGrip: Hand?
    private var reach: Reach?
    private var climbUp = true
    private var ladderSide: Float = 1
    private var elapsed: Float = 0
    private var lastTime: CFTimeInterval = 0
    private var nextReadout: Float = 0
    private var step: Float = 0
    private var isGrounded = true
    private var timer: CADisplayLink?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = railColor(0x263945)
        showSceneLoading()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 45_000_000)
            self?.prepareSession()
        }
    }

    private func prepareSession() {
        configureCamera()
        configureControls()
        phone.select = { [weak self] item in self?.equip(item) }
        phone.takePhoto = { [weak self] in self?.photo() }
        phone.share = { [weak self] image in self?.sharePhoto(image) }
        phone.close = { [weak self] in self?.closePanel() }
        phone.restart = { [weak self] in self?.closePanel(); self?.startSession() }
        phone.quality = graphics
        let defaults = UserDefaults.standard
        phone.volume = defaults.object(forKey: "lastLineVolume") as? Double ?? 0.8
        phone.sensitivity = defaults.object(forKey: "lastLineSensitivity") as? Double ?? 1
        audio.volume = Float(phone.volume)
        phone.changeQuality = { [weak self] quality in
            guard let self else { return }
            self.graphics = quality
            defaults.set(quality.rawValue, forKey: "lastLineGraphics")
            self.applyQuality()
        }
        phone.changeVolume = { [weak self] volume in
            self?.audio.volume = Float(volume)
            defaults.set(volume, forKey: "lastLineVolume")
        }
        phone.changeSensitivity = { value in defaults.set(value, forKey: "lastLineSensitivity") }
        startSession()
        if let loadingCover { view.bringSubviewToFront(loadingCover) }
        view.setNeedsLayout()
        sceneReady = true
    }

    private func showSceneLoading() {
        let cover = UIView(frame: view.bounds)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.backgroundColor = railColor(0x263945)
        cover.isUserInteractionEnabled = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = railColor(0xE2ECF3)
        spinner.startAnimating()
        let label = UILabel()
        label.text = "Загрузка станции"
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.textColor = railColor(0xE2ECF3)
        let status = UIStackView(arrangedSubviews: [spinner, label])
        status.alignment = .center
        status.spacing = 12
        status.translatesAutoresizingMaskIntoConstraints = false
        cover.addSubview(status)
        NSLayoutConstraint.activate([
            status.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            status.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
        ])
        view.addSubview(cover)
        loadingCover = cover
        let listener = SceneFrameMonitor { [weak self, weak cover] in
            let renderedAt = CACurrentMediaTime()
            DispatchQueue.main.async {
                self?.diagnosticFirstRender = renderedAt
                guard let cover else { return }
                UIView.animate(withDuration: 0.20, animations: { cover.alpha = 0 }) { _ in
                    cover.removeFromSuperview()
                }
            }
        }
        frameMonitor = listener
        viewport.delegate = listener
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak cover] in cover?.removeFromSuperview() }
    }

    private func startSession() {
        for train in trains { train.removeFromScene() }
        for station in stations { station.root.removeFromParentNode() }
        world.clearFootprints()
        patrol.reset()
        signalEffects.reset()
        escortSeated = false
        lastSignal = -10
        let root = world.scene.rootNode
        let seed = Int.random(in: 1...900_000)
        stations = Stop.route.enumerated().map { index, stop in
            StationLife(stop: stop, port: index == 1, seed: seed, parent: root)
        }
        trains = [
            RailTrain(name: "Полюс", limit: 80, track: 7, tint: 0xA45B42, calls: [0, 1], initial: 0, dwell: 36, parent: root),
            RailTrain(name: "Прилив", limit: 160, track: 0, tint: 0x4F7987, calls: [0, 1], initial: 1, dwell: 22, parent: root),
            RailTrain(name: "Стриж", limit: 250, track: -7, tint: 0x596D9A, calls: [0, 1], initial: 0, dwell: 68, parent: root),
            RailTrain(name: "Рубеж", limit: 115, track: -20, tint: 0x927748, calls: [0, 1], initial: 0, dwell: 53, parent: root),
            RailTrain(name: "Северный", limit: 210, track: -27, tint: 0x3E6A62, calls: [0, 1], initial: 1, dwell: 41, parent: root),
        ]
        place = .ground
        feet = stations[0].spawn
        cameraHeight = feet.y + 1.62
        yaw = .pi / 2
        pitch = 0
        isGrounded = true
        movement = .zero
        walkingVelocity = .zero
        currentDriver = nil
        seated = nil
        visitedVistas.removeAll()
        phone.discoveries.removeAll()
        resistantTrain = nil
        roofGrip = false
        risk = 0
        highFall = false
        recovery = nil
        fallDrift = 0
        lastGrip = nil
        reach = nil
        stance = .standing
        elapsed = 0
        footstepAt = 0
        step = 0
        nextReadout = 0
        arrivalCheck = 12
        nextSample = CACurrentMediaTime() + 1.8
        nextWorldUpdate = 0
        nextTrainModel = 0
        quietSamples = 0
        cooldown = 0
        warmthUntil = 0
        cameraPreviewReady = false
        phone.wallet = 120
        phone.app = nil
        phone.equipped = nil
        phone.ticket = "Следующая оплата у турникета"
        phone.cartridges = 0
        phone.photos = []
        phone.preview = nil
        let starting: PocketItem.Tool = [.lantern, .binocular, .monocular][seed % 3]
        phone.items = [PocketItem(tool: starting), PocketItem(tool: seed.isMultiple(of: 2) ? .gloves : .tea), PocketItem(tool: .crowbar)]
        phone.quick = starting
        heldItem.childNodes.forEach { $0.removeFromParentNode() }
        phone.announcement = "Северная бухта · посадка на Полюс"
        message("Северная бухта · поезд у платформы", duration: 4)
        updateReadouts()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 10, dy: 8)
        viewport.frame = view.bounds
        lookArea.frame = view.bounds
        status.frame = CGRect(x: safe.minX, y: safe.minY, width: min(350, safe.width / 2 - 105), height: 45)
        custodyStatus.frame = CGRect(x: safe.midX - 94, y: safe.minY, width: 188, height: 36)
        prompt.frame = CGRect(x: safe.midX - min(safe.width - 280, 348) / 2, y: safe.maxY - 38,
                              width: min(safe.width - 280, 348), height: 34)
        thumbPad.frame = CGRect(x: safe.minX + 6, y: safe.maxY - 106, width: 98, height: 98)
        thumb.center = CGPoint(x: 49 + movement.x * 26, y: 49 + movement.y * 26)
        climb.frame = CGRect(x: safe.maxX - 51, y: safe.maxY - 60, width: 51, height: 48)
        descend.frame = CGRect(x: safe.maxX - 128, y: safe.maxY - 60, width: 70, height: 48)
        phoneButton.frame = CGRect(x: safe.maxX - 46, y: safe.minY, width: 46, height: 45)
        bagButton.frame = CGRect(x: safe.maxX - 98, y: safe.minY, width: 46, height: 45)
        menuButton.frame = CGRect(x: safe.maxX - 150, y: safe.minY, width: 46, height: 45)
        quickButton.frame = CGRect(x: safe.minX + 115, y: safe.maxY - 60, width: 46, height: 48)
        interact.frame = CGRect(x: safe.maxX - 176, y: safe.maxY - 116, width: 176, height: 49)
        traction.frame = CGRect(x: safe.maxX - 62, y: safe.maxY - 167, width: 62, height: 44)
        brake.frame = CGRect(x: safe.maxX - 202, y: safe.maxY - 167, width: 66, height: 44)
        coast.frame = CGRect(x: safe.maxX - 132, y: safe.maxY - 167, width: 65, height: 44)
        signalButton.frame = CGRect(x: safe.maxX - 182, y: safe.maxY - 60, width: 47, height: 48)
        sight.frame = CGRect(x: view.bounds.midX - 7, y: view.bounds.midY - 7, width: 14, height: 14)
        contest.frame = CGRect(x: safe.midX - 73, y: safe.midY + 30, width: 146, height: 6)
        if let phoneHost {
            let width = min(safe.width - 12, panel == .phone ? 280 : 376)
            phoneHost.view.frame = CGRect(x: safe.midX - width / 2, y: safe.minY, width: width, height: safe.height)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        lastTime = 0
        timer?.invalidate()
        let display = CADisplayLink(target: self, selector: #selector(frame(_:)))
        let rate = Float(renderRate)
        display.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        display.add(to: .main, forMode: .common)
        timer = display
        audio.start()
        if diagnostic {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                await self.verifyRail09()
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
        timer = nil
        audio.suspend()
    }

    private func configureCamera() {
        viewport.scene = world.scene
        applyQuality()
        viewport.isPlaying = true
        viewport.rendersContinuously = true
        viewport.backgroundColor = railColor(0x9FB3C2)
        view.addSubview(viewport)
        eye.camera = SCNCamera()
        eye.camera?.fieldOfView = 72
        eye.camera?.zNear = 0.024
        eye.camera?.zFar = graphics == .fast ? 283 : 365
        eye.position = SCNVector3(feet.x, cameraHeight, feet.z)
        eye.eulerAngles.y = yaw
        world.scene.rootNode.addChildNode(eye)
        viewport.pointOfView = eye
        eye.addChildNode(hands)
        let sleeve = RailSurface.fabric.material(tint: 0x576971, repeatU: 1.4, repeatV: 1.3)
        let mitten = railMaterial(0x88705B, rough: 0.78)
        let cuff = railMaterial(0x192A34)
        for (index, arm) in [leftHand, rightHand].enumerated() {
            let side: Float = index == 0 ? -1 : 1
            arm.eulerAngles = SCNVector3(-0.2, -side * 0.26, side * 0.22)
            let upper = SCNNode(geometry: shapedMesh(rings: [
                (-0.145, 0.060, 0.055, 0), (-0.05, 0.055, 0.051, 0), (0.03, 0.052, 0.045, 0),
                (0.145, 0.056, 0.048, 0),
            ], sides: 16, material: sleeve))
            upper.position = SCNVector3(0, -0.028, 0.142)
            upper.eulerAngles.x = .pi / 2
            arm.addChildNode(upper)
            let elbow = SCNNode()
            elbow.name = "player-elbow"
            elbow.position = SCNVector3(0, -0.026, 0.042)
            arm.addChildNode(elbow)
            let forearm = SCNNode(geometry: shapedMesh(rings: [
                (-0.075, 0.039, 0.037, 0), (-0.02, 0.045, 0.041, 0), (0.043, 0.050, 0.043, 0),
                (0.096, 0.048, 0.045, 0),
            ], sides: 16, material: sleeve))
            forearm.position = SCNVector3(0, 0.009, -0.051)
            forearm.eulerAngles.x = .pi / 2
            elbow.addChildNode(forearm)
            railBox(elbow, SCNVector3(0, 0.01, -0.107), SCNVector3(0.088, 0.075, 0.033), cuff, bevel: 0.011)
            let wrist = SCNNode()
            wrist.name = "player-wrist"
            wrist.position.z = -0.125
            elbow.addChildNode(wrist)
            let stitching = railMaterial(0x758790)
            railBox(elbow, SCNVector3(0, 0.047, -0.104), SCNVector3(0.073, 0.006, 0.014), stitching, bevel: 0.002)
            makePlayerGlove(wrist, side: side, material: mitten)
            elbows.append(elbow)
            wrists.append(wrist)
            let steel = railMaterial(0x99A9AD, metal: 0.74, rough: 0.28)
            let cuffRing = SCNTorus(ringRadius: 0.033, pipeRadius: 0.0065)
            cuffRing.materials = [steel]
            let bracelet = SCNNode(geometry: cuffRing)
            bracelet.eulerAngles.x = .pi / 2
            bracelet.isHidden = true
            bracelet.position.z = 0.003
            wrist.addChildNode(bracelet)
            cuffs.append(bracelet)
            hands.addChildNode(arm)
            let grip = arm.clone()
            grip.isHidden = true
            world.scene.rootNode.addChildNode(grip)
            ladderHands.append(grip)
        }
        eye.addChildNode(handPhone)
        handPhone.isHidden = true
        let caseMaterial = railMaterial(0x17242B, metal: 0.39, rough: 0.45)
        let screen = railMaterial(0xC6C7BB, metal: 0.01, rough: 0.23, light: 0x6C6C61)
        railBox(handPhone, SCNVector3(0, 0, 0), SCNVector3(0.108, 0.198, 0.015), caseMaterial, bevel: 0.011)
        railBox(handPhone, SCNVector3(0, 0.002, 0.008), SCNVector3(0.094, 0.176, 0.004), screen, bevel: 0.006)
        railBox(handPhone, SCNVector3(0, 0.076, 0.011), SCNVector3(0.027, 0.008, 0.002), cuff, bevel: 0.003)
        eye.addChildNode(heldItem)
        let marker = SCNSphere(radius: 0.045)
        marker.segmentCount = 10
        let markerMaterial = SCNMaterial()
        markerMaterial.lightingModel = .constant
        markerMaterial.diffuse.contents = railColor(0xF5C974)
        marker.materials = [markerMaterial]
        rungTarget.geometry = marker
        rungTarget.categoryBitMask = RailTrain.ladderMask | 1
        rungTarget.isHidden = true
        world.scene.rootNode.addChildNode(rungTarget)
        heldItem.position = SCNVector3(0.26, -0.22, -0.49)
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
        lookArea.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapReach(_:))))
        view.addSubview(lookArea)
        aim.tintColor = railColor(0xF5D17A)
        aim.isHidden = true
        aim.isUserInteractionEnabled = false
        aim.bounds.size = CGSize(width: 29, height: 29)
        view.addSubview(aim)
        thumbPad.backgroundColor = railColor(0x181D1E).withAlphaComponent(0.58)
        thumbPad.layer.cornerRadius = 49
        thumbPad.layer.borderWidth = 1
        thumbPad.layer.borderColor = railColor(0xEEE9DC).withAlphaComponent(0.53).cgColor
        thumbPad.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(walk(_:))))
        view.addSubview(thumbPad)
        thumb.frame = CGRect(x: 0, y: 0, width: 39, height: 39)
        thumb.layer.cornerRadius = 19.5
        thumb.backgroundColor = railColor(0xECE4D1).withAlphaComponent(0.68)
        thumb.isUserInteractionEnabled = false
        thumbPad.addSubview(thumb)
        thumbPad.accessibilityLabel = "Движение"
        lookArea.accessibilityLabel = "Обзор"
        for label in [status, prompt, custodyStatus] {
            label.layer.cornerRadius = 5
            label.clipsToBounds = true
            label.backgroundColor = railColor(0x1E2322).withAlphaComponent(0.87)
            label.textColor = railColor(0xF4EEE0)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.70
            view.addSubview(label)
        }
        status.font = .systemFont(ofSize: 14, weight: .medium)
        custodyStatus.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        custodyStatus.textAlignment = .center
        custodyStatus.isHidden = true
        status.numberOfLines = 2
        prompt.font = .systemFont(ofSize: 13, weight: .semibold)
        prompt.textAlignment = .center
        for button in [climb, descend, phoneButton, interact, bagButton, menuButton, quickButton, traction, coast, brake, signalButton] {
            button.tintColor = railColor(0xF4EEE0)
            button.setTitleColor(railColor(0xF4EEE0), for: .normal)
            button.backgroundColor = railColor(0x232827).withAlphaComponent(0.92)
            button.layer.cornerRadius = 7
            button.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.75
            view.addSubview(button)
        }
        interact.backgroundColor = railColor(0xEBE1C9)
        interact.setTitleColor(railColor(0x252A26), for: .normal)
        signalButton.setImage(UIImage(systemName: "sparkle"), for: .normal)
        signalButton.accessibilityLabel = "Использовать сигнальный заряд"
        signalButton.addTarget(self, action: #selector(useSignal), for: .touchUpInside)
        sight.tintColor = railColor(0xF4EEE0)
        sight.isUserInteractionEnabled = false
        sight.isHidden = true
        view.addSubview(sight)
        contest.progressTintColor = railColor(0xE2B969)
        contest.isHidden = true
        view.addSubview(contest)
        climb.setImage(UIImage(systemName: "arrow.up"), for: .normal)
        climb.accessibilityLabel = "Прыжок"
        climb.addTarget(self, action: #selector(jumpButton), for: .touchDown)
        descend.addTarget(self, action: #selector(changeStance), for: .touchUpInside)
        interact.addTarget(self, action: #selector(interactNow), for: .touchUpInside)
        phoneButton.setImage(UIImage(systemName: "iphone"), for: .normal)
        phoneButton.accessibilityLabel = "Телефон"
        phoneButton.addTarget(self, action: #selector(togglePhone), for: .touchUpInside)
        bagButton.setImage(UIImage(systemName: "backpack"), for: .normal)
        bagButton.accessibilityLabel = "Рюкзак"
        bagButton.addTarget(self, action: #selector(toggleBag), for: .touchUpInside)
        menuButton.setImage(UIImage(systemName: "gearshape"), for: .normal)
        menuButton.accessibilityLabel = "Настройки"
        menuButton.addTarget(self, action: #selector(showMenu), for: .touchUpInside)
        quickButton.addTarget(self, action: #selector(activateQuick), for: .touchUpInside)
        traction.setTitle("Тяга +", for: .normal)
        brake.setTitle("Тормоз", for: .normal)
        coast.setTitle("Накат", for: .normal)
        coast.addTarget(self, action: #selector(coastNow), for: .touchUpInside)
        traction.addTarget(self, action: #selector(increasePower), for: .touchUpInside)
        brake.addTarget(self, action: #selector(applyBrake), for: .touchUpInside)
    }

    @objc private func togglePhone() { openPanel(.phone) }
    @objc private func toggleBag() { openPanel(.bag) }
    @objc private func showMenu() { openPanel(.settings) }

    private func openPanel(_ kind: RidePanelKind) {
        guard kind == .settings || !patrol.rightsRestricted else { return }
        if panel == kind { closePanel(); return }
        movement = .zero
        walkingVelocity = .zero
        panel = kind
        if kind == .phone { cameraPreviewReady = false }
        let content = RidePanel(state: phone, kind: kind, version: release)
        if let host = phoneHost {
            host.rootView = content
            host.view.layer.cornerRadius = kind == .phone ? 16 : 9
            view.setNeedsLayout()
            view.layoutIfNeeded()
            refreshPanelControls()
            updateReadouts()
            return
        }
        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .clear
        host.view.layer.cornerRadius = kind == .phone ? 16 : 9
        host.view.clipsToBounds = true
        addChild(host)
        view.insertSubview(host.view, belowSubview: phoneButton)
        host.didMove(toParent: self)
        phoneHost = host
        view.setNeedsLayout()
        view.layoutIfNeeded()
        host.view.alpha = 0
        host.view.transform = panelRest(kind)
        UIView.animate(withDuration: 0.34, delay: kind == .phone ? 0.09 : 0,
                       options: [.curveEaseOut, .beginFromCurrentState]) {
            host.view.alpha = 1
            host.view.transform = .identity
        }
        refreshPanelControls()
        updateReadouts()
    }

    private func closePanel() {
        guard let host = phoneHost, let kind = panel else { return }
        phoneHost = nil
        panel = nil
        host.willMove(toParent: nil)
        host.view.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.23, animations: {
            host.view.transform = self.panelRest(kind)
            host.view.alpha = 0
        }, completion: { _ in
            host.view.removeFromSuperview()
            host.removeFromParent()
        })
        refreshPanelControls()
        updateReadouts()
    }

    private func panelRest(_ kind: RidePanelKind) -> CGAffineTransform {
        switch kind {
        case .phone: CGAffineTransform(translationX: 34, y: 165).rotated(by: 0.14).scaledBy(x: 0.76, y: 0.76)
        case .bag: CGAffineTransform(translationX: 0, y: 75)
        case .settings: CGAffineTransform(scaleX: 0.97, y: 0.97)
        }
    }

    private func refreshPanelControls() {
        phoneButton.setImage(UIImage(systemName: panel == .phone ? "xmark" : "iphone"), for: .normal)
        bagButton.setImage(UIImage(systemName: panel == .bag ? "xmark" : "backpack"), for: .normal)
        menuButton.setImage(UIImage(systemName: panel == .settings ? "xmark" : "gearshape"), for: .normal)
    }

    private func snapshot() -> UIImage {
        let before = hands.isHidden, beforePhone = handPhone.isHidden, beforeGear = heldItem.isHidden
        let beforeBody = playerBody.root.isHidden
        hands.isHidden = true
        handPhone.isHidden = true
        heldItem.isHidden = true
        playerBody.root.isHidden = true
        let picture = viewport.snapshot()
        hands.isHidden = before
        handPhone.isHidden = beforePhone
        heldItem.isHidden = beforeGear
        playerBody.root.isHidden = beforeBody
        return picture
    }

    private func photo() {
        let picture = snapshot()
        phone.preview = picture
        let vista = place.train == nil ? nil : RideVista.near(feet.z)
        phone.photos.insert(RidePhoneState.Photo(image: picture, title: vista?.rawValue), at: 0)
        if let vista { addDiscovery(vista.rawValue) }
        if phone.photos.count > 16 { phone.photos.removeLast() }
        let flash = UIView(frame: view.bounds)
        flash.backgroundColor = UIColor.white.withAlphaComponent(0.22)
        flash.isUserInteractionEnabled = false
        view.addSubview(flash)
        UIView.animate(withDuration: 0.19, animations: { flash.alpha = 0 }, completion: { _ in flash.removeFromSuperview() })
        audio.chime()
    }

    private func sharePhoto(_ picture: UIImage) {
        let share = UIActivityViewController(activityItems: [picture], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = phoneButton
        present(share, animated: true)
    }

    private func equip(_ item: PocketItem.Tool) {
        guard !patrol.rightsRestricted, phone.items.contains(where: { $0.tool == item }), item != .keepsake else { return }
        if item == .tea || item == .warmer {
            warmthUntil = elapsed + (item == .tea ? 80 : 132)
            if item == .warmer {
                phone.items.removeAll { $0.tool == item }
                if phone.quick == item { phone.quick = nil }
            }
            closePanel()
            message("Руки согрелись", duration: 2)
            return
        }
        phone.equipped = phone.equipped == item ? nil : item
        updateHeldItem()
        closePanel()
        message(phone.equipped == nil ? "Предмет убран" : item.name, duration: 2)
    }

    private func updateHeldItem() {
        heldItem.childNodes.forEach { $0.removeFromParentNode() }
        guard let item = phone.equipped else { return }
        let shell = railMaterial(0x293941, metal: 0.36, rough: 0.57)
        let steel = RailSurface.saltSteel.material(tint: 0xB1BAC0, shiny: true)
        switch item {
        case .crowbar:
            let paint = railMaterial(0x9E5544, metal: 0.18)
            let shaft = railBox(heldItem, SCNVector3(0, 0.069, -0.033), SCNVector3(0.029, 0.27, 0.026), steel, bevel: 0.009)
            shaft.eulerAngles.z = -0.25
            railBox(shaft, SCNVector3(0, -0.059, 0), SCNVector3(0.034, 0.12, 0.031), paint, bevel: 0.01)
            let end = railBox(shaft, SCNVector3(-0.027, 0.137, 0), SCNVector3(0.070, 0.024, 0.029), steel, bevel: 0.009)
            end.eulerAngles.z = -0.21
        case .signal:
            let body = railMaterial(0xAA5630, rough: 0.65)
            railBox(heldItem, SCNVector3(0, 0.045, -0.026), SCNVector3(0.060, 0.080, 0.18), body, bevel: 0.024)
            railBox(heldItem, SCNVector3(0, -0.041, 0.027), SCNVector3(0.055, 0.15, 0.069), shell, bevel: 0.024)
            railBox(heldItem, SCNVector3(0, 0.048, -0.125), SCNVector3(0.053, 0.060, 0.036), steel, bevel: 0.02)
        case .lantern:
            railBox(heldItem, SCNVector3Zero, SCNVector3(0.077, 0.081, 0.162), shell, bevel: 0.029)
            railBox(heldItem, SCNVector3(0, 0, -0.083), SCNVector3(0.075, 0.074, 0.025), railMaterial(0xE4D9A2, light: 0xC2AA72), bevel: 0.022)
        case .binocular, .monocular:
            let rim = railMaterial(0x72838D, metal: 0.5)
            let optics = railMaterial(0x426A7C, metal: 0.25, rough: 0.17)
            let barrels: [Float] = item == .binocular ? [-0.059, 0.059] : [0]
            for x in barrels {
                let caseNode = railBox(heldItem, SCNVector3(x, 0, 0), SCNVector3(0.083, 0.079, 0.17), shell, bevel: 0.035)
                railBox(caseNode, SCNVector3(0, 0, -0.085), SCNVector3(0.07, 0.066, 0.024), rim, bevel: 0.024)
                railBox(caseNode, SCNVector3(0, 0, -0.098), SCNVector3(0.056, 0.055, 0.005), optics, bevel: 0.014)
            }
        case .gloves, .tea, .warmer, .keepsake: break
        }
    }

    @objc private func activateQuick() { if let item = phone.quick { equip(item) } }

    private func applyQuality() {
        setRenderScale(graphics.initialScale)
        setFrameRate(graphics == .detailed ? 30 : 60)
        eye.camera?.zFar = graphics == .fast ? 283 : 365
        world.setDetail(graphics)
        let now = CACurrentMediaTime()
        nextSample = now + 1.8
        cooldown = now + 1.8
        quietSamples = 0
        thermalClamp = false
    }

    private func setFrameRate(_ frames: Int) {
        let effective = min(frames, max(30, view.window?.screen.maximumFramesPerSecond ?? 60))
        renderRate = effective
        viewport.preferredFramesPerSecond = effective
        let rate = Float(effective)
        timer?.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
    }

    private func setRenderScale(_ scale: CGFloat) {
        renderScale = min(traitCollection.displayScale, scale)
        viewport.contentScaleFactor = renderScale
        viewport.antialiasingMode = graphics == .detailed && renderScale >= 1.25 ? .multisampling2X : .none
    }

    private func adaptFrameBudget() {
        let now = CACurrentMediaTime()
        guard now >= nextSample else { return }
        nextSample = now + 1.75
        guard let sample = frameMonitor?.sample() else { return }
        if diagnostic { diagnosticSamples.append(sample) }
        let temperature = ProcessInfo.processInfo.thermalState
        if temperature == .critical || temperature == .serious {
            if !thermalClamp {
                thermalClamp = true
                setRenderScale(min(renderScale, 0.84))
                world.adjustSnow(density: 0.47)
                setFrameRate(30)
            }
            cooldown = now + 9
            return
        }
        if thermalClamp {
            thermalClamp = false
            applyQuality()
            return
        }
        guard graphics != .fast, now >= cooldown else { return }
        let detailed = graphics == .detailed
        let floor: CGFloat = detailed ? 1.00 : 0.79
        let ceiling = min(traitCollection.displayScale, detailed ? graphics.initialScale : 1.13)
        let weak = renderRate == 60 ? sample.fps < 47 : sample.fps < 27
        if weak || sample.slowFrames >= 4 {
            let target = max(floor, renderScale - (detailed ? 0.16 : 0.12))
            if target < renderScale {
                setRenderScale(target)
                if !detailed { world.adjustSnow(density: target < 0.94 ? 0.46 : 0.60) }
            } else if renderRate == 60 {
                setFrameRate(30)
            }
            cooldown = now + (detailed ? 2.8 : 4.1)
            quietSamples = 0
        } else if sample.fps >= Double(renderRate) * 0.965 && sample.slowFrames == 0,
                  movement == .zero && (place.train?.speed ?? 0) < 0.1 {
            quietSamples += 1
            if quietSamples >= 7 && renderScale < ceiling {
                setRenderScale(min(ceiling, renderScale + 0.08))
                quietSamples = 0
                cooldown = now + 6
            }
        } else { quietSamples = 0 }
    }

    @objc private func walk(_ gesture: UIPanGestureRecognizer) {
        guard phoneHost == nil, !patrol.constrained else { return }
        let delta = gesture.translation(in: thumbPad)
        let norm = max(31, hypot(delta.x, delta.y))
        movement = gesture.state == .changed ? CGPoint(x: delta.x / norm, y: delta.y / norm) : .zero
        thumb.center = CGPoint(x: 49 + movement.x * 26, y: 49 + movement.y * 26)
    }

    @objc private func turn(_ gesture: UIPanGestureRecognizer) {
        guard phoneHost == nil, recovery == nil, !patrol.constrained else { return }
        if isOnLadder {
            let point = gesture.location(in: viewport)
            aim.center = point
            aim.isHidden = gesture.state != .changed
            if gesture.state == .ended { tryGrab(point) }
            return
        }
        let delta = gesture.translation(in: lookArea)
        let sensitivity = Float(phone.sensitivity) * 0.0045
        yaw = (yaw - Float(delta.x) * sensitivity).truncatingRemainder(dividingBy: 2 * .pi)
        pitch = min(1.37, max(-1.37, pitch - Float(delta.y) * sensitivity))
        gesture.setTranslation(.zero, in: lookArea)
    }

    @objc private func tapReach(_ gesture: UITapGestureRecognizer) {
        if isOnLadder { tryGrab(gesture.location(in: viewport)) }
    }

    private func tryGrab(_ point: CGPoint) {
        guard phoneHost == nil, reach == nil, case let .ladder(train, end) = place else { return }
        let next = recommendedRung
        let projected = viewport.projectPoint(train.rungPosition(next, end: end, side: ladderSide))
        let tolerance = max(30, viewport.bounds.height * 0.12)
        let hitMark = viewport.hitTest(point, options: [.categoryBitMask: RailTrain.ladderMask, .boundingBoxOnly: true]).contains { $0.node === rungTarget }
        let closeOnScreen = (0...1).contains(projected.z)
            && hypot(point.x - CGFloat(projected.x), point.y - CGFloat(projected.y)) <= tolerance
        guard hitMark || closeOnScreen else {
            message("Веди руку к жёлтой метке", duration: 1.1)
            return
        }
        let target = next
        let upper = max(gripHeights[0], gripHeights[1])
        let lower = min(gripHeights[0], gripHeights[1])
        let up = climbUp && target > upper + 0.10
        let down = !climbUp && target < lower - 0.10
        let nearTop = climbUp && target >= RailTrain.topRung - 0.02 && feet.y >= 2.2
        let nearBottom = !climbUp && target <= RailTrain.rungStart + 0.02 && feet.y < 1.4
        guard up || down || nearTop || nearBottom else {
            message("Возьмись за соседнюю перекладину", duration: 1.1)
            return
        }
        let ascending = up || nearTop
        climbUp = ascending
        let hand: Hand = ascending == (gripHeights[0] <= gripHeights[1]) ? .left : .right
        let height = nearTop ? RailTrain.roof : nearBottom ? world.floor(at: feet) : feet.y + (ascending ? RailTrain.rungStep : -RailTrain.rungStep)
        reach = Reach(hand: hand, started: elapsed, from: feet.y, to: height,
                      oldGrip: gripHeights[hand.rawValue], newGrip: target)
        lastGrip = hand
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    @objc private func jumpButton() {
        guard phoneHost == nil, !isOnLadder, isGrounded, recovery == nil, !patrol.rightsRestricted else { return }
        if seated != nil { standUp(); return }
        if roofGrip { roofGrip = false }
        jump()
    }

    @objc private func changeStance() {
        guard !isOnLadder else { return }
        switch stance {
        case .standing: stance = .crouching
        case .crouching: stance = .prone
        case .prone: stance = .standing
        }
        message(stance.title, duration: 1.2)
    }

    @objc private func increasePower() {
        guard let currentDriver else { return }
        currentDriver.lever = min(1.60, max(0, currentDriver.lever) + 0.20)
        if currentDriver.boostActive { message("Форсаж · \(Int((currentDriver.lever - 1) / 0.60 * 100 + 0.5))%", duration: 2) }
        else { message("Тяга · \(Int(currentDriver.lever * 100 + 0.5))%", duration: 2) }
    }

    @objc private func applyBrake() {
        guard let currentDriver else { return }
        currentDriver.lever = max(-1, min(0, currentDriver.lever) - 0.34)
        message("Торможение", duration: 2)
    }

    @objc private func coastNow() {
        guard let currentDriver else { return }
        currentDriver.lever = 0
        message("Накат · тяга отключена", duration: 1.7)
    }

    private func currentInteraction() -> Interaction? {
        if patrol.constrained { return nil }
        if case .ground = place {
            if patrol.nearToken(feet) { return .token }
            if patrol.nearCellGate(feet) { return .detentionReply }
            if patrol.detained { return nil }
            if patrol.nearCharges(feet) { return .charges }
            if patrol.nearEquipment(feet), !patrol.gearTaken { return .signalPickup }
        }
        if seated != nil { return .stand }
        switch place {
        case .ladder: return .letGo
        case let .roof(train):
            if roofGrip { return .roofRail }
            if let end = train.ladderNear(feet) { return .ladder(train, end, -1) }
            return train.canReachRoofRail(feet) ? .roofRail : nil
        case let .inside(train):
            if let end = train.closedCabDoor(near: feet) { return .cabDoor(train, end) }
            if train.driverNear(feet) { return .driver(train) }
            if train.nearDoor(feet) { return .door(train) }
            if let amenity = train.amenityNear(feet) { return .amenity(amenity, train) }
            if let person = train.nearestTraveler(feet) { return .traveler(person) }
            if let spot = train.seatNear(feet) { return .seat(train, spot) }
            return nil
        case .ground:
            if let station = stations.first(where: { abs($0.stop.z - feet.z) < 65 }) {
                if station.trackingPassenger && station.inspectorNear(feet) { return .inspector(station) }
                if station.nearGate(feet) { return .fare(station) }
                if station.inspectorNear(feet) { return .inspector(station) }
                if station.attendantNear(feet) { return .attendant }
                if let item = station.nearbyFind(feet) { return .pickup(station, item) }
            }
            if let point = world.nearbyPoint(feet) { return .destination(point) }
            if let (train, end) = nearbyLadder() { return .ladder(train, end, 1) }
            if let traveler = world.nearbyTraveler(feet) { return .traveler(traveler) }
            if let train = trains.first(where: { $0.containsBody(feet, margin: 2.4) }) { return .service(train) }
            return nil
        }
    }

    @objc private func interactNow() {
        guard phoneHost == nil, recovery == nil, let interaction = currentInteraction() else { return }
        switch interaction {
        case let .ladder(train, end, direction): mount(train, end: end, direction: direction)
        case .letGo:
            if case let .ladder(train, end) = place {
                feet.z += end * 0.29
                fall(from: train)
            }
        case .roofRail:
            roofGrip.toggle()
            if roofGrip {
                walkingVelocity = .zero
                risk *= 0.40
                stance = .prone
            }
            message(roofGrip ? "Держишься" : "Поручень отпущен", duration: 1.1)
        case let .door(train):
            if train.doorsOpen && !train.isAtPlatform { return }
            train.requestDoor(emergency: !train.isAtPlatform)
            if !train.isAtPlatform {
                reportIncident("Пассажир сообщил об открытии дверей", origin: train.currentStop, destination: train.nextStop)
            }
        case let .driver(train): speakToDriver(train)
        case let .cabDoor(train, end): openCab(train, end: end)
        case let .amenity(item, train): useAmenity(item, train: train)
        case .detentionReply: speakAtCell()
        case .token:
            patrol.takeToken()
            if !phone.items.contains(where: { $0.tool == .keepsake }) { phone.items.append(PocketItem(tool: .keepsake)) }
            message("Жетон смотрителя. На обороте номер маяка.", duration: 3)
        case .signalPickup:
            patrol.takeGear()
            if !phone.items.contains(where: { $0.tool == .signal }) { phone.items.append(PocketItem(tool: .signal)) }
            message("Сигнальный пистолет в рюкзаке", duration: 3)
        case .charges:
            patrol.takeCharges()
            phone.cartridges += 6
            message("Подобрано 6 сигнальных зарядов", duration: 3)
        case let .service(train): message("\(train.type) «\(train.name)» · \(train.character)", duration: 4)
        case let .fare(station):
            if phone.wallet >= station.fare {
                phone.wallet -= station.fare
                station.pay()
                phone.ticket = "Оплачено · \(station.stop.name)"
                audio.chime()
                message("Проход оплачен", duration: 2)
            } else { message("На карте недостаточно денег", duration: 2.6) }
        case let .inspector(station): speakToInspector(station)
        case .attendant:
            message("Дежурная · Ближайшие рейсы посмотри в телефоне. У платформы есть забытые вещи.", duration: 5)
        case let .pickup(station, item):
            station.take(item)
            if !phone.items.contains(where: { $0.tool == item }) { phone.items.append(PocketItem(tool: item)) }
            message("В рюкзаке: \(item.name)", duration: 2.2)
        case let .destination(point): explore(point)
        case let .traveler(profile): talk(profile)
        case let .seat(train, spot): sit(in: train, at: spot)
        case .stand: standUp()
        }
        updateReadouts()
    }

    private func openCab(_ train: RailTrain, end: Float) {
        guard phone.items.contains(where: { $0.tool == .crowbar }) else {
            message("Лом лежит в рюкзаке", duration: 2.3)
            return
        }
        if phone.equipped != .crowbar { equip(.crowbar) }
        train.openCabDoor(end)
        impact = 0.08
        audio.chime()
        reportIncident("Пассажир сообщил о двери кабины", origin: train.currentStop, destination: train.nextStop)
    }

    private func useAmenity(_ item: RailTrain.Amenity, train: RailTrain) {
        switch item {
        case .radio:
            let options = RideVista.allCases.filter { ($0.z - feet.z) * train.travelSign > 0 }
            let nearest = options.min { abs($0.z - feet.z) < abs($1.z - feet.z) }
            let messageText = nearest.map { "Радио · За окном скоро \($0.rawValue.lowercased())." }
                ?? "Радио · Следующая остановка — \(train.nextStop.name)."
            audio.chime()
            phone.announcement = messageText
            message(messageText, duration: 5)
        case .kettle:
            warmthUntil = elapsed + 96
            message("Горячий чай · руки согрелись", duration: 4)
        case .bulletin:
            let page = UIAlertController(title: "Бортовой журнал", message: "«\(train.name)» · \(train.type). \(train.character)\n\nСнимки с моста и старой башни сохраняются в телефоне с названием места.", preferredStyle: .alert)
            page.addAction(UIAlertAction(title: "Убрать журнал", style: .cancel))
            present(page, animated: true)
        }
    }

    private func addDiscovery(_ title: String) {
        if !phone.discoveries.contains(title) { phone.discoveries.insert(title, at: 0) }
    }

    private func explore(_ point: StationDetails.Point) {
        addDiscovery(point.rawValue)
        switch point {
        case .lookout:
            let picture = snapshot()
            phone.photos.insert(RidePhoneState.Photo(image: picture, title: point.rawValue), at: 0)
            if phone.photos.count > 16 { phone.photos.removeLast() }
            message("Панорама сохранена в альбом телефона", duration: 3.2)
        case .notice:
            message("Следуй по настилу вверх. За навесом видно все три пути.", duration: 4.7)
        case .manifest:
            let log = UIAlertController(title: "Журнал Старого порта", message: "Утренний туман. У последнего вагона отказал фонарь. Закрыли причал и оставили включённым маяк, чтобы машинист увидел берег.", preferredStyle: .alert)
            log.addAction(UIAlertAction(title: "Закрыть журнал", style: .cancel))
            present(log, animated: true)
        case .beacon:
            let lit = world.switchHarborBeacon()
            audio.chime()
            message(lit ? "Маяк загорелся над причалом" : "Маяк погас", duration: 2.6)
        }
    }

    private func talk(_ traveler: RailPerson.Traveler) {
        let onTrain = place.train != nil
        let dialog = UIAlertController(title: traveler.name, message: onTrain ? "Да, слушаю." : "Тоже ждёшь поезд?", preferredStyle: .alert)
        dialog.addAction(UIAlertAction(title: onTrain ? "Что посмотреть в пути?" : "Куда сходить рядом?", style: .default) { [weak self] _ in
            self?.message("\(traveler.name) · \(onTrain ? traveler.trainLine : traveler.platformLine)", duration: 6)
        })
        if let train = place.train {
            dialog.addAction(UIAlertAction(title: "Где удобнее сесть?", style: .default) { [weak self] _ in
                self?.message("\(traveler.name) · Посмотри вдоль окна. У свободного места появится кнопка «Сесть у окна».", duration: 5)
            })
            dialog.addAction(UIAlertAction(title: "Какая следующая станция?", style: .default) { [weak self] _ in
                self?.message("\(traveler.name) · Следующая остановка — \(train.nextStop.name).", duration: 4)
            })
        }
        dialog.addAction(UIAlertAction(title: "Закончить разговор", style: .cancel))
        present(dialog, animated: true)
    }

    private func sit(in train: RailTrain, at spot: SCNVector3) {
        seated = train
        train.reservePlayerSeat(at: spot)
        movement = .zero
        walkingVelocity = .zero
        feet = spot
        yaw = spot.x > train.track ? .pi / 2 : -.pi / 2
        pitch = 0.04
        message("Место у окна", duration: 2)
    }

    private func standUp() {
        if let seated {
            feet.x = seated.track
            seated.releasePlayerSeat()
        }
        seated = nil
    }

    private func speakToInspector(_ station: StationLife) {
        let checking = station.trackingPassenger
        let explanation = checking ? "По карте прохода не вижу." : "Приложите карту к считывателю у турникета. Проход стоит \(station.fare) ₽."
        let dialog = UIAlertController(title: "Контролёр", message: explanation, preferredStyle: .alert)
        if checking && phone.wallet >= station.fare {
            dialog.addAction(UIAlertAction(title: "Оплатить \(station.fare) ₽", style: .default) { [weak self] _ in
                self?.phone.wallet -= station.fare
                station.settle()
                self?.phone.ticket = "Оплачено · \(station.stop.name)"
                self?.message("Проход оплачен", duration: 2)
            })
        }
        dialog.addAction(UIAlertAction(title: checking ? "Поговорим потом" : "Понятно", style: .cancel))
        present(dialog, animated: true)
    }

    private func speakToDriver(_ train: RailTrain) {
        if resistantTrain === train {
            resistance += 1
            contest.progress = Float(resistance) / 2
            if resistance >= 2 {
                resistantTrain = nil
                contest.isHidden = true
                takeCab(train)
                impact = 0.07
            } else {
                message(resistance == 1 ? "Машинист · Отойдите от пульта!" : "Пассажир · Оставьте его в покое!", duration: 2.4)
            }
            return
        }
        guard presentedViewController == nil else { return }
        let dialog = UIAlertController(title: "Машинист «\(train.name)»",
                                       message: currentDriver === train ? "Пульт у тебя." : "Хочешь вести состав? Передам управление отсюда.",
                                       preferredStyle: .alert)
        dialog.addAction(UIAlertAction(title: "Что это за состав?", style: .default) { [weak self] _ in
            self?.message("\(train.type) · \(train.character)", duration: 5)
        })
        if currentDriver === train {
            dialog.addAction(UIAlertAction(title: "Вернуть управление", style: .default) { [weak self] _ in
                train.setManual(false)
                self?.currentDriver = nil
            })
        } else {
            dialog.addAction(UIAlertAction(title: "Взять управление", style: .default) { [weak self] _ in
                self?.takeCab(train)
            })
            dialog.addAction(UIAlertAction(title: "Оттеснить машиниста", style: .default) { [weak self] _ in
                self?.resistantTrain = train
                self?.resistance = 0
                self?.contest.progress = 0
                self?.contest.isHidden = false
                self?.message("Машинист · Не трогайте пульт! Нажми «Оттеснить» ещё раз.", duration: 4)
                self?.updateReadouts()
            })
        }
        dialog.addAction(UIAlertAction(title: "Выйти из разговора", style: .cancel))
        present(dialog, animated: true)
    }

    private func takeCab(_ train: RailTrain) {
        guard case let .inside(boarded) = place, boarded === train, train.driverNear(feet) else {
            message("Подойди к пульту в конце вагона", duration: 2.7)
            return
        }
        standUp()
        currentDriver?.setManual(false)
        train.setManual(true)
        currentDriver = train
        message("Управление у тебя · тяга, накат, тормоз", duration: 4)
        updateReadouts()
    }

    private func message(_ text: String, duration: Float) {
        status.text = "  \(text)  "
        status.isHidden = false
        toastUntil = elapsed + duration
    }

    private func jump() {
        verticalSpeed = stance == .standing ? 4.3 : 3.10
        isGrounded = false
    }

    private func rung(near height: Float) -> Float {
        let step = ((height - RailTrain.rungStart) / RailTrain.rungStep).rounded()
        return RailTrain.rungStart + min(Float(RailTrain.rungCount - 1), max(0, step)) * RailTrain.rungStep
    }

    private func nearbyLadder() -> (RailTrain, Float)? {
        for train in trains where train.isAtPlatform {
            if let end = train.ladderNear(feet) { return (train, end) }
        }
        return nil
    }

    private var recommendedRung: Float {
        climbUp ? min(RailTrain.topRung, (gripHeights.max() ?? 1.15) + RailTrain.rungStep)
            : max(RailTrain.rungStart, (gripHeights.min() ?? 0.83) - RailTrain.rungStep)
    }

    private func mount(_ train: RailTrain, end: Float, direction: Float) {
        let side: Float = feet.x < train.track ? -1 : 1
        let stepOut = SCNVector3(train.track + side * 0.87, feet.y, train.z + end * (RailTrain.halfLength + 0.52))
        guard world.permits(from: feet, to: stepOut) else {
            message("Подойди к лестнице со стороны пути", duration: 2)
            return
        }
        place = .ladder(train, end)
        ladderSide = side
        feet = stepOut
        stance = .standing
        roofGrip = false
        climbUp = direction > 0
        verticalSpeed = 0
        walkingVelocity = .zero
        lastGrip = nil
        reach = nil
        gripHeights = direction > 0 ? [rung(near: feet.y + 0.69), rung(near: feet.y + 0.99)]
            : [RailTrain.topRung, RailTrain.topRung - RailTrain.rungStep]
        pitch = -0.35
        message("Тяни руку к перекладине с жёлтой меткой", duration: 3.8)
    }

    @objc private func frame(_ link: CADisplayLink) {
        guard sceneReady else { return }
        let dt: Float = lastTime == 0 ? 0 : Float(min(0.092, link.timestamp - lastTime))
        lastTime = link.timestamp
        guard dt > 0 else { return }
        if diagnostic { diagnosticFrames += 1 }
        if panel == .settings { return }
        elapsed += dt
        if let recovery {
            if elapsed >= recovery { respawn() }
            return
        }
        let carried = place.train
        let previousZ = carried?.z
        prepareNearbyTrain()
        for train in trains { train.update(dt, time: elapsed, player: feet) }
        if let carried, let previousZ { feet.z += carried.z - previousZ }
        if let carried, carried.speed > 2 {
            if let vista = RideVista.near(feet.z, radius: 140), visitedVistas.insert(vista).inserted {
                phone.announcement = "За окном — \(vista.rawValue.lowercased()). Можно сделать фото."
                if currentDriver == nil { message(phone.announcement, duration: 4.3) }
            }
        }
        if let currentDriver, !currentDriver.withinCab(feet) || carried !== currentDriver {
            currentDriver.setManual(false)
            self.currentDriver = nil
        }
        if let resistantTrain, !resistantTrain.driverNear(feet) || carried !== resistantTrain {
            self.resistantTrain = nil
            contest.isHidden = true
        }
        if let warn = trains.first(where: { $0.doorWarning && abs($0.z - feet.z) < 49 }) {
            if lastWarning !== warn { audio.chime() }
            lastWarning = warn
        } else { lastWarning = nil }
        if case let .inside(train) = place, let line = train.react(to: feet, time: elapsed) {
            message(line, duration: 3.5)
        }
        if case let .inside(train) = place, train.passengerBumped(feet, time: elapsed) {
            walkingVelocity.x += feet.x < train.track ? 1.05 : -1.05
            impact = 0.065
        }
        if elapsed >= nextWorldUpdate {
            nextWorldUpdate = elapsed + 0.044
            for station in stations {
                station.update(player: feet, time: elapsed, dt: max(dt, 0.038))
                if station.takeFareReport(time: elapsed) {
                    phone.ticket = "Неоплаченный проезд · \(station.stop.name)"
                    reportIncident("Контролёр передал жалобу", origin: station.stop, destination: carried?.nextStop)
                }
            }
            let windTrain = trains.first(where: { abs($0.z - feet.z) < 52 && abs($0.track - feet.x) < 6.5 })
            world.update(around: feet, time: elapsed, slipstream: (windTrain?.speed ?? 0) / 28)
        }
        if case let .ladder(train, end) = place {
            moveOnLadder(train, end: end, dt: dt)
        } else if seated == nil && !patrol.constrained {
            walkWithCollisions(dt)
            roofWind(dt)
            updateElevation(dt)
        }
        updatePatrol(dt)
        if !isOnLadder { rungTarget.isHidden = true }
        if case .inside = place { world.setSnowHidden(true) }
        else { world.setSnowHidden(world.indoors(feet) || patrol.indoors(feet) || escortSeated) }
        updateCamera(dt)
        adaptFrameBudget()
        scheduleArrivals()
        if elapsed >= nextReadout {
            nextReadout = elapsed + 0.16
            updateReadouts()
        }
        let cameraOpen = panel == .phone && phone.app == .camera
        if cameraOpen && !cameraPreviewReady { phone.preview = snapshot() }
        cameraPreviewReady = cameraOpen
    }

    private func reportIncident(_ text: String, origin: Stop, destination: Stop? = nil, severity: Int = 1) {
        guard let stop = patrol.complaint(from: origin, toward: destination, severity: severity) else { return }
        phone.announcement = "\(text). Патруль ждёт на станции «\(stop.name)»."
        message(phone.announcement, duration: 5)
    }

    private func updatePatrol(_ dt: Float) {
        let view = patrol.tick(player: feet, grounded: place.train == nil && isGrounded,
                               time: elapsed, dt: dt, world: world)
        if let view {
            feet = view.feet
            yaw = view.heading
            pitch += ((view.seated ? 0.04 : -0.10) - pitch) * min(1, dt * 13)
            escortSeated = view.seated
            isGrounded = true
            verticalSpeed = 0
            movement = .zero
            walkingVelocity = .zero
        } else {
            escortSeated = false
        }
        switch patrol.event {
        case .spotted:
            message("Патруль · Стойте, к вам есть вопрос", duration: 3)
        case .escaped:
            message("Патруль прекратил поиски", duration: 3)
            phone.announcement = "Патруль больше не ждёт на станции"
        case .caught:
            closePanel()
            dismiss(animated: false)
            phone.equipped = nil
            updateHeldItem()
            stance = .standing
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            message("Вас задержали", duration: 3)
        case .entered:
            message("Дежурный · Две минуты до выпуска", duration: 4)
        case .released:
            message("Можно выходить. Дверь в конце коридора.", duration: 4)
            phone.announcement = "Патруль закрыл вызов"
        case nil: break
        }
    }

    private func speakAtCell() {
        let alert = UIAlertController(title: "Дежурный", message: "Таймер идёт. Что вам нужно?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Сколько осталось?", style: .default) { [weak self] _ in
            guard let self else { return }
            self.message("До выпуска — \(self.patrol.timeLeft(at: self.elapsed)) с", duration: 3)
        })
        alert.addAction(UIAlertAction(title: "Спорить", style: .default) { [weak self] _ in
            guard let self else { return }
            if let seconds = self.patrol.speakFromCell(at: self.elapsed) {
                self.message("Дежурный · Ещё \(seconds) секунд", duration: 4)
            } else {
                self.message("Дежурный вернулся к столу", duration: 3)
            }
        })
        alert.addAction(UIAlertAction(title: "Подождать", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func useSignal() {
        guard phone.equipped == .signal, !patrol.rightsRestricted, phoneHost == nil,
              recovery == nil, !isOnLadder, elapsed >= lastSignal + 0.42 else { return }
        lastSignal = elapsed
        guard phone.cartridges > 0 else {
            message("Нет сигнальных зарядов", duration: 2)
            return
        }
        phone.cartridges -= 1
        let result = signalEffects.trigger(in: viewport, eye: eye)
        impact = 0.065
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        message(result.status + " · \(phone.cartridges) зар.", duration: 2)
        if result.complaint, let origin = Stop.route.min(by: { abs($0.z - feet.z) < abs($1.z - feet.z) }),
           abs(origin.z - feet.z) < 145 {
            reportIncident("Очевидец сообщил о сигнальном выстреле", origin: origin, destination: place.train?.nextStop, severity: 2)
        }
    }

    private func scheduleArrivals() {
        guard elapsed > arrivalCheck else { return }
        arrivalCheck = elapsed + 9
        guard let stop = Stop.route.first(where: { abs($0.z - feet.z) < 100 }) else { return }
        let available = trains.contains { train in
            (abs(train.z - stop.z) < 120 && train.isAtPlatform)
            || (train.nextStop.z == stop.z && train.arrivalMinutes < 0.60 && !train.manual)
        }
        guard !available else { return }
        if let train = trains.filter({ $0 !== place.train && !$0.manual && abs($0.z - feet.z) > 430 })
            .min(by: { abs($0.z - stop.z) < abs($1.z - stop.z) }) {
            train.redirect(to: stop, offset: 342, time: elapsed)
            phone.announcement = "\(train.name) подходит к станции «\(stop.name)»"
        }
    }

    private func prepareNearbyTrain() {
        guard elapsed >= nextTrainModel else { return }
        let nearby = trains.filter { $0.needsModel(near: feet) }
        guard let train = nearby.min(by: { hypotf($0.z - feet.z, $0.track - feet.x) < hypotf($1.z - feet.z, $1.track - feet.x) }) else { return }
        nextTrainModel = elapsed + 0.32
        train.prepareModel()
    }

    private func roofWind(_ dt: Float) {
        guard case let .roof(train) = place else { risk = 0; return }
        if roofGrip { risk = max(0, risk - dt * 1.2); return }
        let turbulence = 0.57 + 0.30 * sin(elapsed * 1.51) + 0.17 * sin(elapsed * 3.62)
        let speedRatio = train.speed / 69.45
        let posture: Float = stance == .standing ? 1 : stance == .crouching ? 0.56 : 0.32
        risk = max(0, risk + (speedRatio * speedRatio * posture * (0.36 + turbulence * 0.19) - 0.075) * dt)
        guard risk > 0.28 else { return }
        let lateral: Float = feet.x >= train.track ? 1 : -1
        let gust = (risk - 0.28) * 0.69
        move(to: SCNVector3(feet.x + lateral * gust * dt, feet.y, feet.z - train.travelSign * gust * dt * 0.4))
    }

    private func fall(from train: RailTrain) {
        place = .ground
        seated?.releasePlayerSeat()
        seated = nil
        highFall = train.speed > 15.5
        fallDrift = train.speed * train.travelSign
        roofGrip = false
        isGrounded = false
    }

    private func loseFooting() {
        guard recovery == nil else { return }
        recovery = elapsed + 2.15
        let fade = UIView(frame: view.bounds)
        fade.tag = 531
        fade.backgroundColor = railColor(0x111B22)
        fade.alpha = 0
        let label = UILabel(frame: fade.bounds)
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.text = "Сбило ветром"
        label.textColor = .white
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 27, weight: .semibold)
        fade.addSubview(label)
        view.addSubview(fade)
        UIView.animate(withDuration: 0.55) { fade.alpha = 1 }
    }

    private func respawn() {
        let station = stations.min { abs($0.stop.z - feet.z) < abs($1.stop.z - feet.z) } ?? stations[0]
        feet = station.spawn
        cameraHeight = feet.y + 1.62
        place = .ground
        movement = .zero
        walkingVelocity = .zero
        verticalSpeed = 0
        fallDrift = 0
        stance = .standing
        recovery = nil
        isGrounded = true
        highFall = false
        yaw = .pi / 2
        pitch = 0
        if let fade = view.viewWithTag(531) {
            UIView.animate(withDuration: 0.42, animations: { fade.alpha = 0 }, completion: { _ in fade.removeFromSuperview() })
        }
        message(station.stop.name, duration: 3)
    }

    private func moveOnLadder(_ train: RailTrain, end: Float, dt: Float) {
        let heading: Float = end > 0 ? 0 : .pi
        let difference = atan2f(sin(yaw - heading), cos(yaw - heading))
        yaw = heading + difference * (1 - min(1, dt * 11))
        if abs(movement.y) > 0.52 { climbUp = movement.y < 0 }
        let target = recommendedRung
        rungTarget.position = train.rungPosition(target, end: end, side: ladderSide)
        rungTarget.isHidden = false
        pitch += (atan2f(target - (feet.y + 1.38), 0.74) - pitch) * min(1, dt * 11)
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
            let top = SCNVector3(train.track + ladderSide * 0.59, RailTrain.roof, train.z + end * (RailTrain.halfLength - 1.14))
            feet = top
            place = .roof(train)
            isGrounded = true
            if let stop = Stop.route.first(where: { abs($0.z - feet.z) < 70 }) {
                reportIncident("Дежурный сообщил о выходе на крышу", origin: stop, destination: train.nextStop)
            }
        } else if reach.to <= bottom {
            feet.z = train.z + end * (RailTrain.halfLength + 0.85)
            feet.y = world.floor(at: feet)
            place = .ground
            isGrounded = true
        }
    }

    private func walkWithCollisions(_ dt: Float) {
        let x = Float(movement.x)
        let z = Float(movement.y)
        let indoors = world.indoors(feet) || patrol.indoors(feet)
        let surface = place.train == nil ? world.traction(at: feet) : 11
        let paceBase: Float = place.train != nil ? 3.2 : indoors ? 3.7 : surface < 4 ? 4.1 : 5.15
        let attempted = min(1.0, hypotf(x, z))
        let walkingSpeed = roofGrip ? 0.01 : paceBase * stance.speed
        let analog = max(1, hypotf(x, z))
        let desired = SIMD2<Float>((x * cos(yaw) + z * sin(yaw)) * walkingSpeed / analog,
                                   (z * cos(yaw) - x * sin(yaw)) * walkingSpeed / analog)
        walkingVelocity += (desired - walkingVelocity) * min(1, dt * (isGrounded ? surface : 1.8))
        let previous = feet
        let travel = walkingVelocity * dt
        let steps = max(1, Int(ceil(max(abs(travel.x), abs(travel.y)) / 0.12)))
        let dx = travel.x / Float(steps)
        let dz = travel.y / Float(steps)
        for _ in 0..<steps {
            if abs(dx) > 0.0001 { move(to: SCNVector3(feet.x + dx, feet.y, feet.z)) }
            if abs(dz) > 0.0001 { move(to: SCNVector3(feet.x, feet.y, feet.z + dz)) }
        }
        let travelled = hypotf(feet.x - previous.x, feet.z - previous.z)
        let pace = isGrounded && attempted > 0.015 ? min(1, travelled / max(0.001, walkingSpeed * dt)) : 0
        gaitStrength += (pace - gaitStrength) * min(1, dt * 12)
        step += travelled * 3.4
        if isGrounded && travelled > 0.010 && step > footstepAt {
            footstepAt = step + 1.9
            audio.footstep(outside: place.train == nil && !indoors)
            if place.train == nil { world.printStep(at: feet, heading: yaw, phase: step) }
        }
    }

    private func move(to destination: SCNVector3) {
        switch place {
        case let .inside(train):
            if abs(destination.z - train.z) >= RailTrain.halfLength - 0.30 { return }
            guard train.permitsInterior(from: feet, to: destination) else { return }
            if abs(destination.x - train.track) >= RailTrain.halfWidth - 0.19 {
                guard train.isDoor(at: destination) else { return }
                if abs(destination.x - train.track) >= RailTrain.halfWidth + 0.075 {
                    guard world.permits(from: feet, to: destination) else { return }
                    fall(from: train)
                    verticalSpeed = 0
                }
            }
        case let .roof(train):
            if !train.containsBody(destination) {
                if isGrounded { verticalSpeed = 0 }
                fall(from: train)
            }
        case .ground:
            guard world.permits(from: feet, to: destination), patrol.permits(from: feet, to: destination), stations.allSatisfy({ $0.permits(from: feet, to: destination) }) else { return }
            if let train = trains.first(where: { $0.containsBody(destination, margin: 0.07) }), feet.y < RailTrain.roof - 0.05 {
                guard train.isDoor(at: destination), abs(destination.z - train.z) < RailTrain.halfLength - 0.40,
                      feet.y >= RailTrain.floor - 1.02,
                      train.permitsInterior(from: feet, to: destination) else { return }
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
                if world.permits(from: feet, to: proposed) { feet.z = proposed.z }
            }
            if let train = trains.first(where: { $0.speed > 0.25 && $0.containsBody(feet, margin: 0.03) }), feet.y < RailTrain.roof - 0.10 {
                let side: Float = feet.x >= train.track ? 1 : -1
                feet.x = train.track + side * (RailTrain.halfWidth + 0.37)
            }
            floor = max(world.floor(at: feet), patrol.floor(at: feet))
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
        if highFall {
            highFall = false
            loseFooting()
        }
        impact = min(0.17, abs(verticalSpeed) * 0.018)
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
        let bob = cos(step * 2.66) * gaitStrength * 0.022
        impact *= max(0, 1 - dt * 11)
        let vibration = sin(elapsed * (15 + speed * 0.30)) * (0.004 + railRumble * 0.014)
        let height = feet.y + (escortSeated ? 0.86 : seated != nil ? 1.13 : isOnLadder ? 1.38 : stance.height)
        cameraHeight += (height - cameraHeight) * min(1, dt * 15)
        let lean: Float
        if case let .ladder(_, end) = place { lean = end * 0.44 }
        else { lean = 0 }
        eye.position = SCNVector3(feet.x, cameraHeight + bob + vibration - impact, feet.z + lean)
        eye.eulerAngles = SCNVector3(pitch + wind * sin(elapsed * 10) * 0.005 + (place.train?.wheelJolt ?? 0) * 0.022, yaw,
                                     wind * sin(elapsed * 7.4) * 0.009)
        updateVisibleBody(dt)
        let phoneOut: Float = panel == .phone ? 1 : 0
        phoneMotion += (phoneOut - phoneMotion) * min(1, dt * 9)
        handPhone.isHidden = phoneMotion < 0.015 || phoneMotion > 0.94
        handPhone.position = SCNVector3(0.23 * (1 - phoneMotion), -0.50 + phoneMotion * 0.47, -0.53 + phoneMotion * 0.11)
        handPhone.eulerAngles = SCNVector3(-0.70 + phoneMotion * 0.60, -0.28 * (1 - phoneMotion), -0.29 * (1 - phoneMotion))
        hands.isHidden = isOnLadder || (phoneHost != nil && phoneMotion > 0.96)
        let equipped = phone.equipped
        let protectedHands: Float = equipped == .gloves || elapsed < warmthUntil ? 0.57 : 1
        let shake = (wind * 0.014 + railRumble * 0.006) * protectedHands
        for (index, hand) in [leftHand, rightHand].enumerated() {
            let side: Float = index == 0 ? -1 : 1
            let wave = elapsed * 18 + side * 1.4
            let swing = sin(step * 1.33 + (index == 0 ? 0 : .pi)) * gaitStrength
            let raised = (index == 1 && (equipped == .signal || equipped == .lantern)) || phoneOut > 0
            let landing = min(1, impact * 7)
            let reachForward = isGrounded ? landing * 0.070 : max(0, -verticalSpeed) * 0.012
            hand.position = SCNVector3(side * (0.243 + landing * 0.027) + sin(wave) * shake,
                                      (raised ? -0.215 : -0.315) + sin(wave * 0.67) * shake + swing * 0.075 - pitch * 0.043,
                                      -0.383 + cos(wave) * shake * 0.67 - swing * 0.068 - reachForward)
            hand.eulerAngles.z = side * (0.22 + wind * 0.041) + sin(wave * 0.83) * shake * 2.9
            hand.eulerAngles.x = -0.2 + swing * 0.27
            elbows[index].eulerAngles.x = -0.15 - max(0, swing * 0.64) - phoneMotion * 0.67
            wrists[index].eulerAngles.x = 0.045 + swing * 0.24
            posePlayerGrip(wrists[index], curl: roofGrip ? 0.98 : raised ? 0.68 : 0.30 + abs(swing) * 0.16)
            if roofGrip {
                hand.position = SCNVector3(side * 0.16, -0.22, -0.57)
                elbows[index].eulerAngles.x = -0.57
                wrists[index].eulerAngles.x = 0.48
            }
            if index == 1 {
                hand.position.x -= phoneMotion * 0.115
                hand.position.y += phoneMotion * 0.17
            }
        }
        for cuff in cuffs { cuff.isHidden = !patrol.constrained }
        if patrol.constrained {
            for (index, hand) in [leftHand, rightHand].enumerated() {
                hand.position = SCNVector3(index == 0 ? -0.072 : 0.072, -0.30, -0.42)
                hand.eulerAngles.z = index == 0 ? -0.11 : 0.11
                elbows[index].eulerAngles.x = -0.56
            }
        }
        updateLadderHands()
        let optical = equipped == .binocular || equipped == .monocular
        heldItem.isHidden = equipped == nil || phoneHost != nil || isOnLadder || equipped == .gloves || patrol.rightsRestricted
        heldItem.position = SCNVector3(optical ? 0.075 : 0.26, optical ? -0.12 : -0.22, -0.49 + shake)
        beam.light?.intensity = equipped == .lantern ? 2_500 : 0
        let field: CGFloat = equipped == .monocular ? 24 : equipped == .binocular ? 34 : 72
        audio.update(wind: wind, speed: speed)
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
            hand.position = SCNVector3(train.track + ladderSide * 0.87 + side * 0.20, height,
                                       train.z + end * (RailTrain.halfLength + 0.24 + lift))
            hand.eulerAngles = SCNVector3(-0.28, end > 0 ? 0 : .pi, -side * 0.17)
            let elbow = hand.childNode(withName: "player-elbow", recursively: false)
            elbow?.eulerAngles.x = -0.48 + lift
            if let wrist = elbow?.childNode(withName: "player-wrist", recursively: false) {
                wrist.eulerAngles.x = 0.28 - lift
                posePlayerGrip(wrist, curl: max(0, 1 - lift * 4))
            }
        }
    }

    private func updateVisibleBody(_ dt: Float) {
        playerBody.root.isHidden = pitch > -0.22 && !isOnLadder && seated == nil && !escortSeated
        guard !playerBody.root.isHidden else { return }
        let posture: PlayerBody.Posture
        if seated != nil || escortSeated { posture = .seated }
        else if isOnLadder { posture = .climbing }
        else if stance == .prone { posture = .prone }
        else if stance == .crouching { posture = .crouched }
        else { posture = .standing }
        let forward: Float = Float(movement.y)
        let strafe: Float = Float(movement.x)
        let climb = reach.map { min(1, (elapsed - $0.started) / 0.34) } ?? 0
        let airborne = isGrounded ? 0 : min(1, 0.30 + abs(verticalSpeed) * 0.10)
        playerBody.update(at: feet, heading: yaw, posture: posture, cycle: (step * 0.212).truncatingRemainder(dividingBy: 1),
                          forward: forward, strafe: strafe, effort: gaitStrength, jump: airborne,
                          impact: impact, ladderReach: climb, dt: dt) { point in
            if self.place.train != nil || self.patrol.constrained { return self.feet.y }
            return max(self.world.floor(at: point), self.patrol.floor(at: point))
        }
    }

    private func updateReadouts() {
        let station = Stop.route.min { abs($0.z - feet.z) < abs($1.z - feet.z) } ?? Stop.route[0]
        let distance = max(0, -feet.z / 1_000)
        let train = place.train ?? trains.first { $0.containsBody(feet, margin: 3.3) }
        status.isHidden = elapsed >= toastUntil || phoneHost != nil
        let action = currentInteraction()
        let isUsingPanel = phoneHost != nil
        let showInputs = !isUsingPanel && recovery == nil && !patrol.constrained
        thumbPad.isHidden = !showInputs
        phoneButton.isHidden = patrol.rightsRestricted
        bagButton.isHidden = patrol.rightsRestricted
        let canSignal = showInputs && !patrol.detained && phone.equipped == .signal && !isOnLadder && currentDriver == nil
        signalButton.isHidden = !canSignal
        sight.isHidden = !canSignal
        let custodyText: String?
        if patrol.detained {
            let seconds = patrol.timeLeft(at: elapsed)
            custodyText = String(format: "Камера  %d:%02d", seconds / 60, seconds % 60)
        } else { custodyText = patrol.phaseLabel }
        custodyStatus.text = custodyText
        custodyStatus.isHidden = custodyText == nil || isUsingPanel
        let atCab = currentDriver != nil
        interact.isHidden = !showInputs || action == nil
        if let action {
            let title: String
            if resistantTrain != nil { title = "Оттеснить" }
            else if case .driver = action, atCab { title = "Управление · выход" }
            else { title = action.title }
            if interact.currentTitle != title { interact.setTitle(title, for: .normal) }
        }
        climb.isHidden = !showInputs || patrol.detained || isOnLadder || atCab || seated != nil
        descend.isHidden = !showInputs || isOnLadder || atCab || seated != nil
        let stanceTitle = stance == .standing ? "Присесть" : stance == .crouching ? "Лечь" : "Встать"
        if descend.currentTitle != stanceTitle { descend.setTitle(stanceTitle, for: .normal) }
        traction.isHidden = !showInputs || !atCab
        brake.isHidden = !showInputs || !atCab
        coast.isHidden = !showInputs || !atCab
        quickButton.isHidden = !showInputs || patrol.detained || phone.quick == nil || isOnLadder
        if quickButton.accessibilityLabel != phone.quick?.name {
            quickButton.setImage(phone.quick.flatMap { UIImage(systemName: $0.icon) }, for: .normal)
            quickButton.accessibilityLabel = phone.quick?.name
        }
        let tip: String?
        if isOnLadder { tip = "Тяни руку к перекладине · стик меняет направление" }
        else if atCab { tip = "Скорость видна в телефоне · Пульт возвращает управление" }
        else if seated != nil { tip = "Место у окна · можно достать телефон и снять пейзаж" }
        else if let action, case let .fare(station) = action { tip = "Турникет · проход \(station.fare) ₽" }
        else if let action, case let .inspector(station) = action, station.trackingPassenger { tip = "Контролёр просит билет" }
        else if case .roof = place, risk > 0.38, !roofGrip { tip = "Порывы ветра" }
        else if case .inside = place, train?.doorWarning == true { tip = "Двери закрываются" }
        else { tip = nil }
        if prompt.text != tip { prompt.text = tip }
        prompt.isHidden = tip == nil || !showInputs
        guard panel == .phone else { return }
        let force = max(0, 14 + (0.5 + 0.5 * sin(elapsed * 0.62 + feet.z * 0.01)) * 16)
        let location = abs(station.z - feet.z) < 80 ? station.name : String(format: "%.1f км от бухты", distance)
        let minute = (40 + Int(elapsed / 6)) % 60
        let hour = (16 + (40 + Int(elapsed / 6)) / 60) % 24
        phone.reading = RidePhoneState.Reading(
            location: location, distance: distance, temperature: -4 - Int(distance * 1.7),
            wind: Int(force), speed: place.train?.speedKMH ?? 0, clock: String(format: "%02d:%02d", hour, minute),
            service: train?.name,
            trains: trains.map { train in
                RidePhoneState.Service(name: train.name, type: train.type, limit: Int(train.limit), speed: train.speedKMH,
                                       location: train.isAtPlatform ? train.currentStop.name : "К станции \(train.nextStop.name)",
                                       detail: train.character, doorsOpen: train.doorsOpen)
            }
        )
    }
}

extension GameController {
    private func verifyRail09() async {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        func save(_ name: String) {
            try? viewport.snapshot().pngData()?.write(to: documents.appendingPathComponent(name + ".png"), options: .atomic)
        }
        let checkBegan = CACurrentMediaTime()
        while (elapsed < 2.3 || diagnosticSamples.isEmpty), CACurrentMediaTime() - checkBegan < 42 {
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        let warmup = CACurrentMediaTime() - checkBegan
        let modelsAtLaunch = trains.filter(\.diagnosticModelReady).count
        let firstFrame = diagnosticFirstRender.map { $0 - diagnosticLaunch } ?? -1
        let start = SCNVector3(11.25, 0.65, 43)
        feet = start
        cameraHeight = 2.27
        yaw = 0
        pitch = 0
        movement = .zero
        let preloading = CACurrentMediaTime()
        while !trains[0].diagnosticModelReady && CACurrentMediaTime() - preloading < 18 {
            try? await Task.sleep(nanoseconds: 320_000_000)
        }
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        diagnosticSamples.removeAll()
        let beginning = elapsed
        let frameCount = diagnosticFrames
        let timerStarted = CACurrentMediaTime()
        movement = CGPoint(x: 0, y: -1)
        try? await Task.sleep(nanoseconds: 10_400_000_000)
        let walked = start.z - feet.z
        let framesDuringWalk = diagnosticFrames - frameCount
        let gameTime = elapsed - beginning
        let wallTime = CACurrentMediaTime() - timerStarted
        movement = .zero
        walkingVelocity = .zero
        timer?.isPaused = true

        let allTracks = Set(trains.map(\.track))
        let allTrains = Set(trains.map(\.name))
        let platforms = [-30.45 as Float, -23.5].allSatisfy {
            world.floor(at: SCNVector3($0, 0, Stop.route[0].z)) > 0.5
        }
        let sandbox = SCNNode()
        let train = RailTrain(name: "Полюс", limit: 80, track: 7, tint: 0xA45B42, calls: [0, 1], initial: 0, dwell: 36, parent: sandbox)
        train.prepareModel()
        let origin = elapsed
        var sawTurn = false
        var sawDoor = false
        var sawAisle = false
        for index in 1...660 {
            let time = origin + Float(index) * 0.021
            train.update(0.021, time: time, player: SCNVector3(11.25, 0.65, 4))
            sawDoor = sawDoor || train.diagnosticAtDoor
            sawAisle = sawAisle || train.diagnosticInAisle
            sawTurn = sawTurn || train.diagnosticSeating
        }
        let seatedRiders = train.diagnosticSeatedCount
        let seatsUnique = train.diagnosticSeatsUnique
        let standing = RailPerson.traveler(0)
        let short = RailPerson.traveler(11)
        let medium = RailPerson.traveler(6)
        let tall = RailPerson.traveler(9)
        let people = [standing, short, medium, tall]
        let heights = Set(people.map { $0.node.scale.y }).count
        let postures = Set(people.map(\.posture)).count
        tall.seated()
        let properSeat = tall.diagnosticKneesForward
        let faces = people.allSatisfy { $0.node.childNode(withName: "faceDetail", recursively: true) != nil }

        feet = SCNVector3(12.85, 0.65, 24.9)
        cameraHeight = 2.27
        yaw = 0
        pitch = -0.035
        for (index, person) in people.enumerated() {
            let x = 11.55 + Float(index) * 0.84
            let z = 22.05 + Float(index % 2) * 0.17
            world.scene.rootNode.addChildNode(person.node)
            person.pose(at: SCNVector3(x, 0.65, z), angle: .pi - Float(index - 1) * 0.085, step: 0)
        }
        updateCamera(0.10)
        try? await Task.sleep(nanoseconds: 550_000_000)
        save("passengers")
        for person in people { person.node.removeFromParentNode() }

        feet = SCNVector3(11.25, 0.65, 43)
        cameraHeight = 2.27
        pitch = -1.12
        gaitStrength = 0.9
        step = 1.55
        movement = CGPoint(x: 0, y: -1)
        let standStep = WalkingStep(cycle: 0.28, stride: 0.5, swingHeight: 0.13, lead: 0)
        let swingStep = WalkingStep(cycle: 0.28, stride: 0.5, swingHeight: 0.13, lead: 0.5)
        updateCamera(0.10)
        let initialHeight = feet.y
        jumpButton()
        for _ in 0..<12 { updateElevation(0.016) }
        let jumped = feet.y > initialHeight + 0.20 && !isGrounded
        var steps = 0
        while !isGrounded, steps < 100 { updateElevation(0.016); steps += 1 }
        let landed = isGrounded && abs(feet.y - initialHeight) < 0.01
        updateCamera(0.10)
        try? await Task.sleep(nanoseconds: 500_000_000)
        save("first-person")

        feet = SCNVector3(-29.7, 0.65, 53)
        cameraHeight = 2.27
        movement = .zero
        yaw = -0.95
        pitch = -0.03
        graphics = .detailed
        applyQuality()
        trains.first { $0.track == -20 }?.prepareModel()
        world.update(around: feet, time: elapsed)
        updateCamera(0.10)
        try? await Task.sleep(nanoseconds: 700_000_000)
        save("west-platform")

        let performance = diagnosticSamples.map { String(format: "%.2f/%d", $0.fps, $0.slowFrames) }.joined(separator: ",")
        let passed = allTracks.count == 5 && allTrains.count == 5 && platforms && sawDoor && sawAisle && sawTurn
            && seatedRiders >= 3 && seatsUnique && heights >= 3 && postures == 4 && faces && properSeat
            && firstFrame > 0 && modelsAtLaunch < 3 && standStep.lift == 0 && swingStep.lift > 0.04 && jumped && landed && walked > 22 && !diagnosticSamples.isEmpty
        let report = """
        trains=\(allTrains.count) tracks=\(allTracks.sorted()) platforms=\(platforms)
        door=\(sawDoor) aisle=\(sawAisle) sittingTransition=\(sawTurn) seated=\(seatedRiders) uniqueSeats=\(seatsUnique)
        heights=\(heights) seatedStyles=\(postures) faces=\(faces) kneesForward=\(properSeat)
        jump=\(jumped) landing=\(landed) gaitContact=\(standStep.lift == 0) gaitLift=\(swingStep.lift)
        firstFrame=\(firstFrame) playAreaModelsAtLaunch=\(modelsAtLaunch)
        walked=\(walked) frameSamples=\(performance) warmup=\(warmup) walkFrames=\(framesDuringWalk) gameSeconds=\(gameTime) wallSeconds=\(wallTime)
        allPassed=\(passed)
        """
        try? report.write(to: documents.appendingPathComponent("rail09.txt"), atomically: true, encoding: .utf8)
    }
}
