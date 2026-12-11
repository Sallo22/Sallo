import SpriteKit
import UIKit

/// Heightmap track generated in segments: flats, hills, kickers, gaps, tables and bumps.
@MainActor
final class Terrain {
    static let step: CGFloat = 8
    static let chunkW: CGFloat = 512

    enum SpotKind { case flat, kicker }
    struct Spot {
        let x: CGFloat
        let length: CGFloat
        let kind: SpotKind
        let height: CGFloat
    }

    let loc: LocationInfo
    let finishX: CGFloat?
    private(set) var h: [CGFloat] = [0]
    private(set) var surf: [Surface] = [.asphalt]
    private(set) var ramp: [Bool] = [false]
    private(set) var spots: [Spot] = []
    private var rng: RNG

    var genEnd: CGFloat { CGFloat(h.count - 1) * Terrain.step }

    init(loc: LocationInfo, seed: UInt64, finishX: CGFloat?) {
        self.loc = loc
        self.finishX = finishX
        rng = RNG(seed)
        addFlat(900)
    }

    // MARK: Queries

    func ground(_ x: CGFloat) -> CGFloat {
        let fx = max(0, x / Terrain.step)
        let i = Int(fx)
        if i >= h.count - 1 { return h[h.count - 1] }
        let t = fx - CGFloat(i)
        return h[i] + (h[i + 1] - h[i]) * t
    }

    func slope(_ x: CGFloat) -> CGFloat { (ground(x + 5) - ground(x - 5)) / 10 }

    /// Unit normal of the ground at x.
    func normal(_ x: CGFloat) -> CGVector {
        let s = slope(x)
        let l = sqrt(1 + s * s)
        return CGVector(dx: -s / l, dy: 1 / l)
    }

    func surface(_ x: CGFloat) -> Surface {
        let i = clamp(Int((x / Terrain.step).rounded()), 0, surf.count - 1)
        return surf[i]
    }

    func ensure(upTo x: CGFloat) {
        while genEnd < x { genSegment() }
    }

    // MARK: Generation

    private func add(_ length: CGFloat, ramp isRamp: Bool = false, _ f: (CGFloat) -> CGFloat) {
        let n = max(2, Int(length / Terrain.step))
        for k in 1...n {
            let u = CGFloat(k) / CGFloat(n)
            h.append(f(u))
            surf.append(.asphalt)
            ramp.append(isRamp)
        }
    }

    private func addFlat(_ length: CGFloat) {
        let y0 = h[h.count - 1]
        spots.append(Spot(x: genEnd, length: length, kind: .flat, height: 0))
        add(length) { _ in y0 }
    }

    private func genSegment() {
        let y0 = h[h.count - 1]
        let d = loc.difficulty
        let startIndex = h.count
        if let fx = finishX, genEnd > fx - 300 {
            addFlat(1000)
            return
        }
        let roll = rng.f()
        if roll < 0.16 {
            addFlat(rng.r(260, 520))
        } else if roll < 0.34 {
            var target = y0 + rng.r(-110, 130)
            target = clamp(target, -260, 380)
            add(rng.r(520, 900)) { u in y0 + (target - y0) * (1 - cos(.pi * u)) / 2 }
        } else if roll < 0.56 {
            let hgt = rng.r(30, 52) * pow(d, 0.6)
            let len = rng.r(110, 160)
            add(len, ramp: true) { u in y0 + hgt * u * u }
            spots.append(Spot(x: genEnd, length: 0, kind: .kicker, height: hgt))
            add(26, ramp: true) { u in y0 + hgt * (1 - u) }
            addFlat(rng.r(300, 420))
        } else if roll < 0.74 {
            let hgt = rng.r(34, 56) * pow(d, 0.5)
            let drop = rng.r(30, 80)
            let gap = rng.r(90, 150) * d
            add(rng.r(120, 170), ramp: true) { u in y0 + hgt * u * u }
            spots.append(Spot(x: genEnd, length: gap, kind: .kicker, height: hgt))
            add(16) { u in y0 + hgt - (hgt + drop) * u }
            add(gap) { _ in y0 - drop }
            let land = hgt * 0.7
            add(20, ramp: true) { u in y0 - drop + (drop + land) * u }
            add(rng.r(300, 380), ramp: true) { u in y0 + land * (1 + cos(.pi * u)) / 2 }
            addFlat(200)
        } else if roll < 0.88 {
            let hgt = rng.r(40, 80) * pow(d, 0.5)
            add(rng.r(150, 200), ramp: true) { u in y0 + hgt * u * u }
            spots.append(Spot(x: genEnd, length: 0, kind: .kicker, height: hgt))
            add(rng.r(150, 300)) { _ in y0 + hgt }
            add(rng.r(220, 300), ramp: true) { u in y0 + hgt * (1 + cos(.pi * u)) / 2 }
            addFlat(160)
        } else {
            let amp = rng.r(7, 15)
            let period = rng.r(60, 90)
            let count = CGFloat(3 + rng.int(4))
            add(period * count) { u in y0 + amp * pow(sin(.pi * u * count), 2) }
        }
        if genEnd > 1000, rng.chance(loc.patchChance) {
            let s = rng.pick(loc.patches)
            let count = h.count - startIndex
            let len = s == .puddle ? 8 + rng.int(8) : 20 + rng.int(40)
            let start = startIndex + rng.int(max(1, count - len))
            for i in start..<min(h.count, start + len) { surf[i] = s }
        }
    }

    // MARK: Rendering

    func makeChunk(_ k: Int) -> SKNode {
        let step = Terrain.step
        let x0 = CGFloat(k) * Terrain.chunkW
        ensure(upTo: x0 + Terrain.chunkW + step * 4)
        let i0 = max(0, Int(x0 / step) - 1)
        let i1 = min(h.count - 1, Int((x0 + Terrain.chunkW) / step) + 1)
        var lo = CGFloat.greatestFiniteMagnitude, hi = -CGFloat.greatestFiniteMagnitude
        for i in i0...i1 { lo = min(lo, h[i]); hi = max(hi, h[i]) }
        let top = hi + 26
        let bottom = lo - 240
        let pad: CGFloat = 8
        let size = CGSize(width: Terrain.chunkW + pad * 2, height: top - bottom)
        let pal = loc.palette
        let ink = UIColor(hex: 0x2A1D1A)

        func pt(_ i: Int, _ dy: CGFloat = 0) -> CGPoint {
            CGPoint(x: CGFloat(i) * step - x0 + pad, y: top - h[i] + dy)
        }
        func line(_ a: Int, _ b: Int, _ dy: CGFloat) -> CGPath {
            let p = CGMutablePath()
            p.move(to: pt(a, dy))
            if b > a { for i in (a + 1)...b { p.addLine(to: pt(i, dy)) } }
            return p
        }

        let img = Art.render(size) { cg in
            cg.setLineJoin(.round)
            cg.setLineCap(.round)
            let fill = CGMutablePath()
            fill.addPath(line(i0, i1, 0))
            fill.addLine(to: CGPoint(x: size.width + 2, y: size.height + 2))
            fill.addLine(to: CGPoint(x: -2, y: size.height + 2))
            fill.closeSubpath()
            cg.addPath(fill)
            cg.setFillColor(pal.ground.cgColor)
            cg.fillPath()
            // soil strata
            for (n, dy) in [CGFloat(58), 120, 190].enumerated() {
                cg.addPath(line(i0, i1, dy))
                cg.setStrokeColor(pal.groundDark.withAlphaComponent(0.55 - CGFloat(n) * 0.12).cgColor)
                cg.setLineWidth(16)
                cg.strokePath()
            }
            if loc.snowy {
                cg.addPath(line(i0, i1, 19))
                cg.setStrokeColor(UIColor.white.cgColor)
                cg.setLineWidth(7)
                cg.strokePath()
            }
            // asphalt band
            cg.addPath(line(i0, i1, 8))
            cg.setStrokeColor(pal.road.cgColor)
            cg.setLineWidth(16)
            cg.strokePath()
            cg.addPath(line(i0, i1, 16))
            cg.setStrokeColor(ink.withAlphaComponent(0.55).cgColor)
            cg.setLineWidth(2)
            cg.strokePath()
            cg.addPath(line(i0, i1, 1.5))
            cg.setStrokeColor(pal.roadEdge.cgColor)
            cg.setLineWidth(3)
            cg.strokePath()
            // wooden ramps
            var i = i0
            while i <= i1 {
                if ramp[i] {
                    var j = i
                    while j + 1 <= i1 && ramp[j + 1] { j += 1 }
                    let a = max(i0, i - 1)
                    cg.addPath(line(a, j, 5))
                    cg.setStrokeColor(UIColor(hex: 0xB07A45).cgColor)
                    cg.setLineWidth(11)
                    cg.strokePath()
                    var p = a
                    while p <= j {
                        let q = pt(p, 10)
                        cg.move(to: q)
                        cg.addLine(to: CGPoint(x: q.x, y: q.y + 46))
                        p += 4
                    }
                    cg.setStrokeColor(UIColor(hex: 0x7A5230).cgColor)
                    cg.setLineWidth(3)
                    cg.strokePath()
                    cg.addPath(line(a, j, 0))
                    cg.setStrokeColor(UIColor(hex: 0xD9A066).cgColor)
                    cg.setLineWidth(2)
                    cg.strokePath()
                    i = j + 1
                } else {
                    i += 1
                }
            }
            // surface patches
            i = i0
            while i <= i1 {
                let s = surf[i]
                if s == .asphalt { i += 1; continue }
                var j = i
                while j + 1 <= i1 && surf[j + 1] == s { j += 1 }
                let a = max(i0, i - 1), b = min(i1, j + 1)
                switch s {
                case .snow:
                    cg.addPath(line(a, b, 1))
                    cg.setStrokeColor(UIColor.white.cgColor)
                    cg.setLineWidth(9)
                    cg.strokePath()
                    var p = a
                    while p <= b {
                        let q = pt(p, -2)
                        cg.setFillColor(UIColor.white.cgColor)
                        cg.fillEllipse(in: CGRect(x: q.x - 6, y: q.y - 4, width: 12, height: 8))
                        p += 3
                    }
                case .ice:
                    cg.addPath(line(a, b, 2))
                    cg.setStrokeColor(UIColor(hex: 0xCBEFFF).cgColor)
                    cg.setLineWidth(7)
                    cg.strokePath()
                    var p = a + 1
                    while p < b {
                        let q = pt(p, 1)
                        cg.move(to: CGPoint(x: q.x - 5, y: q.y))
                        cg.addLine(to: CGPoint(x: q.x + 4, y: q.y - 1))
                        p += 5
                    }
                    cg.setStrokeColor(UIColor.white.cgColor)
                    cg.setLineWidth(1.5)
                    cg.strokePath()
                case .mud:
                    cg.addPath(line(a, b, 2))
                    cg.setStrokeColor(UIColor(hex: 0x4A2E1A).cgColor)
                    cg.setLineWidth(10)
                    cg.strokePath()
                    var p = a
                    while p <= b {
                        let q = pt(p, -1)
                        cg.setFillColor(UIColor(hex: 0x5C3A22).cgColor)
                        cg.fillEllipse(in: CGRect(x: q.x - 5, y: q.y - 3, width: 10, height: 6))
                        p += 2
                    }
                case .sand:
                    cg.addPath(line(a, b, 2))
                    cg.setStrokeColor(UIColor(hex: 0xEBD293).cgColor)
                    cg.setLineWidth(11)
                    cg.strokePath()
                    var p = a
                    while p <= b {
                        let q = pt(p, -1)
                        cg.setFillColor(UIColor(hex: 0xF3E2B0).cgColor)
                        cg.fillEllipse(in: CGRect(x: q.x - 9, y: q.y - 4, width: 18, height: 7))
                        p += 3
                    }
                case .puddle:
                    cg.addPath(line(a, b, 2))
                    cg.setStrokeColor(UIColor(hex: 0x3E7FC4, alpha: 0.9).cgColor)
                    cg.setLineWidth(6)
                    cg.strokePath()
                    let q = pt((a + b) / 2, 0)
                    cg.move(to: CGPoint(x: q.x - 10, y: q.y))
                    cg.addLine(to: CGPoint(x: q.x + 8, y: q.y))
                    cg.setStrokeColor(UIColor.white.withAlphaComponent(0.8).cgColor)
                    cg.setLineWidth(1.5)
                    cg.strokePath()
                case .asphalt:
                    break
                }
                i = j + 1
            }
            // cartoon outline on top
            cg.addPath(line(i0, i1, 0))
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(2.5)
            cg.strokePath()
        }

        let node = SKNode()
        let sprite = SKSpriteNode(texture: SKTexture(image: img), size: size)
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: x0 - pad, y: bottom)
        node.addChild(sprite)
        let deep = SKSpriteNode(color: pal.ground.mix(pal.groundDark, 0.6), size: CGSize(width: Terrain.chunkW + 2, height: 4000))
        deep.anchorPoint = CGPoint(x: 0, y: 1)
        deep.position = CGPoint(x: x0 - 1, y: bottom + 1)
        node.addChild(deep)
        return node
    }
}
