import SpriteKit

enum Lines {
    static let babushka = ["Куда прёшь, окаянный!", "Шапку надень!", "Я участковому позвоню!", "Ой, убьётся же!",
                           "В наше время на санках катались!", "Тише, внуки спят!", "Хулиган!", "Голубей распугал!"]
    static let tolyan = ["Снимаю! Давай сальтуху!", "Это в тренды!", "Братан, ещё дубль!", "Мотор!"]
    static let praise = ["Красава!", "Жёстко!", "Вот это да!", "Легенда района!"]
    static let crash = ["Живой?", "Ну ты дал…", "Скорую?", "Это было больно", "Минус байк"]
    static let cop = ["Стоять! Нарушаем?", "Документики!", "Шумим, гражданин?", "А ну к обочине!"]
}

/// Speech bubble in the cartoon style.
@MainActor
enum Bubble {
    static func make(_ text: String, size: CGFloat = 13) -> SKNode {
        let label = SKLabelNode(text: text)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = size
        label.fontColor = Art.ink
        label.verticalAlignmentMode = .center
        let w = label.frame.width + 18, h = size + 14
        let box = SKShapeNode(path: Art.rr(CGRect(x: -w / 2, y: -h / 2, width: w, height: h), h / 2))
        box.fillColor = .white
        box.strokeColor = Art.ink
        box.lineWidth = 2.5
        let tail = SKShapeNode(path: Art.poly([CGPoint(x: -6, y: -h / 2 + 1), CGPoint(x: 2, y: -h / 2 - 9), CGPoint(x: 6, y: -h / 2 + 1)]))
        tail.fillColor = .white
        tail.strokeColor = Art.ink
        tail.lineWidth = 2.5
        let cover = SKShapeNode(rect: CGRect(x: -5, y: -h / 2, width: 10, height: 3))
        cover.fillColor = .white
        cover.strokeColor = .clear
        let n = SKNode()
        n.addChild(tail)
        n.addChild(box)
        n.addChild(cover)
        n.addChild(label)
        return n
    }

    static func pop(_ text: String, on parent: SKNode, at p: CGPoint, life: TimeInterval = 2.2) {
        let b = make(text)
        b.position = p
        b.setScale(0.2)
        b.zPosition = 40
        parent.addChild(b)
        b.run(.sequence([.scale(to: 1, duration: 0.15), .wait(forDuration: life), .fadeOut(withDuration: 0.3), .removeFromParent()]))
    }
}

// MARK: - NPCs

@MainActor
final class District {
    enum Kind { case babushka, tolyan, pigeons }

    final class NPC {
        let kind: Kind
        let x: CGFloat
        let node: SKNode
        var spoke = false
        var birds: [(SKSpriteNode, CGPoint)] = []
        var scared = false
        init(kind: Kind, x: CGFloat, node: SKNode) { self.kind = kind; self.x = x; self.node = node }
    }

    let layer = SKNode()
    let coinLayer = SKNode()
    private(set) var npcs: [NPC] = []
    private var coins: [SKSpriteNode] = []
    private var spotIndex = 0
    private var rng: RNG
    private let terrain: Terrain

    init(terrain: Terrain, seed: UInt64) {
        self.terrain = terrain
        rng = RNG(seed ^ 0xD15)
        layer.zPosition = 5
        coinLayer.zPosition = 6
    }

    /// Populate flat spots and kickers that the terrain has generated so far.
    func populate(upTo x: CGFloat) {
        while spotIndex < terrain.spots.count {
            let s = terrain.spots[spotIndex]
            if s.x > x { break }
            spotIndex += 1
            if s.x < 600 { continue }
            switch s.kind {
            case .flat where s.length >= 220:
                let px = s.x + s.length * rng.r(0.3, 0.7)
                let roll = rng.f()
                if roll < 0.38 { spawn(.babushka, px) }
                else if roll < 0.62 { spawn(.tolyan, px) }
                else if roll < 0.9 { spawn(.pigeons, px) }
                coinRow(from: s.x + 40, count: 3 + rng.int(3))
            case .kicker:
                coinArc(from: s.x, height: s.height)
            default:
                break
            }
        }
    }

    private func spawn(_ kind: Kind, _ x: CGFloat) {
        let gy = terrain.ground(x)
        let n = SKNode()
        n.position = CGPoint(x: x, y: gy)
        switch kind {
        case .babushka:
            let s = SKSpriteNode(texture: Art.babushka())
            s.anchorPoint = CGPoint(x: 0.5, y: 0)
            s.position = CGPoint(x: 0, y: -2)
            s.zPosition = -3
            n.addChild(s)
        case .tolyan:
            let s = SKSpriteNode(texture: Art.tolyan())
            s.anchorPoint = CGPoint(x: 0.5, y: 0.08)
            s.zPosition = -3
            n.addChild(s)
            let rec = SKShapeNode(circleOfRadius: 3)
            rec.fillColor = UIColor(hex: 0xE5392F)
            rec.strokeColor = .clear
            rec.position = CGPoint(x: 0, y: 92)
            rec.run(.repeatForever(.sequence([.fadeOut(withDuration: 0.4), .fadeIn(withDuration: 0.4)])))
            n.addChild(rec)
        case .pigeons:
            break
        }
        let npc = NPC(kind: kind, x: x, node: n)
        if kind == .pigeons {
            for _ in 0..<(3 + rng.int(3)) {
                let s = SKSpriteNode(texture: Art.pigeon(0))
                s.anchorPoint = CGPoint(x: 0.5, y: 0)
                s.position = CGPoint(x: rng.r(-60, 60), y: 0)
                s.xScale = rng.chance(0.5) ? 1 : -1
                s.zPosition = 3
                s.run(.repeatForever(.sequence([.wait(forDuration: Double(rng.r(0.5, 1.6))),
                                                .moveBy(x: 0, y: -2, duration: 0.08), .moveBy(x: 0, y: 2, duration: 0.08)])))
                n.addChild(s)
                npc.birds.append((s, CGPoint(x: rng.r(-120, 220), y: rng.r(180, 300))))
            }
        }
        layer.addChild(n)
        npcs.append(npc)
    }

    private func coin(_ p: CGPoint) {
        let s = SKSpriteNode(texture: Art.coin())
        s.position = p
        s.run(.repeatForever(.sequence([.scaleX(to: 0.3, duration: 0.35), .scaleX(to: 1, duration: 0.35)])))
        coinLayer.addChild(s)
        coins.append(s)
    }

    private func coinRow(from x: CGFloat, count: Int) {
        for i in 0..<count {
            let cx = x + CGFloat(i) * 34
            coin(CGPoint(x: cx, y: terrain.ground(cx) + 30))
        }
    }

    private func coinArc(from x: CGFloat, height: CGFloat) {
        let base = terrain.ground(x)
        for i in 0..<5 {
            let u = CGFloat(i) / 4
            coin(CGPoint(x: x + 30 + u * 220, y: base + 50 + sin(u * .pi) * (60 + height)))
        }
    }

    /// Returns how many coins were collected this frame.
    func collect(at p: CGPoint) -> Int {
        var got = 0
        coins.removeAll { c in
            if abs(c.position.x - p.x) < 34 && abs(c.position.y - p.y) < 44 {
                got += 1
                c.removeAllActions()
                c.run(.sequence([.group([.moveBy(x: 0, y: 40, duration: 0.25), .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
                return true
            }
            return false
        }
        return got
    }

    func nearest(_ kind: Kind, to x: CGFloat, within d: CGFloat) -> NPC? {
        npcs.first { $0.kind == kind && abs($0.x - x) < d }
    }

    func update(bikeX: CGFloat, scene: SKNode) {
        for npc in npcs {
            let d = npc.x - bikeX
            switch npc.kind {
            case .babushka:
                if !npc.spoke && d < 260 && d > -40 {
                    npc.spoke = true
                    Bubble.pop(rng.pick(Lines.babushka), on: layer, at: npc.node.position + CGPoint(x: 0, y: 112))
                }
            case .tolyan:
                if !npc.spoke && d < 360 && d > 0 {
                    npc.spoke = true
                    Bubble.pop(rng.pick(Lines.tolyan), on: layer, at: npc.node.position + CGPoint(x: 0, y: 116))
                }
            case .pigeons:
                if !npc.scared && abs(d) < 180 {
                    npc.scared = true
                    for (s, dir) in npc.birds {
                        s.removeAllActions()
                        s.texture = Art.pigeon(1)
                        s.xScale = dir.x < 0 ? -1 : 1
                        let flap = SKAction.repeatForever(.animate(with: [Art.pigeon(1), Art.pigeon(0)], timePerFrame: 0.08))
                        s.run(flap)
                        s.run(.sequence([.moveBy(x: dir.x, y: dir.y, duration: 1.6), .removeFromParent()]))
                    }
                }
            }
        }
        // Despawn far behind.
        npcs.removeAll { npc in
            if npc.x < bikeX - 1600 { npc.node.removeFromParent(); return true }
            return false
        }
        coins.removeAll { c in
            if c.position.x < bikeX - 1600 { c.removeFromParent(); return true }
            return false
        }
    }
}

// MARK: - Участковый

@MainActor
final class Cop {
    let node = SKNode()
    var x: CGFloat
    var y: CGFloat = 0
    var vx: CGFloat = 0
    private let light = SKShapeNode(circleOfRadius: 5)
    private var t: CGFloat = 0
    private var wheels: [SKSpriteNode] = []

    init(x: CGFloat, terrain: Terrain) {
        self.x = x
        let v = VehicleInfo.all[1]
        let moped = SKSpriteNode(texture: Art.copMoped())
        moped.anchorPoint = Art.bikeAnchor()
        moped.zPosition = 2
        let rider = SKSpriteNode(texture: Art.cop())
        rider.anchorPoint = Art.riderAnchor()
        rider.position = CGPoint(x: -10, y: 19)
        rider.zPosition = 3
        for sx in [-v.wheelBase / 2, v.wheelBase / 2] {
            let w = SKSpriteNode(texture: Art.wheel(v))
            w.position = CGPoint(x: sx, y: -17)
            w.zPosition = 1
            node.addChild(w)
            wheels.append(w)
        }
        light.fillColor = UIColor(hex: 0x3E6FE0)
        light.strokeColor = Art.ink
        light.lineWidth = 1.5
        light.position = CGPoint(x: -26, y: 30)
        light.zPosition = 4
        node.addChild(moped)
        node.addChild(rider)
        node.addChild(light)
        node.zPosition = 7
        y = terrain.ground(x) + v.wheelR + 17
        sync(terrain)
    }

    func step(_ dt: CGFloat, targetX: CGFloat, targetV: CGFloat, terrain: Terrain) {
        let want = clamp(max(targetV + 60, 300), 300, 650)
        vx += (want - vx) * min(1, 2 * dt)
        x += vx * dt
        t += dt
        for w in wheels { w.zRotation -= vx / 15 * dt }
        light.fillColor = Int(t * 6) % 2 == 0 ? UIColor(hex: 0x3E6FE0) : UIColor(hex: 0xE5392F)
        sync(terrain)
    }

    private func sync(_ terrain: Terrain) {
        let v = VehicleInfo.all[1]
        y = terrain.ground(x) + v.wheelR + 17
        node.position = CGPoint(x: x, y: y)
        node.zRotation = atan(terrain.slope(x))
    }
}
