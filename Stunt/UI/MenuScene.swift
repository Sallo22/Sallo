import SpriteKit

private let green = UIColor(hex: 0x3FAE5A)
private let orange = UIColor(hex: 0xE5A23A)
private let grey = UIColor(hex: 0x6C7A96)
private let red = UIColor(hex: 0xE5392F)
private let gold = UIColor(hex: 0xFFD54A)

/// Shared look for menu screens: sky + houses of the chosen location.
@MainActor
private func addBackdrop(to scene: SKScene, loc: LocationInfo) -> SKNode {
    let root = SKNode()
    let sky = SKSpriteNode(texture: Art.sky(loc, scene.size), size: scene.size)
    sky.zPosition = -100
    root.addChild(sky)
    let defs: [(SKTexture, CGFloat, CGFloat)] = [(Art.farLayer(loc), 220, -0.05), (Art.houseLayer(loc), 300, -0.2), (Art.nearLayer(loc), 200, -0.38)]
    for (i, d) in defs.enumerated() {
        var x = -scene.size.width / 2
        while x < scene.size.width / 2 {
            let s = SKSpriteNode(texture: d.0, size: CGSize(width: Art.tileW, height: d.1))
            s.anchorPoint = CGPoint(x: 0, y: 0)
            s.position = CGPoint(x: x, y: scene.size.height * d.2 - d.1 / 2)
            s.zPosition = -90 + CGFloat(i)
            root.addChild(s)
            x += Art.tileW
        }
    }
    let road = SKSpriteNode(color: loc.palette.road, size: CGSize(width: scene.size.width, height: scene.size.height * 0.2))
    road.anchorPoint = CGPoint(x: 0.5, y: 0)
    road.position = CGPoint(x: 0, y: -scene.size.height / 2)
    road.zPosition = -80
    root.addChild(road)
    let shade = SKSpriteNode(color: UIColor.black.withAlphaComponent(0.25), size: scene.size)
    shade.zPosition = -70
    root.addChild(shade)
    scene.addChild(root)
    return root
}

@MainActor
private func coinLabel(_ scene: SKScene) -> OutlinedLabel {
    let l = OutlinedLabel("● \(Store.data.coins)", size: 22, color: gold, align: .right)
    l.position = CGPoint(x: scene.size.width / 2 - 24, y: scene.size.height / 2 - 34)
    scene.addChild(l)
    return l
}

// MARK: - Main menu

@MainActor
final class MenuScene: SKScene {
    private var content = SKNode()

    override func didMove(to view: SKView) {
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        build()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if view != nil { build() }
    }

    private func build() {
        removeAllChildren()
        let save = Store.data
        let loc = LocationInfo.all[min(save.location, LocationInfo.all.count - 1)]
        backgroundColor = loc.palette.skyBottom
        _ = addBackdrop(to: self, loc: loc)
        content = SKNode()
        addChild(content)
        _ = coinLabel(self)

        let W = size.width, H = size.height
        let title = OutlinedLabel("СТАНТ РАЙОН", size: min(46, H * 0.11), color: UIColor(hex: 0xFFC93C))
        title.position = CGPoint(x: 0, y: H / 2 - H * 0.12)
        content.addChild(title)
        let v = VehicleInfo.all[min(save.vehicle, VehicleInfo.all.count - 1)]
        let sub = OutlinedLabel("\(SkinInfo.all[save.skin].name) на транспорте «\(v.name)»", size: 15)
        sub.position = CGPoint(x: 0, y: title.position.y - 34)
        content.addChild(sub)

        // Location cards.
        let n = CGFloat(LocationInfo.all.count)
        let cw = min(180, (W - 60) / n - 12)
        let ch = min(92, H * 0.22)
        let cy = H * 0.05
        for l in LocationInfo.all {
            let open = l.id < save.unlocked
            let selected = l.id == save.location
            let color = !open ? grey.darker(0.3) : (selected ? orange : UIColor(hex: 0x3A6EA5))
            let b = Button(open ? l.name : "🔒 " + l.name, size: CGSize(width: cw, height: ch), color: color, fontSize: min(16, cw / 9)) { [weak self] in
                guard open else { return }
                Store.data.location = l.id
                Store.save()
                self?.build()
            }
            b.position = CGPoint(x: (CGFloat(l.id) - (n - 1) / 2) * (cw + 12), y: cy)
            content.addChild(b)
            let bestRun = Store.data.best[Store.bestKey(location: l.id, free: false)] ?? 0
            let info = open ? (bestRun > 0 ? "Рекорд \(bestRun)" : "Сложность \(String(format: "%.1f", Double(l.difficulty)))")
                            : "Пройди предыдущую"
            let lab = OutlinedLabel(info, size: 12)
            lab.position = CGPoint(x: 0, y: -ch / 2 + 14)
            b.addChild(lab)
        }
        let hint = OutlinedLabel(loc.subtitle, size: 13, color: UIColor(hex: 0xDDE6FF))
        hint.position = CGPoint(x: 0, y: cy - ch / 2 - 22)
        content.addChild(hint)

        // Toggles.
        let ty = cy - ch / 2 - 62
        let freeB = Button(save.freeRide ? "Свободная езда: ДА" : "Свободная езда: НЕТ", size: CGSize(width: 220, height: 40),
                           color: save.freeRide ? green : grey, fontSize: 14) { [weak self] in
            Store.data.freeRide.toggle()
            Store.save()
            self?.build()
        }
        freeB.position = CGPoint(x: -120, y: ty)
        content.addChild(freeB)
        let cargoB = Button(save.cargo ? "Картошка в багажнике ×1.5" : "Без груза", size: CGSize(width: 220, height: 40),
                            color: save.cargo ? orange : grey, fontSize: 14) { [weak self] in
            Store.data.cargo.toggle()
            Store.save()
            self?.build()
        }
        cargoB.position = CGPoint(x: 120, y: ty)
        content.addChild(cargoB)

        let by = max(-H / 2 + 40, ty - 58)
        let garage = Button("ГАРАЖ", size: CGSize(width: 170, height: 52), color: orange, fontSize: 20) { Nav.showGarage() }
        garage.position = CGPoint(x: -100, y: by)
        content.addChild(garage)
        let go = Button("ПОЕХАЛИ!", size: CGSize(width: 190, height: 56), color: red, fontSize: 22) { Nav.startRide() }
        go.position = CGPoint(x: 105, y: by)
        content.addChild(go)
        go.run(.repeatForever(.sequence([.scale(to: 1.05, duration: 0.5), .scale(to: 1, duration: 0.5)])))

        let controls = OutlinedLabel("Право — газ, лево — тормоз/наклон, ТРЮК — держать в воздухе", size: 11, color: UIColor(hex: 0xC9D3EA))
        controls.position = CGPoint(x: 0, y: -H / 2 + 12)
        content.addChild(controls)
    }
}

// MARK: - Garage

@MainActor
final class GarageScene: SKScene {
    private enum Tab: Int, CaseIterable {
        case vehicle, upgrade, paint, sticker, skin
        var title: String {
            switch self {
            case .vehicle: return "Транспорт"
            case .upgrade: return "Прокачка"
            case .paint: return "Покраска"
            case .sticker: return "Наклейки"
            case .skin: return "Персонаж"
            }
        }
    }

    private var tab: Tab = .vehicle
    private var toast: OutlinedLabel?

    override func didMove(to view: SKView) {
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        build()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if view != nil { build() }
    }

    private func build() {
        removeAllChildren()
        let save = Store.data
        let loc = LocationInfo.all[min(save.location, LocationInfo.all.count - 1)]
        backgroundColor = loc.palette.skyBottom
        _ = addBackdrop(to: self, loc: loc)
        _ = coinLabel(self)
        let W = size.width, H = size.height

        let back = Button("◀ Меню", size: CGSize(width: 110, height: 40), color: grey, fontSize: 15) { Nav.showMenu() }
        back.position = CGPoint(x: -W / 2 + 80, y: H / 2 - 34)
        addChild(back)
        let title = OutlinedLabel("ГАРАЖ", size: 30, color: UIColor(hex: 0xFFC93C))
        title.position = CGPoint(x: 0, y: H / 2 - 36)
        addChild(title)

        let tw = min(120, (W - 40) / CGFloat(Tab.allCases.count) - 8)
        for t in Tab.allCases {
            let b = Button(t.title, size: CGSize(width: tw, height: 36), color: t == tab ? orange : UIColor(hex: 0x3A6EA5), fontSize: 13) { [weak self] in
                self?.tab = t
                self?.build()
            }
            b.position = CGPoint(x: (CGFloat(t.rawValue) - CGFloat(Tab.allCases.count - 1) / 2) * (tw + 8), y: H / 2 - 82)
            addChild(b)
        }

        // Preview of the current ride on the left.
        let preview = makePreview()
        preview.position = CGPoint(x: -W * 0.28, y: -H * 0.08)
        preview.setScale(min(1.6, H / 260))
        addChild(preview)
        let v = VehicleInfo.all[save.vehicle]
        let stats = OutlinedLabel(v.desc, size: 12, color: UIColor(hex: 0xDDE6FF))
        stats.position = CGPoint(x: -W * 0.28, y: -H / 2 + 26)
        addChild(stats)

        // Item list on the right.
        let rows = items()
        let listX = W * 0.2
        let top = H / 2 - 130
        let rowH = min(46, (top + H / 2 - 20) / CGFloat(max(1, rows.count)))
        for (i, r) in rows.enumerated() {
            let y = top - CGFloat(i) * rowH
            let name = OutlinedLabel(r.name, size: 15, align: .left)
            name.position = CGPoint(x: listX - 210, y: y)
            addChild(name)
            if let sw = r.swatch {
                let s = SKShapeNode(circleOfRadius: 10)
                s.fillColor = sw
                s.strokeColor = Art.ink
                s.lineWidth = 2
                s.position = CGPoint(x: listX - 226, y: y)
                addChild(s)
            }
            let b = Button(r.button, size: CGSize(width: 140, height: rowH - 8), color: r.color, fontSize: 13, action: r.action)
            b.position = CGPoint(x: listX + 130, y: y)
            b.enabled = r.enabled
            addChild(b)
        }
    }

    private struct Row {
        let name: String
        var swatch: UIColor? = nil
        let button: String
        let color: UIColor
        var enabled = true
        let action: () -> Void
    }

    /// Generic buy-or-equip row.
    private func ownRow(name: String, swatch: UIColor? = nil, price: Int, owned: Bool, equipped: Bool,
                        buy: @escaping () -> Void, equip: @escaping () -> Void) -> Row {
        if equipped { return Row(name: name, swatch: swatch, button: "Выбрано", color: green, enabled: false, action: {}) }
        if owned {
            return Row(name: name, swatch: swatch, button: "Выбрать", color: UIColor(hex: 0x3A6EA5)) { [weak self] in
                equip(); Store.save(); self?.build()
            }
        }
        return Row(name: name, swatch: swatch, button: "Купить ● \(price)", color: orange) { [weak self] in
            self?.purchase(price) { buy(); equip() }
        }
    }

    private func items() -> [Row] {
        let s = Store.data
        switch tab {
        case .vehicle:
            return VehicleInfo.all.map { v in
                ownRow(name: v.name, price: v.price, owned: s.ownedVehicles.contains(v.id), equipped: s.vehicle == v.id,
                       buy: { Store.data.ownedVehicles.append(v.id) }, equip: { Store.data.vehicle = v.id })
            }
        case .upgrade:
            return Upgrade.allCases.map { u in
                let lvl = Store.level(u)
                let name = "\(u.title) \(String(repeating: "■", count: lvl))\(String(repeating: "□", count: Upgrade.maxLevel - lvl)) — \(u.hint)"
                if lvl >= Upgrade.maxLevel { return Row(name: name, button: "Максимум", color: green, enabled: false, action: {}) }
                let price = Upgrade.price(level: lvl)
                return Row(name: name, button: "Улучшить ● \(price)", color: orange) { [weak self] in
                    self?.purchase(price) {
                        while Store.data.upgrades.count <= u.rawValue { Store.data.upgrades.append(0) }
                        Store.data.upgrades[u.rawValue] += 1
                    }
                }
            }
        case .paint:
            // Repainting costs 100 coins each time.
            return Paints.colors.indices.map { i in
                if s.paint == i { return Row(name: Paints.names[i], swatch: Paints.colors[i], button: "Выбрано", color: green, enabled: false, action: {}) }
                return Row(name: Paints.names[i], swatch: Paints.colors[i], button: "Покрасить ● 100", color: orange) { [weak self] in
                    self?.purchase(100) { Store.data.paint = i }
                }
            }
        case .sticker:
            var rows = [Row(name: "Без наклейки", button: s.sticker == -1 ? "Выбрано" : "Снять", color: s.sticker == -1 ? green : grey,
                            enabled: s.sticker != -1) { [weak self] in
                Store.data.sticker = -1; Store.save(); self?.build()
            }]
            rows += StickerInfo.all.map { st in
                ownRow(name: st.name, price: st.price, owned: s.ownedStickers.contains(st.id), equipped: s.sticker == st.id,
                       buy: { Store.data.ownedStickers.append(st.id) }, equip: { Store.data.sticker = st.id })
            }
            return rows
        case .skin:
            return SkinInfo.all.map { k in
                ownRow(name: k.name, price: k.price, owned: s.ownedSkins.contains(k.id), equipped: s.skin == k.id,
                       buy: { Store.data.ownedSkins.append(k.id) }, equip: { Store.data.skin = k.id })
            }
        }
    }

    private func purchase(_ price: Int, _ apply: () -> Void) {
        guard Store.data.coins >= price else {
            flash("Не хватает монет: нужно \(price)")
            return
        }
        Store.data.coins -= price
        apply()
        Store.save()
        build()
        flash("Готово!")
    }

    private func flash(_ text: String) {
        toast?.removeFromParent()
        let l = OutlinedLabel(text, size: 20, color: UIColor(hex: 0xFFE14D))
        l.position = CGPoint(x: 0, y: -size.height / 2 + 60)
        l.zPosition = 50
        addChild(l)
        l.run(.sequence([.wait(forDuration: 1.4), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        toast = l
    }

    private func makePreview() -> SKNode {
        let s = Store.data
        let v = VehicleInfo.all[s.vehicle]
        let root = SKNode()
        let ground = SKShapeNode(rectOf: CGSize(width: 220, height: 8), cornerRadius: 4)
        ground.fillColor = Art.ink.withAlphaComponent(0.35)
        ground.strokeColor = .clear
        ground.position = CGPoint(x: 0, y: -4 - 20 - v.wheelR - 4)
        root.addChild(ground)
        for sx: CGFloat in [-1, 1] {
            let w = SKSpriteNode(texture: Art.wheel(v))
            w.position = CGPoint(x: sx * v.wheelBase / 2, y: -4 - 20)
            w.zPosition = 1
            root.addChild(w)
        }
        let frame = SKSpriteNode(texture: Art.bike(v, paint: s.paint, sticker: s.sticker))
        frame.anchorPoint = Art.bikeAnchor()
        frame.zPosition = 2
        root.addChild(frame)
        let rider = SKSpriteNode(texture: Art.rider(skin: s.skin, pose: .ride, standing: v.standing))
        rider.anchorPoint = Art.riderAnchor()
        rider.position = v.standing ? CGPoint(x: -2, y: 24) : CGPoint(x: -10, y: 19)
        rider.zPosition = 3
        root.addChild(rider)
        root.run(.repeatForever(.sequence([.moveBy(x: 0, y: 3, duration: 0.6), .moveBy(x: 0, y: -3, duration: 0.6)])))
        return root
    }
}
