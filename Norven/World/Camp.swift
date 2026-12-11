import SceneKit
import simd

/// Объект, с которым можно взаимодействовать кнопкой «Действие».
final class Interactable {
    let position: SIMD3<Float>
    var prompt: String
    let action: (Interactable) -> Void
    init(position: SIMD3<Float>, prompt: String, action: @escaping (Interactable) -> Void) {
        self.position = position; self.prompt = prompt; self.action = action
    }
}

/// Строит здания с дверными проёмами, интерьерами и коллайдерами.
final class Builder {
    let root: SCNNode
    let field: TerrainField
    let faction: Faction
    var colliders: [Collider] = []
    var interactables: [Interactable] = []
    private let wall: SCNMaterial, trim: SCNMaterial, roof: SCNMaterial, floor: SCNMaterial, wood: SCNMaterial, metal: SCNMaterial

    init(root: SCNNode, field: TerrainField, faction: Faction) {
        self.root = root; self.field = field; self.faction = faction
        let norven = faction.id == .norven
        wall = Mat.pbr(norven ? UIColor(hex: 0x8E959A) : UIColor(hex: 0xD8C39A), roughness: 0.9)
        trim = Mat.pbr(faction.primary, roughness: 0.7)
        roof = Mat.pbr(norven ? UIColor(hex: 0x2F3A40) : UIColor(hex: 0x9A4A2E), roughness: 0.8)
        floor = Mat.pbr(UIColor(hex: 0x6B5A48), roughness: 0.9)
        wood = Mat.pbr(UIColor(hex: 0x7A5634), roughness: 0.85)
        metal = Mat.pbr(UIColor(hex: 0x5C6266), roughness: 0.45, metal: 0.7)
    }

    @discardableResult
    func box(_ center: SIMD3<Float>, _ size: SIMD3<Float>, _ m: SCNMaterial, parent: SCNNode? = nil, collide: Bool = true, chamfer: CGFloat = 0.02) -> SCNNode {
        let g = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: chamfer)
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.simdPosition = center
        (parent ?? root).addChildNode(n)
        if collide { colliders.append(Collider(min: center - size / 2, max: center + size / 2)) }
        return n
    }

    /// Прямоугольное здание: дверь в середине южной стены (+z), окна, двускатная крыша, пол.
    func building(name: String, at c: SIMD2<Float>, width w: Float, depth d: Float, height h: Float = 3.4) {
        let base = field.height(c.x, c.y) + 0.15
        let t: Float = 0.3, doorW: Float = 1.5, doorH: Float = 2.3
        let y = base + h / 2
        // Фундамент и пол.
        box(SIMD3(c.x, base - 0.5, c.y), SIMD3(w + 0.4, 1.0, d + 0.4), trim, collide: false)
        box(SIMD3(c.x, base + 0.02, c.y), SIMD3(w - 0.1, 0.04, d - 0.1), floor, collide: false)
        // Стены.
        box(SIMD3(c.x, y, c.y - d / 2), SIMD3(w, h, t), wall)
        box(SIMD3(c.x - w / 2, y, c.y), SIMD3(t, h, d), wall)
        box(SIMD3(c.x + w / 2, y, c.y), SIMD3(t, h, d), wall)
        let side = (w - doorW) / 2
        box(SIMD3(c.x - doorW / 2 - side / 2, y, c.y + d / 2), SIMD3(side, h, t), wall)
        box(SIMD3(c.x + doorW / 2 + side / 2, y, c.y + d / 2), SIMD3(side, h, t), wall)
        box(SIMD3(c.x, base + doorH + (h - doorH) / 2, c.y + d / 2), SIMD3(doorW, h - doorH, t), wall, collide: false)
        // Цокольная полоса цвета стороны.
        box(SIMD3(c.x, base + 0.35, c.y - d / 2 - 0.17), SIMD3(w + 0.04, 0.7, 0.05), trim, collide: false)
        // Окна (тёмное стекло с рамой).
        let glass = Mat.pbr(UIColor(hex: 0x1C2630), roughness: 0.1, metal: 0.3)
        var wx = c.x - w / 2 + 1.6
        while wx < c.x + w / 2 - 1.2 {
            if abs(wx - c.x) > 1.6 {
                box(SIMD3(wx, base + 1.7, c.y + d / 2 + 0.16), SIMD3(1.1, 1.0, 0.04), glass, collide: false)
                box(SIMD3(wx, base + 1.15, c.y + d / 2 + 0.2), SIMD3(1.3, 0.08, 0.12), trim, collide: false)
            }
            box(SIMD3(wx, base + 1.7, c.y - d / 2 - 0.16), SIMD3(1.1, 1.0, 0.04), glass, collide: false)
            wx += 3.2
        }
        // Двускатная крыша.
        let slope: Float = 0.5, half = d / 2 + 0.5
        let len = half / cos(slope)
        for s: Float in [-1, 1] {
            let r = box(SIMD3(c.x, base + h + sin(slope) * len / 2, c.y + s * half / 2), SIMD3(w + 0.8, 0.14, len), roof, collide: false)
            r.simdEulerAngles.x = s * slope
        }
        // Фронтоны.
        let gable = SCNShape(path: {
            let p = UIBezierPath(); p.move(to: CGPoint(x: -CGFloat(d / 2), y: 0))
            p.addLine(to: CGPoint(x: CGFloat(d / 2), y: 0)); p.addLine(to: CGPoint(x: 0, y: CGFloat(tan(slope) * d / 2))); p.close(); return p
        }(), extrusionDepth: 0.25)
        gable.materials = [wall]
        for s: Float in [-1, 1] {
            let g = SCNNode(geometry: gable)
            g.simdPosition = SIMD3(c.x + s * w / 2, base + h, c.y)
            g.simdEulerAngles.y = .pi / 2
            root.addChildNode(g)
        }
        // Дверь на петлях.
        let pivot = SCNNode()
        pivot.simdPosition = SIMD3(c.x - doorW / 2, base, c.y + d / 2)
        root.addChildNode(pivot)
        box(SIMD3(doorW / 2, doorH / 2, 0), SIMD3(doorW - 0.05, doorH - 0.04, 0.07), wood, parent: pivot, collide: false)
        box(SIMD3(doorW - 0.2, 1.05, 0.08), SIMD3(0.1, 0.04, 0.06), metal, parent: pivot, collide: false)
        let doorIndex = colliders.count
        colliders.append(Collider(min: SIMD3(c.x - doorW / 2, base, c.y + d / 2 - 0.06), max: SIMD3(c.x + doorW / 2, base + doorH, c.y + d / 2 + 0.06)))
        let closed = colliders[doorIndex]
        var isOpen = false
        let door = Interactable(position: SIMD3(c.x, base + 1.2, c.y + d / 2), prompt: "Открыть дверь: \(name)") { [weak self] it in
            guard let self else { return }
            isOpen.toggle()
            pivot.runAction(.rotateTo(x: 0, y: isOpen ? -1.65 : 0, z: 0, duration: 0.35, usesShortestUnitArc: true))
            self.colliders[doorIndex] = isOpen ? Collider(min: .zero, max: .zero) : closed
            it.prompt = (isOpen ? "Закрыть дверь: " : "Открыть дверь: ") + name
        }
        interactables.append(door)
        // Табличка.
        let label = SCNText(string: name, extrusionDepth: 0.02)
        label.font = UIFont.systemFont(ofSize: 0.3, weight: .bold); label.flatness = 0.01
        label.materials = [Mat.pbr(faction.secondary, roughness: 0.6)]
        let ln = SCNNode(geometry: label)
        let (mn, mx) = ln.boundingBox
        ln.simdPosition = SIMD3(c.x - Float(mx.x - mn.x) / 2, base + doorH + 0.25, c.y + d / 2 + 0.17)
        root.addChildNode(ln)
        // Плита-подложка таблички.
        box(SIMD3(c.x, base + doorH + 0.42, c.y + d / 2 + 0.16), SIMD3(Float(mx.x - mn.x) + 0.3, 0.5, 0.03), trim, collide: false)
    }

    func furniture(table at: SIMD3<Float>) {
        box(at + SIMD3(0, 0.76, 0), SIMD3(1.6, 0.06, 0.8), wood)
        for sx: Float in [-0.72, 0.72] { for sz: Float in [-0.33, 0.33] {
            box(at + SIMD3(sx, 0.37, sz), SIMD3(0.06, 0.74, 0.06), wood, collide: false)
        } }
    }

    func crate(_ at: SIMD3<Float>, size: Float = 0.9) {
        let n = box(at + SIMD3(0, size / 2, 0), SIMD3(repeating: size), wood, chamfer: 0.04)
        box(SIMD3(0, 0, size / 2 + 0.005), SIMD3(size * 0.9, 0.08, 0.02), trim, parent: n, collide: false)
    }

    func flagpole(_ at: SIMD2<Float>) {
        let base = field.height(at.x, at.y)
        let pole = SCNCylinder(radius: 0.06, height: 9); pole.materials = [metal]
        let p = SCNNode(geometry: pole); p.simdPosition = SIMD3(at.x, base + 4.5, at.y); root.addChildNode(p)
        let cloth = SCNPlane(width: 2.4, height: 1.6)
        let m = SCNMaterial(); m.diffuse.contents = FlagArt.image(faction.id); m.isDoubleSided = true; m.lightingModel = .physicallyBased
        m.roughness.contents = 0.9
        cloth.materials = [m]
        let f = SCNNode(geometry: cloth)
        f.simdPosition = SIMD3(at.x + 1.25, base + 8, at.y)
        f.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0.14, z: 0, duration: 1.4), .rotateTo(x: 0, y: -0.1, z: 0, duration: 1.7)])))
        root.addChildNode(f)
    }
}

/// Стартовый лагерь у точки (0,0): штаб, казарма, склад, медпункт, ограждение.
enum CampLayout {
    static let center = SIMD2<Float>(0, 0)
    static let radius: Float = 46

    static func reserve(field: TerrainField) {
        Settlements.flatten = [SiteFlat(x: center.x, z: center.y, radius: radius, height: 0)]
        // Высота площадки — средний рельеф вокруг, вычисленный без выравнивания.
        let saved = Settlements.flatten
        Settlements.flatten = []
        var sum: Float = 0
        for i in 0..<8 { let a = Float(i) * .pi / 4; sum += field.height(cos(a) * radius, sin(a) * radius) }
        Settlements.flatten = saved.map { SiteFlat(x: $0.x, z: $0.z, radius: $0.radius, height: sum / 8) }
    }

    static func build(_ b: Builder) {
        let c = center
        b.building(name: "ШТАБ", at: c + SIMD2(0, -16), width: 14, depth: 9)
        b.building(name: "КАЗАРМА", at: c + SIMD2(-20, 2), width: 10, depth: 16)
        b.building(name: "СКЛАД", at: c + SIMD2(20, 2), width: 12, depth: 12, height: 4.4)
        b.building(name: "МЕДПУНКТ", at: c + SIMD2(4, 18), width: 9, depth: 7)
        let floorY = b.field.height(c.x, c.y - 16) + 0.15
        b.furniture(table: SIMD3(c.x, floorY, c.y - 17))
        b.furniture(table: SIMD3(c.x + 4, floorY, c.y - 18.5))
        let sy = b.field.height(c.x + 20, c.y + 2) + 0.15
        for i in 0..<4 { b.crate(SIMD3(c.x + 16 + Float(i) * 1.1, sy, c.y - 2.5)) }
        b.crate(SIMD3(c.x + 23, sy, c.y + 5), size: 1.2)
        b.flagpole(c + SIMD2(-6, -6))
        // Ограждение лагеря: столбы и проволока, проезд с юга.
        let post = Mat.pbr(UIColor(hex: 0x5A4A3A))
        for i in 0..<64 {
            let a = Float(i) / 64 * 2 * .pi
            if abs(a - .pi / 2) < 0.18 { continue }
            let p = c + SIMD2(cos(a), sin(a)) * (CampLayout.radius - 4)
            let h = b.field.height(p.x, p.y)
            b.box(SIMD3(p.x, h + 0.8, p.y), SIMD3(0.14, 1.6, 0.14), post, chamfer: 0)
        }
    }
}
