import SceneKit
import UIKit
import simd

/// Игровой экран: сцена, цикл обновления, HUD, пауза и сохранения.
final class GameController: UIViewController {
    private(set) var state: CampaignState
    private let onExit: () -> Void
    private let scnView = SCNView()
    private let scene = SCNScene()
    private var world: WorldStreamer!
    private var builder: Builder!
    private var atmosphere: Atmosphere!
    private let player = PlayerController()
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var autosaveTimer: Float = 0
    private var frameTimes: [Float] = []
    private var focused: Interactable?
    private var paused = false
    private var objectiveStep = 0

    private let controls = TouchControls()
    private let objectiveLabel = styledLabel(14, weight: .semibold)
    private let infoLabel = styledLabel(12)
    private let promptLabel = styledLabel(15, weight: .semibold)
    private let toastLabel = styledLabel(15, weight: .semibold)
    private let crosshair = UIView()
    private var runButton: RoundButton!
    private var crouchButton: RoundButton!
    private var actionButton: RoundButton!
    private var pauseView: UIView?

    init(state: CampaignState, onExit: @escaping () -> Void) {
        self.state = state
        self.onExit = onExit
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    var faction: Faction { Faction.of(state.faction) }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let settings = Settings.current
        scnView.frame = view.bounds
        scnView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scnView.scene = scene
        scnView.antialiasingMode = settings.quality == 2 ? .multisampling4X : (settings.quality == 1 ? .multisampling2X : .none)
        scnView.preferredFramesPerSecond = settings.fps60 ? 60 : 30
        scnView.isPlaying = true
        scnView.contentScaleFactor = settings.quality == 0 ? 1.5 : (settings.quality == 1 ? 2 : UIScreen.main.scale)
        view.addSubview(scnView)

        world = WorldStreamer(seed: state.seed)
        world.radius = settings.quality == 0 ? 2 : (settings.quality == 1 ? 3 : 4)
        CampLayout.reserve(field: world.field)
        scene.rootNode.addChildNode(world.root)
        let structures = SCNNode(); structures.name = "structures"
        scene.rootNode.addChildNode(structures)
        builder = Builder(root: structures, field: world.field, faction: faction)
        CampLayout.build(builder)
        atmosphere = Atmosphere(scene: scene, seed: state.seed, quality: settings.quality)
        scene.fogDensityExponent = 1.4

        scene.rootNode.addChildNode(player.body)
        scnView.pointOfView = player.camera
        if state.playerX == 0 && state.playerZ == 0 {
            player.position = SIMD3(-3, world.groundHeight(-3, 6), 6)
            player.yaw = 0
        } else {
            player.position = SIMD3(state.playerX, state.playerY, state.playerZ)
            player.yaw = state.playerYaw
        }
        world.update(around: player.position, budget: 400)
        player.update(dt: 0, ground: world.groundHeight, colliders: builder.colliders)

        buildHUD()
        updateObjective(initial: true)
        NotificationCenter.default.addObserver(self, selector: #selector(autosave), name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        link = CADisplayLink(target: self, selector: #selector(tick))
        let fps: Float = Settings.current.fps60 ? 60 : 30
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
        link?.add(to: .main, forMode: .common)
        toast("\(faction.baseName). День \(state.day). Сложность: \(state.difficulty.title)")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        link?.invalidate(); link = nil
    }

    // MARK: HUD

    private func buildHUD() {
        controls.frame = view.bounds
        controls.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controls.onMove = { [weak self] v in self?.player.move = v }
        controls.onLook = { [weak self] d in
            guard let self, !self.paused else { return }
            let s = Settings.current.lookSensitivity * 0.0045
            self.player.yaw -= Float(d.x) * s
            self.player.pitch = clampf(self.player.pitch - Float(d.y) * s * (Settings.current.invertY ? -1 : 1), -1.35, 1.35)
        }
        view.addSubview(controls)

        crosshair.bounds = CGRect(x: 0, y: 0, width: 6, height: 6)
        crosshair.layer.cornerRadius = 3
        crosshair.backgroundColor = UIColor(white: 1, alpha: 0.8)
        crosshair.isUserInteractionEnabled = false
        view.addSubview(crosshair)

        for l in [objectiveLabel, infoLabel, promptLabel, toastLabel] { l.isUserInteractionEnabled = false; view.addSubview(l) }
        promptLabel.textAlignment = .center
        toastLabel.textAlignment = .center
        toastLabel.alpha = 0

        let tint = faction.accent
        runButton = RoundButton("Бег", size: 64, tint: tint) { [weak self] in
            guard let self else { return }
            self.player.running.toggle(); if self.player.running { self.player.crouching = false }
            self.syncButtons()
        }
        crouchButton = RoundButton("Присед", size: 64, tint: tint) { [weak self] in self?.player.toggleCrouch(); self?.syncButtons() }
        actionButton = RoundButton("Действие", size: 78, tint: tint) { [weak self] in self?.interact() }
        let jump = RoundButton("Прыжок", size: 78, tint: tint) { [weak self] in self?.player.jump() }
        let tablet = RoundButton("Планшет", size: 60, tint: tint) { [weak self] in self?.openTablet() }
        let pause = RoundButton("II", size: 46, tint: tint) { [weak self] in self?.showPause() }
        for (i, b) in [runButton!, crouchButton!, actionButton!, jump, tablet, pause].enumerated() { b.tag = 100 + i; view.addSubview(b) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets
        let w = view.bounds.width, h = view.bounds.height
        let right = w - max(safe.right, 16) - 8
        crosshair.center = CGPoint(x: w / 2, y: h / 2)
        objectiveLabel.frame = CGRect(x: max(safe.left, 16) + 4, y: 12, width: w * 0.45, height: 44)
        infoLabel.frame = CGRect(x: max(safe.left, 16) + 4, y: 54, width: w * 0.45, height: 40)
        promptLabel.frame = CGRect(x: w * 0.25, y: h / 2 + 30, width: w * 0.5, height: 24)
        toastLabel.frame = CGRect(x: w * 0.15, y: h * 0.22, width: w * 0.7, height: 50)
        func place(_ tag: Int, _ x: CGFloat, _ y: CGFloat) { view.viewWithTag(tag)?.center = CGPoint(x: x, y: y) }
        place(103, right - 40, h - 60)          // прыжок
        place(102, right - 128, h - 48)         // действие
        place(101, right - 40, h - 150)         // присед
        place(100, right - 118, h - 132)        // бег
        place(104, right - 36, 90)              // планшет
        place(105, right - 28, 34)              // пауза
    }

    private func syncButtons() { runButton.isOn = player.running; crouchButton.isOn = player.crouching }

    func toast(_ text: String) {
        toastLabel.text = text
        toastLabel.layer.removeAllAnimations()
        toastLabel.alpha = 1
        UIView.animate(withDuration: 0.6, delay: 3.2, options: [], animations: { self.toastLabel.alpha = 0 })
    }

    // MARK: Цикл

    @objc private func tick(_ l: CADisplayLink) {
        let now = l.timestamp
        let dt = lastTime == 0 ? 1 / 30 : Float(min(0.1, now - lastTime))
        lastTime = now
        guard !paused else { return }
        frameTimes.append(dt); if frameTimes.count > 60 { frameTimes.removeFirst() }

        player.update(dt: dt, ground: world.groundHeight, colliders: builder.colliders)
        if player.stamina <= 0.02 && runButton.isOn { syncButtons() }
        world.update(around: player.position)
        state.timeOfDay += dt / 60
        if state.timeOfDay >= 24 { state.timeOfDay -= 24; state.day += 1; toast("Наступил день \(state.day)") }
        atmosphere.update(scene: scene, hour: state.timeOfDay, dt: dt, focus: player.position)

        focused = builder.interactables
            .filter { simd_distance($0.position, player.position + SIMD3(0, 1.2, 0)) < 2.4 }
            .min { simd_distance($0.position, player.position) < simd_distance($1.position, player.position) }
        promptLabel.text = focused?.prompt
        actionButton.alpha = focused == nil ? 0.45 : 1

        updateObjective()
        let avg = frameTimes.reduce(0, +) / Float(max(1, frameTimes.count))
        let hh = Int(state.timeOfDay), mm = Int((state.timeOfDay - Float(hh)) * 60)
        infoLabel.text = String(format: "День %d · %02d:%02d · %@ · %@\n%@ · выносливость %d%% · %.0f к/с", state.day, hh, mm,
                                atmosphere.weather.title, faction.ranks[state.rankIndex],
                                faction.name, Int(player.stamina * 100), 1 / max(avg, 0.001))

        autosaveTimer += dt
        if autosaveTimer > 120 { autosave() }
    }

    private func interact() {
        guard let f = focused else { return }
        f.action(f)
    }

    // MARK: Цели

    private let objectives: [(String, SIMD2<Float>, Float)] = [
        ("Зайдите в штаб и осмотритесь.", SIMD2(0, -17), 3.5),
        ("Проверьте склад на востоке лагеря.", SIMD2(20, 1), 4.5),
        ("Загляните в медпункт на юге.", SIMD2(4, 17.5), 3),
        ("Поднимитесь на холм за пределами лагеря и осмотрите местность.", SIMD2(0, 0), -60)
    ]

    private func updateObjective(initial: Bool = false) {
        if objectiveStep < objectives.count {
            let (text, target, r) = objectives[objectiveStep]
            let d = simd_length(SIMD2(player.position.x, player.position.z) - target)
            let done = r > 0 ? d < r : d > -r
            if done && !initial {
                objectiveStep += 1
                toast("Задача выполнена")
                state.reputation += 5
            } else {
                state.objective = text
            }
        } else {
            state.objective = "Свободное исследование. Планшет и экономика — следующий этап разработки."
        }
        objectiveLabel.text = "ЗАДАЧА: " + state.objective
    }

    // MARK: Сохранения и пауза

    private func syncState() {
        state.playerX = player.position.x; state.playerY = player.position.y
        state.playerZ = player.position.z; state.playerYaw = player.yaw
    }

    @objc func autosave() {
        autosaveTimer = 0
        syncState()
        SaveStore.save(state, slot: "autosave")
    }

    private func openTablet() {
        syncState()
        let t = TabletController(state: state, field: world.field, playerPos: player.position) { [weak self] in self?.paused = false }
        paused = true
        t.modalPresentationStyle = .overFullScreen
        present(t, animated: true)
    }

    private func showPause() {
        guard pauseView == nil else { return }
        paused = true
        let v = UIView(frame: view.bounds)
        v.backgroundColor = UIColor(white: 0, alpha: 0.6)
        let stack = UIStackView(); stack.axis = .vertical; stack.spacing = 10; stack.alignment = .fill
        let title = styledLabel(22, weight: .bold); title.text = "Пауза"; title.textAlignment = .center
        stack.addArrangedSubview(title)
        func add(_ t: String, _ a: @escaping () -> Void) {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal); b.setTitleColor(.white, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
            b.backgroundColor = faction.primary.withAlphaComponent(0.9); b.layer.cornerRadius = 10
            b.heightAnchor.constraint(equalToConstant: 42).isActive = true
            b.addAction(UIAction { _ in a() }, for: .touchUpInside)
            stack.addArrangedSubview(b)
        }
        add("Продолжить") { [weak self] in self?.closePause() }
        for slot in 1...3 {
            add("Сохранить в слот \(slot)") { [weak self] in
                guard let self else { return }
                self.syncState()
                self.toast(SaveStore.save(self.state, slot: "slot\(slot)") ? "Сохранено в слот \(slot)" : "Ошибка сохранения")
                self.closePause()
            }
        }
        add("Выйти в главное меню") { [weak self] in
            guard let self else { return }
            self.autosave(); self.link?.invalidate(); self.onExit()
        }
        stack.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(stack)
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: v.centerXAnchor),
                                     stack.centerYAnchor.constraint(equalTo: v.centerYAnchor),
                                     stack.widthAnchor.constraint(equalToConstant: 300)])
        view.addSubview(v); pauseView = v
    }

    private func closePause() { pauseView?.removeFromSuperview(); pauseView = nil; paused = false; lastTime = 0 }
}
