import SpriteKit

/// The ride itself: fixed-step physics, side-view camera with parallax, tricks, combo, district life and the участковый.
@MainActor
final class GameScene: SKScene {
    private let loc: LocationInfo
    private let vehicle: VehicleInfo
    private let free: Bool
    private let terrain: Terrain
    private let district: District
    private var bike: Bike

    private let world = SKNode()
    private let cam = SKCameraNode()
    private let sky = SKSpriteNode()
    private var layers: [(node: SKNode, tiles: [SKSpriteNode], filler: SKSpriteNode, f: CGFloat, lift: CGFloat, phase: CGFloat)] = []
    private var chunks: [Int: SKNode] = [:]
    private var hud: HUD!
    private var weather: SKEmitterNode?
    private var finishSprite: SKSpriteNode?
    private var cop: Cop?
    private var panel: Panel?
    private var rng: RNG

    // Camera
    private var zoom: CGFloat = 1
    private var camPos = CGPoint.zero
    private var groundRef: CGFloat = 0
    private var shake: CGFloat = 0
    private var lastCamX: CGFloat = 0

    // Loop
    private var lastTime: TimeInterval = 0
    private var acc: CGFloat = 0
    private let dt: CGFloat = 1.0 / 120.0
    private var clock: TimeInterval = 0
    private var frozen = false
    private var over = false

    // Input
    private var touchSide: [ObjectIdentifier: Bool] = [:]   // true = gas
    private var trickHeld = false
    private var nextPose = 0

    // Wind
    private var wind: CGFloat = 0
    private var windTarget: CGFloat = 0
    private var gustTimer: CGFloat = 3

    // Tricks
    private var airTime: CGFloat = 0
    private var airRot: CGFloat = 0
    private var poseTime: CGFloat = 0
    private var wheelieTime: CGFloat = 0
    private var wheelieCounted = false
    private var groundTime: CGFloat = 0
    private var comboPoints: CGFloat = 0
    private var comboCount = 0
    private var comboLast = ""
    private var score = 0
    private var coins = 0
    private var filmedBy = Set<ObjectIdentifier>()

    // Noise / chase
    private var noise: CGFloat = 0
    private var copSpoke = false

    // Crash
    private var crashTimer: CGFloat = 0
    private var crashAnnounced = false

    override init(size: CGSize) {
        let save = Store.data
        let li = min(save.location, LocationInfo.all.count - 1)
        loc = LocationInfo.all[li]
        vehicle = VehicleInfo.all[min(save.vehicle, VehicleInfo.all.count - 1)]
        free = save.freeRide
        let seed: UInt64 = free ? UInt64(Date().timeIntervalSince1970) & 0xFFFF_FFFF : 1000 + UInt64(loc.id) * 77
        rng = RNG(seed ^ 0xABCD)
        terrain = Terrain(loc: loc, seed: seed, finishX: free ? nil : loc.length)
        district = District(terrain: terrain, seed: seed)
        bike = Bike(vehicle: vehicle, at: 160, terrain: terrain)
        super.init(size: size)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Setup

    override func didMove(to view: SKView) {
        backgroundColor = loc.palette.skyBottom
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(world)
        addChild(cam)
        camera = cam

        sky.zPosition = -100
        cam.addChild(sky)
        let pal = loc.palette
        let defs: [(SKTexture, CGFloat, CGFloat, UIColor, CGFloat)] = [
            (Art.farLayer(loc), 220, 0.15, pal.far, 60),
            (Art.houseLayer(loc), 300, 0.35, pal.houseDark, 30),
            (Art.treeLayer(loc), 220, 0.6, pal.tree.darker(0.3), 12),
            (Art.nearLayer(loc), 200, 0.85, pal.groundDark, 0),
        ]
        for (i, d) in defs.enumerated() {
            let n = SKNode()
            n.zPosition = -90 + CGFloat(i) * 5
            var tiles: [SKSpriteNode] = []
            for _ in 0..<3 {
                let s = SKSpriteNode(texture: d.0, size: CGSize(width: Art.tileW + 1, height: d.1))
                s.anchorPoint = .zero
                n.addChild(s)
                tiles.append(s)
            }
            let filler = SKSpriteNode(color: d.3, size: CGSize(width: 4000, height: 3000))
            filler.anchorPoint = CGPoint(x: 0.5, y: 1)
            filler.zPosition = -1
            n.addChild(filler)
            cam.addChild(n)
            layers.append((n, tiles, filler, d.2, d.4, 0))
        }

        world.addChild(district.layer)
        world.addChild(district.coinLayer)
        bike.node.zPosition = 8
        world.addChild(bike.node)

        if !free {
            let f = SKSpriteNode(texture: Art.finish(), size: CGSize(width: 180, height: 170))
            f.anchorPoint = CGPoint(x: 0.5, y: 0)
            f.zPosition = 4
            terrain.ensure(upTo: loc.length + 400)
            f.position = CGPoint(x: loc.length, y: terrain.ground(loc.length) - 4)
            world.addChild(f)
            finishSprite = f
        }

        hud = HUD(showProgress: !free)
        cam.addChild(hud)
        hud.pause.action = { [weak self] in self?.showPause() }
        hud.trick.onDown = { [weak self] in self?.trickDown() }
        hud.trick.onUp = { [weak self] in self?.trickUp() }

        setupWeather()
        windTarget = loc.wind * rng.r(-0.3, 0.6)
        groundRef = terrain.ground(bike.pos.x)
        camPos = CGPoint(x: bike.pos.x + size.width * 0.1, y: groundRef + size.height * 0.22)
        lastCamX = camPos.x
        cam.position = camPos
        layoutScreen()
        streamWorld()
        updateParallax()
        hud.popup(loc.name, color: UIColor(hex: 0xFFE14D), size: 30, y: 40)
        hud.popup(free ? "Свободная езда" : loc.subtitle, size: 15, y: 0)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if hud != nil { layoutScreen() }
    }

    private func layoutScreen() {
        sky.texture = Art.sky(loc, size)
        sky.size = size
        hud.layout(size: size, insets: view?.safeAreaInsets ?? .zero)
        weather?.position = CGPoint(x: 0, y: size.height / 2 + 20)
        weather?.particlePositionRange = CGVector(dx: size.width * 2.2, dy: 10)
    }

    private func setupWeather() {
        let e = SKEmitterNode()
        switch loc.weather {
        case .clear:
            return
        case .snow:
            e.particleTexture = Art.dot(3, .white)
            e.particleBirthRate = 70
            e.particleSpeed = 70
            e.particleSpeedRange = 30
            e.particleScaleRange = 0.6
            e.particleColor = .white
            e.particleAlpha = 0.9
        case .leaves:
            e.particleTexture = Art.leaf()
            e.particleBirthRate = 9
            e.particleSpeed = 60
            e.particleSpeedRange = 20
            e.particleRotationRange = .pi * 2
            e.particleRotationSpeed = 3
            e.particleColor = UIColor(hex: 0xE07A2C)
            e.particleColorBlendFactor = 1
            e.particleColorRedRange = 0.15
            e.particleColorGreenRange = 0.2
        case .dust:
            e.particleTexture = Art.dot(2, .white)
            e.particleBirthRate = 22
            e.particleSpeed = 30
            e.particleSpeedRange = 20
            e.particleColor = UIColor(hex: 0xE8D3A0)
            e.particleColorBlendFactor = 1
            e.particleAlpha = 0.5
        }
        e.particleLifetime = 9
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = 0.4
        e.zPosition = 60
        e.targetNode = world
        cam.addChild(e)
        weather = e
    }

    // MARK: Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let v = view else { return }
        for t in touches {
            touchSide[ObjectIdentifier(t)] = t.location(in: v).x > v.bounds.width / 2
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { touchSide.removeValue(forKey: ObjectIdentifier(t)) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    private var gas: Bool { touchSide.values.contains(true) }
    private var brakeDown: Bool { touchSide.values.contains(false) }

    private func trickDown() {
        trickHeld = true
        if bike.airborne && !bike.crashed { applyPose() }
    }

    private func trickUp() {
        trickHeld = false
        if !bike.crashed { bike.pose = .ride }
    }

    private func applyPose() {
        let poses: [Pose] = [.superman, .nohands, .swallow]
        bike.pose = poses[nextPose % poses.count]
        nextPose += 1
    }

    // MARK: Loop

    override func update(_ currentTime: TimeInterval) {
        if lastTime == 0 { lastTime = currentTime }
        let frame = CGFloat(min(0.1, currentTime - lastTime))
        lastTime = currentTime
        guard !frozen, !over else { return }
        acc += frame
        var n = 0
        while acc >= dt && n < 8 {
            step(dt)
            acc -= dt
            n += 1
            if over { break }
        }
        if n == 8 { acc = 0 }
        clock += TimeInterval(frame)
        bike.syncVisual(time: clock)
        updateCamera(frame)
        streamWorld()
        updateParallax()
        district.update(bikeX: bike.bodyPosition.x, scene: world)
        weather?.xAcceleration = wind * 0.25
        let progress = free ? 0 : bike.bodyPosition.x / loc.length
        hud.update(health: bike.health, noise: noise, progress: progress, windValue: wind, gas: gas, brake: brakeDown)
        hud.score.text = "\(score)"
        hud.coins.text = "● \(coins)"
        hud.copWarn.isHidden = cop == nil
        if comboCount > 0 {
            let mult = cargoMult
            hud.combo.text = "\(comboLast)  ×\(comboCount)\(mult > 1 ? " ×1.5" : "")  +\(Int(comboPoints))"
        } else {
            hud.combo.text = ""
        }
    }

    private var cargoMult: CGFloat { bike.cargo ? 1.5 : 1 }

    private func step(_ dt: CGFloat) {
        // Wind gusts.
        gustTimer -= dt
        if gustTimer <= 0 {
            gustTimer = rng.r(3, 7)
            windTarget = loc.wind * rng.r(-0.6, 1)
        }
        wind += (windTarget - wind) * min(1, 0.8 * dt)

        let wasAir = bike.airborne
        let wasCrashed = bike.crashed
        if !bike.crashed {
            bike.throttle = gas ? 1 : 0
            bike.brake = brakeDown ? 1 : 0
        }
        bike.step(dt, terrain, wind: wind)

        if bike.landingImpact > 0 {
            shake = max(shake, min(16, bike.landingImpact / 55))
            bike.landingImpact = 0
        }
        if bike.damageTaken > 0 {
            if bike.damageTaken > 4 { hud.popup("Подвеска −\(Int(bike.damageTaken))", color: UIColor(hex: 0xFF7A6B), size: 18, y: -30) }
            bike.damageTaken = 0
        }

        if bike.crashed {
            if !wasCrashed { onCrash() }
            crashTimer += dt
        } else {
            trackTricks(dt, wasAir: wasAir)
            noise += 6 * vehicle.noise * bike.throttle * dt
        }
        noise = max(0, noise - 4 * dt)

        // Coins.
        if !bike.crashed {
            let got = district.collect(at: bike.pos + bike.rot(CGPoint(x: 0, y: 22)))
            if got > 0 { coins += got }
        }

        stepCop(dt)

        if !free && !bike.crashed && bike.pos.x >= loc.length {
            finishRun()
            return
        }

        if bike.crashed && !over && (crashTimer > 2.6 || (crashTimer > 1.2 && bike.ragdollSettled)) {
            if free { respawn() } else { gameOver(title: bike.broken ? "БАЙК В ХЛАМ" : "РАЗБИЛСЯ") }
        }
    }

    private func trackTricks(_ dt: CGFloat, wasAir: Bool) {
        if bike.airborne {
            airTime += dt
            airRot += bike.omega * dt
            groundTime = 0
            if trickHeld && bike.pose == .ride && airTime > 0.08 { applyPose() }
            if bike.pose != .ride { poseTime += dt }
            return
        }
        // Just landed.
        if wasAir && airTime > 0.25 {
            land()
            if bike.crashed { return }
        }
        airTime = 0
        airRot = 0
        poseTime = 0
        groundTime += dt

        // Wheelie: rear wheel only, nose up relative to the slope.
        let rel = bike.theta - atan(terrain.slope(bike.pos.x))
        if bike.wheels[0].grounded && !bike.wheels[1].grounded && rel > 0.15 {
            wheelieTime += dt
            groundTime = 0
            if wheelieTime > 0.4 {
                comboPoints += 60 * dt
                if !wheelieCounted {
                    wheelieCounted = true
                    addTrick("ВИЛЛИ", 0)
                }
            }
        } else {
            wheelieTime = 0
            wheelieCounted = false
        }

        if comboCount > 0 && groundTime > 0.35 && wheelieTime == 0 { bankCombo() }
    }

    private func land() {
        if bike.pose != .ride {
            bike.crash(terrain)
            hud.popup("Не успел сесть!", color: UIColor(hex: 0xFF7A6B))
            return
        }
        var tricks = 0
        let full = CGFloat.pi * 2
        let flips = Int((abs(airRot) + 0.6) / full)
        if flips > 0 {
            let back = airRot > 0
            let name = back ? "САЛЬТО НАЗАД" : "САЛЬТО ВПЕРЁД"
            addTrick(flips > 1 ? "\(name) ×\(flips)" : name, CGFloat(flips * (back ? 500 : 600)))
            tricks += 1
        }
        if poseTime > 0.15 {
            addTrick("ПОЗА", 150 * poseTime)
            tricks += 1
        }
        if airTime > 0.5 {
            addTrick("ПОЛЁТ \(String(format: "%.1f", Double(airTime)))с", 100 * airTime)
            tricks += 1
        }
        if tricks > 0 {
            addTrick("ЧИСТО", 150)
            if let t = district.nearest(.tolyan, to: bike.pos.x, within: 500), !filmedBy.contains(ObjectIdentifier(t)) {
                filmedBy.insert(ObjectIdentifier(t))
                addTrick("ТОЛЯН СНЯЛ!", 200)
                Bubble.pop(Lines.praise[rng.int(Lines.praise.count)], on: district.layer, at: t.node.position + CGPoint(x: 0, y: 116))
            }
        }
        nextPose = 0
    }

    private func addTrick(_ name: String, _ pts: CGFloat) {
        comboPoints += pts
        comboCount += 1
        comboLast = name
        let color: UIColor = pts >= 500 ? UIColor(hex: 0xFFE14D) : .white
        hud.popup(pts > 0 ? "\(name) +\(Int(pts))" : name, color: color, size: 20)
    }

    private func bankCombo() {
        let total = Int(comboPoints * CGFloat(comboCount) * cargoMult)
        score += total
        noise += CGFloat(8 * comboCount) * max(0.4, vehicle.noise)
        if comboCount >= 3 {
            hud.popup("КОМБО ×\(comboCount)  +\(total)", color: UIColor(hex: 0x7CF08A), size: 26, y: 90)
        } else if total > 0 {
            hud.popup("+\(total)", color: UIColor(hex: 0x7CF08A), size: 22, y: 90)
        }
        comboPoints = 0
        comboCount = 0
        comboLast = ""
    }

    private func onCrash() {
        comboPoints = 0
        comboCount = 0
        comboLast = ""
        crashTimer = 0
        shake = max(shake, 12)
        let line = bike.broken ? "Минус байк" : Lines.crash[rng.int(Lines.crash.count)]
        Bubble.pop(line, on: world, at: bike.bodyPosition + CGPoint(x: 0, y: 70))
        if bike.broken { hud.popup("ПОДВЕСКА СЛОМАНА", color: UIColor(hex: 0xFF7A6B), size: 24) }
    }

    private func respawn() {
        let x = bike.bodyPosition.x
        var spawn = max(160, x - 250)
        if let s = terrain.spots.last(where: { $0.kind == .flat && $0.x + 40 < x }) { spawn = s.x + 40 }
        bike.node.removeFromParent()
        bike = Bike(vehicle: vehicle, at: spawn, terrain: terrain)
        bike.node.zPosition = 8
        world.addChild(bike.node)
        crashTimer = 0
        airTime = 0
        airRot = 0
        poseTime = 0
        wheelieTime = 0
        trickHeld = false
        if let c = cop, c.x > spawn - 500 {
            c.x = spawn - 700
        }
        hud.popup("Ещё разок!", size: 22)
    }

    // MARK: Участковый

    private func stepCop(_ dt: CGFloat) {
        if cop == nil && noise >= 100 && !over {
            let c = Cop(x: max(0, bike.bodyPosition.x - 700), terrain: terrain)
            c.vx = max(300, bike.vel.x)
            world.addChild(c.node)
            cop = c
            copSpoke = false
            hud.popup("УЧАСТКОВЫЙ НА ХВОСТЕ!", color: UIColor(hex: 0x8FB4FF), size: 24, y: 120)
        }
        guard let c = cop else { return }
        let target = bike.bodyPosition
        c.step(dt, targetX: target.x, targetV: bike.crashed ? 0 : bike.vel.x, terrain: terrain)
        if !copSpoke && target.x - c.x < 300 {
            copSpoke = true
            Bubble.pop(Lines.cop[rng.int(Lines.cop.count)], on: world, at: CGPoint(x: c.x, y: c.y + 90))
        }
        if c.x >= target.x - 30 {
            caught()
        } else if target.x - c.x > 1600 {
            c.node.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
            cop = nil
            noise = 30
            score += 300
            hud.popup("УШЁЛ ОТ УЧАСТКОВОГО +300", color: UIColor(hex: 0x7CF08A), size: 22, y: 120)
        }
    }

    private func caught() {
        guard let c = cop else { return }
        if free {
            let lost = coins * 3 / 10
            coins -= lost
            c.node.removeFromParent()
            cop = nil
            noise = 20
            hud.popup("Штраф: −\(lost) монет", color: UIColor(hex: 0xFF7A6B), size: 24, y: 120)
            Bubble.pop("Документики!", on: world, at: bike.bodyPosition + CGPoint(x: 0, y: 80))
        } else {
            Bubble.pop("Пройдёмте, гражданин", on: world, at: CGPoint(x: c.x, y: c.y + 90))
            gameOver(title: "ПОЙМАЛ УЧАСТКОВЫЙ")
        }
    }

    // MARK: Camera & world streaming

    private func updateCamera(_ frame: CGFloat) {
        let p = bike.bodyPosition
        let g = terrain.ground(p.x)
        groundRef += (g - groundRef) * min(1, 3 * frame)
        let height = max(0, p.y - g - 40)
        let speedT = clamp(bike.vel.x / max(1, bike.maxSpeed), 0, 1)
        let targetZoom = clamp(1 + 0.32 * speedT + min(0.3, height / 700), 1, 1.6)
        zoom += (targetZoom - zoom) * min(1, 1.6 * frame)

        let look = clamp(bike.vel.x * 0.12, -40, 90)
        let tx = p.x + size.width * 0.1 * zoom + look
        // Keep the ground in view during jumps: aim between the rider and the ground below.
        let ty = p.y * 0.6 + groundRef * 0.4 + size.height * 0.14 * zoom
        camPos.x += (tx - camPos.x) * min(1, 5 * frame)
        camPos.y += (ty - camPos.y) * min(1, 3.2 * frame)

        shake = max(0, shake - 30 * frame)
        let sx = shake > 0 ? rng.r(-shake, shake) : 0
        let sy = shake > 0 ? rng.r(-shake, shake) : 0
        cam.position = CGPoint(x: camPos.x + sx, y: camPos.y + sy)
        cam.setScale(zoom)
    }

    private func streamWorld() {
        let half = size.width * 0.5 * zoom + 200
        terrain.ensure(upTo: camPos.x + half + 2500)
        district.populate(upTo: terrain.genEnd - 300)
        let k0 = max(0, Int(floor((camPos.x - half) / Terrain.chunkW)))
        let k1 = Int(floor((camPos.x + half) / Terrain.chunkW))
        for k in k0...max(k0, k1) where chunks[k] == nil {
            let n = terrain.makeChunk(k)
            n.zPosition = 1
            world.addChild(n)
            chunks[k] = n
        }
        for (k, n) in chunks where k < k0 - 1 || k > k1 + 1 {
            n.removeFromParent()
            chunks[k] = nil
        }
    }

    private func updateParallax() {
        let dx = camPos.x - lastCamX
        lastCamX = camPos.x
        for i in layers.indices {
            let f = layers[i].f
            let s = lerp(1, 1 / zoom, f)
            let tileScreen = Art.tileW * s
            var phase = layers[i].phase + dx * f / zoom / tileScreen
            phase -= floor(phase)
            layers[i].phase = phase
            let node = layers[i].node
            // Vertical: near layers follow the ground, far layers barely move.
            let y = (groundRef + layers[i].lift - camPos.y) / zoom * (0.25 + 0.75 * f)
            node.position = CGPoint(x: 0, y: y)
            let left = -size.width / 2 - phase * tileScreen
            for (j, t) in layers[i].tiles.enumerated() {
                t.setScale(s)
                t.position = CGPoint(x: left + CGFloat(j) * tileScreen, y: 0)
            }
            layers[i].filler.position = CGPoint(x: 0, y: 1)
        }
    }

    // MARK: Pause & results

    private func showPause() {
        guard panel == nil, !over else { return }
        frozen = true
        var buttons: [(String, UIColor, () -> Void)] = [
            ("Дальше", UIColor(hex: 0x3FAE5A), { [weak self] in self?.resume() }),
            ("Заново", UIColor(hex: 0xE5A23A), { Nav.startRide() }),
        ]
        if free {
            buttons.append(("Закончить", UIColor(hex: 0xE5392F), { [weak self] in self?.endFreeRide() }))
        } else {
            buttons.append(("Меню", UIColor(hex: 0x6C7A96), { Nav.showMenu() }))
        }
        let p = Panel(size: size, title: "ПАУЗА", lines: ["Очки: \(score)", "Монеты: \(coins)"], buttons: buttons)
        cam.addChild(p)
        panel = p
    }

    private func resume() {
        panel?.removeFromParent()
        panel = nil
        frozen = false
        touchSide.removeAll()
        lastTime = 0
    }

    private func endFreeRide() {
        panel?.removeFromParent()
        panel = nil
        frozen = false
        gameOver(title: "ПОКАТАЛСЯ")
    }

    private func finishRun() {
        if comboCount > 0 { bankCombo() }
        var extra: [String] = []
        if Store.data.unlocked < LocationInfo.all.count && Store.data.unlocked == loc.id + 1 {
            Store.data.unlocked = loc.id + 2
            extra.append("Открыта: \(LocationInfo.all[loc.id + 1].name)")
        }
        showResults(title: "ФИНИШ!", extra: extra)
    }

    private func gameOver(title: String) {
        showResults(title: title, extra: [])
    }

    private func showResults(title: String, extra: [String]) {
        guard !over else { return }
        over = true
        let bonus = score / 50
        let earned = coins + bonus
        Store.data.coins += earned
        let key = Store.bestKey(location: loc.id, free: free)
        let best = max(Store.data.best[key] ?? 0, score)
        let record = score > (Store.data.best[key] ?? 0) && score > 0
        Store.data.best[key] = best
        Store.save()
        var lines = ["Очки: \(score)\(record ? "  — РЕКОРД!" : "")", "Монеты: +\(earned) (\(coins) + \(bonus) за очки)", "Лучший: \(best)"]
        lines += extra
        let p = Panel(size: size, title: title, lines: lines, buttons: [
            ("Ещё раз", UIColor(hex: 0x3FAE5A), { Nav.startRide() }),
            ("Гараж", UIColor(hex: 0xE5A23A), { Nav.showGarage() }),
            ("Меню", UIColor(hex: 0x6C7A96), { Nav.showMenu() }),
        ])
        p.alpha = 0
        cam.addChild(p)
        p.run(.sequence([.wait(forDuration: 0.6), .fadeIn(withDuration: 0.25)]))
        panel = p
    }
}
