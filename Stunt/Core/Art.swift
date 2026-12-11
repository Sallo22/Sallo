import SpriteKit
import UIKit

enum Pose: Int { case ride, superman, nohands, swallow }

/// All game art is drawn in code: thick dark outlines, flat bright colours.
@MainActor
enum Art {
    static let ink = UIColor(hex: 0x2A1D1A)
    private static var cache: [String: SKTexture] = [:]

    static var screenScale: CGFloat { min(2, UIScreen.main.scale) }

    static func render(_ size: CGSize, scale: CGFloat? = nil, _ draw: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale ?? screenScale
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { ctx in draw(ctx.cgContext) }
    }

    static func cached(_ key: String, _ make: () -> SKTexture) -> SKTexture {
        if let t = cache[key] { return t }
        let t = make()
        cache[key] = t
        return t
    }

    // MARK: Drawing helpers

    static func rr(_ r: CGRect, _ rad: CGFloat) -> CGPath {
        let c = max(0, min(rad, r.width / 2 - 0.01, r.height / 2 - 0.01))
        return CGPath(roundedRect: r, cornerWidth: c, cornerHeight: c, transform: nil)
    }

    static func poly(_ pts: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: f)
        for q in pts.dropFirst() { p.addLine(to: q) }
        p.closeSubpath()
        return p
    }

    static func shape(_ cg: CGContext, _ path: CGPath, _ fill: UIColor, line: CGFloat = 2.5) {
        cg.addPath(path)
        cg.setFillColor(fill.cgColor)
        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(line)
        cg.setLineJoin(.round)
        cg.drawPath(using: line > 0 ? .fillStroke : .fill)
    }

    static func limb(_ cg: CGContext, _ pts: [CGPoint], _ color: UIColor, _ w: CGFloat, outline: Bool = true) {
        guard pts.count > 1 else { return }
        let p = CGMutablePath()
        p.move(to: pts[0])
        for q in pts.dropFirst() { p.addLine(to: q) }
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        if outline {
            cg.addPath(p)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(w + 3.5)
            cg.strokePath()
        }
        cg.addPath(p)
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(w)
        cg.strokePath()
    }

    static func circle(_ cg: CGContext, _ c: CGPoint, _ r: CGFloat, _ fill: UIColor, line: CGFloat = 2.5) {
        shape(cg, CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), transform: nil), fill, line: line)
    }

    static func text(_ s: String, _ p: CGPoint, size: CGFloat, color: UIColor, weight: UIFont.Weight = .heavy, center: Bool = true) {
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
        let ns = s as NSString
        let sz = ns.size(withAttributes: attrs)
        let o = center ? CGPoint(x: p.x - sz.width / 2, y: p.y - sz.height / 2) : p
        ns.draw(at: o, withAttributes: attrs)
    }

    static func gradient(_ cg: CGContext, _ top: UIColor, _ bottom: UIColor, _ rect: CGRect) {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let g = CGGradient(colorsSpace: cs, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1]) else { return }
        cg.saveGState()
        cg.clip(to: rect)
        cg.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        cg.restoreGState()
    }

    static func glow(_ cg: CGContext, _ c: CGPoint, _ r: CGFloat, _ color: UIColor, _ alpha: CGFloat) {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let g = CGGradient(colorsSpace: cs, colors: [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(0).cgColor] as CFArray,
                                 locations: [0, 1]) else { return }
        cg.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
    }

    // MARK: Sky and parallax

    static func sky(_ loc: LocationInfo, _ size: CGSize) -> SKTexture {
        let pal = loc.palette
        let img = render(size, scale: 1) { cg in
            gradient(cg, pal.skyTop, pal.skyBottom, CGRect(origin: .zero, size: size))
            var rng = RNG(UInt64(77 + loc.id))
            switch loc.id {
            case 1:
                for _ in 0..<120 {
                    let p = CGPoint(x: rng.r(0, size.width), y: rng.r(0, size.height * 0.7))
                    let r = rng.r(0.6, 1.8)
                    cg.setFillColor(UIColor.white.withAlphaComponent(rng.r(0.4, 1)).cgColor)
                    cg.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                }
                let m = CGPoint(x: size.width * 0.78, y: size.height * 0.2)
                glow(cg, m, 90, UIColor(hex: 0xFFF2C8), 0.35)
                cg.setFillColor(UIColor(hex: 0xFFF4D6).cgColor)
                cg.fillEllipse(in: CGRect(x: m.x - 26, y: m.y - 26, width: 52, height: 52))
                cg.setFillColor(UIColor(hex: 0xE8DAB5).cgColor)
                cg.fillEllipse(in: CGRect(x: m.x - 10, y: m.y - 8, width: 10, height: 9))
                cg.fillEllipse(in: CGRect(x: m.x + 6, y: m.y + 6, width: 7, height: 6))
            case 0:
                let s = CGPoint(x: size.width * 0.2, y: size.height * 0.22)
                glow(cg, s, 110, UIColor.white, 0.5)
                cg.setFillColor(UIColor(hex: 0xFFFBEF).cgColor)
                cg.fillEllipse(in: CGRect(x: s.x - 22, y: s.y - 22, width: 44, height: 44))
            case 2:
                let s = CGPoint(x: size.width * 0.7, y: size.height * 0.55)
                glow(cg, s, 200, UIColor(hex: 0xFFB45A), 0.55)
                cg.setFillColor(UIColor(hex: 0xFFD27A).cgColor)
                cg.fillEllipse(in: CGRect(x: s.x - 40, y: s.y - 40, width: 80, height: 80))
            default:
                let s = CGPoint(x: size.width * 0.82, y: size.height * 0.18)
                glow(cg, s, 120, UIColor(hex: 0xFFF6C0), 0.6)
                cg.setFillColor(UIColor(hex: 0xFFF3A8).cgColor)
                cg.fillEllipse(in: CGRect(x: s.x - 28, y: s.y - 28, width: 56, height: 56))
            }
            if loc.id != 1 {
                for _ in 0..<5 {
                    let c = CGPoint(x: rng.r(0, size.width), y: rng.r(size.height * 0.08, size.height * 0.4))
                    let w = rng.r(70, 140)
                    cg.setFillColor(UIColor.white.withAlphaComponent(loc.id == 2 ? 0.45 : 0.8).cgColor)
                    for k in 0..<4 {
                        let kk = CGFloat(k)
                        cg.fillEllipse(in: CGRect(x: c.x + kk * w * 0.22, y: c.y - (k % 2 == 0 ? 10 : 18), width: w * 0.45, height: w * 0.3))
                    }
                }
            }
        }
        return SKTexture(image: img)
    }

    static let tileW: CGFloat = 1024

    static func farLayer(_ loc: LocationInfo) -> SKTexture {
        cached("far\(loc.id)") {
            let size = CGSize(width: tileW, height: 220)
            let pal = loc.palette
            let img = render(size, scale: 1) { cg in
                var rng = RNG(UInt64(100 + loc.id))
                if loc.id == 3 {
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: 0, y: size.height))
                    var x: CGFloat = 0
                    while x <= size.width {
                        p.addLine(to: CGPoint(x: x, y: 120 - 50 * sin(x / size.width * .pi * 4) - 20 * sin(x / 70)))
                        x += 8
                    }
                    p.addLine(to: CGPoint(x: size.width, y: size.height))
                    p.closeSubpath()
                    cg.addPath(p)
                    cg.setFillColor(pal.far.cgColor)
                    cg.fillPath()
                    return
                }
                var x: CGFloat = -10
                while x < size.width {
                    let w = rng.r(40, 110)
                    let hgt = rng.r(60, 170)
                    let r = CGRect(x: x, y: size.height - hgt, width: w, height: hgt)
                    cg.setFillColor(pal.far.cgColor)
                    cg.fill(r)
                    if loc.night {
                        for _ in 0..<Int(w * hgt / 500) {
                            if rng.chance(0.5) { continue }
                            cg.setFillColor(pal.windowLit.withAlphaComponent(0.6).cgColor)
                            cg.fill(CGRect(x: r.minX + rng.r(3, w - 6), y: r.minY + rng.r(4, hgt - 6), width: 3, height: 3))
                        }
                    }
                    if rng.chance(0.15) {
                        cg.setStrokeColor(pal.far.cgColor)
                        cg.setLineWidth(2)
                        cg.move(to: CGPoint(x: r.midX, y: r.minY))
                        cg.addLine(to: CGPoint(x: r.midX, y: r.minY - 30))
                        cg.strokePath()
                    }
                    x += w + rng.r(-6, 10)
                }
            }
            return SKTexture(image: img)
        }
    }

    static func houseLayer(_ loc: LocationInfo) -> SKTexture {
        cached("house\(loc.id)") {
            let size = CGSize(width: tileW, height: 300)
            let pal = loc.palette
            let img = render(size, scale: 1.5) { cg in
                var rng = RNG(UInt64(200 + loc.id))
                var x: CGFloat = 10
                while x < size.width - 40 {
                    if loc.id == 3 {
                        // dacha houses
                        let w = rng.r(90, 140), hgt = rng.r(60, 90)
                        let base = size.height
                        let body = CGRect(x: x, y: base - hgt, width: w, height: hgt)
                        shape(cg, rr(body, 2), pal.house)
                        for k in stride(from: body.minY + 8, to: body.maxY, by: 9) {
                            cg.move(to: CGPoint(x: body.minX + 2, y: k))
                            cg.addLine(to: CGPoint(x: body.maxX - 2, y: k))
                        }
                        cg.setStrokeColor(pal.houseDark.withAlphaComponent(0.6).cgColor)
                        cg.setLineWidth(1)
                        cg.strokePath()
                        shape(cg, poly([CGPoint(x: x - 10, y: body.minY), CGPoint(x: x + w / 2, y: body.minY - hgt * 0.6),
                                        CGPoint(x: x + w + 10, y: body.minY)]), UIColor(hex: rng.chance(0.5) ? 0xB8473A : 0x4F7A55))
                        let win = CGRect(x: body.midX - 12, y: body.minY + 16, width: 24, height: 22)
                        shape(cg, rr(win, 2), pal.window)
                        cg.setStrokeColor(UIColor.white.cgColor)
                        cg.setLineWidth(2)
                        cg.move(to: CGPoint(x: win.midX, y: win.minY)); cg.addLine(to: CGPoint(x: win.midX, y: win.maxY))
                        cg.strokePath()
                        if rng.chance(0.5) {
                            // greenhouse
                            let g = CGRect(x: body.maxX + 18, y: base - 34, width: 60, height: 34)
                            shape(cg, rr(g, 14), UIColor(hex: 0xDFF3F2, alpha: 0.8))
                        }
                        x += w + rng.r(80, 140)
                        continue
                    }
                    if loc.id == 2 && rng.chance(0.3) {
                        // water tower
                        let cx = x + 40
                        limb(cg, [CGPoint(x: cx - 18, y: size.height), CGPoint(x: cx - 10, y: size.height - 150)], pal.houseDark, 5)
                        limb(cg, [CGPoint(x: cx + 18, y: size.height), CGPoint(x: cx + 10, y: size.height - 150)], pal.houseDark, 5)
                        shape(cg, rr(CGRect(x: cx - 30, y: size.height - 210, width: 60, height: 64), 10), pal.house)
                        x += 110
                        continue
                    }
                    let floors = loc.id == 2 ? 3 + rng.int(2) : 5 + rng.int(5)
                    let cols = 4 + rng.int(5)
                    let fh: CGFloat = loc.id == 2 ? 30 : 24
                    let cw: CGFloat = 26
                    let w = CGFloat(cols) * cw + 16
                    let hgt = min(size.height - 20, CGFloat(floors) * fh + 14)
                    let body = CGRect(x: x, y: size.height - hgt, width: w, height: hgt)
                    shape(cg, CGPath(rect: body, transform: nil), pal.house)
                    cg.setStrokeColor(pal.houseDark.withAlphaComponent(0.45).cgColor)
                    cg.setLineWidth(1)
                    for f in 1..<floors {
                        let yy = body.maxY - CGFloat(f) * fh - 4
                        cg.move(to: CGPoint(x: body.minX, y: yy)); cg.addLine(to: CGPoint(x: body.maxX, y: yy))
                    }
                    cg.strokePath()
                    let litChance: CGFloat = loc.night ? 0.6 : (loc.id == 0 ? 0.25 : 0.12)
                    for f in 0..<floors {
                        for c in 0..<cols {
                            let wr = CGRect(x: body.minX + 10 + CGFloat(c) * cw, y: body.maxY - CGFloat(f + 1) * fh + 2, width: 13, height: fh * 0.55)
                            let lit = rng.chance(litChance)
                            if lit && loc.night { glow(cg, CGPoint(x: wr.midX, y: wr.midY), 16, pal.windowLit, 0.25) }
                            cg.setFillColor((lit ? pal.windowLit : pal.window).cgColor)
                            cg.fill(wr)
                            if lit && !loc.night {
                                cg.setFillColor(UIColor.white.withAlphaComponent(0.4).cgColor)
                                cg.fill(CGRect(x: wr.minX, y: wr.minY, width: 4, height: wr.height))
                            }
                            if f > 0 && c % 3 == 1 && rng.chance(0.6) {
                                cg.setFillColor(pal.houseDark.cgColor)
                                cg.fill(CGRect(x: wr.minX - 4, y: wr.maxY + 1, width: 21, height: 4))
                            }
                        }
                    }
                    if loc.snowy {
                        shape(cg, rr(CGRect(x: body.minX - 3, y: body.minY - 7, width: w + 6, height: 10), 5), UIColor.white, line: 1.5)
                    } else {
                        cg.setFillColor(pal.houseDark.cgColor)
                        cg.fill(CGRect(x: body.minX - 2, y: body.minY - 4, width: w + 4, height: 5))
                    }
                    if rng.chance(0.5) {
                        cg.setStrokeColor(pal.houseDark.cgColor)
                        cg.setLineWidth(1.5)
                        let ax = body.minX + rng.r(10, w - 10)
                        cg.move(to: CGPoint(x: ax, y: body.minY - 4)); cg.addLine(to: CGPoint(x: ax, y: body.minY - 26))
                        cg.move(to: CGPoint(x: ax - 8, y: body.minY - 20)); cg.addLine(to: CGPoint(x: ax + 8, y: body.minY - 20))
                        cg.strokePath()
                    }
                    x += w + rng.r(30, 90)
                }
            }
            return SKTexture(image: img)
        }
    }

    static func treeLayer(_ loc: LocationInfo) -> SKTexture {
        cached("tree\(loc.id)") {
            let size = CGSize(width: tileW, height: 220)
            let pal = loc.palette
            let img = render(size, scale: 1.5) { cg in
                var rng = RNG(UInt64(300 + loc.id))
                var x: CGFloat = 20
                let base = size.height
                while x < size.width - 30 {
                    let hgt = rng.r(110, 190)
                    if loc.id == 0 && rng.chance(0.6) {
                        // snowy spruce
                        limb(cg, [CGPoint(x: x, y: base), CGPoint(x: x, y: base - 30)], pal.trunk, 6)
                        for k in 0..<4 {
                            let kk = CGFloat(k)
                            let w = (4 - kk) * 18
                            let y0 = base - 20 - kk * hgt * 0.2
                            shape(cg, poly([CGPoint(x: x - w, y: y0), CGPoint(x: x, y: y0 - hgt * 0.35), CGPoint(x: x + w, y: y0)]), pal.tree)
                            shape(cg, poly([CGPoint(x: x - w * 0.6, y: y0 - hgt * 0.13), CGPoint(x: x, y: y0 - hgt * 0.35),
                                            CGPoint(x: x + w * 0.6, y: y0 - hgt * 0.13)]), UIColor.white, line: 1.5)
                        }
                    } else if loc.id == 0 {
                        // bare birch
                        limb(cg, [CGPoint(x: x, y: base), CGPoint(x: x + 4, y: base - hgt)], UIColor(hex: 0xF2EFE8), 7)
                        for k in 0..<5 {
                            let yy = base - hgt * (0.4 + CGFloat(k) * 0.12)
                            let dir: CGFloat = k % 2 == 0 ? 1 : -1
                            limb(cg, [CGPoint(x: x + 2, y: yy), CGPoint(x: x + dir * 26, y: yy - 24)], UIColor(hex: 0x6A5A50), 2.5, outline: false)
                        }
                    } else if loc.id == 1 {
                        limb(cg, [CGPoint(x: x, y: base), CGPoint(x: x, y: base - hgt * 0.5)], pal.trunk, 7)
                        circle(cg, CGPoint(x: x, y: base - hgt * 0.65), hgt * 0.3, pal.tree)
                        circle(cg, CGPoint(x: x - hgt * 0.2, y: base - hgt * 0.5), hgt * 0.2, pal.tree)
                    } else {
                        limb(cg, [CGPoint(x: x, y: base), CGPoint(x: x, y: base - hgt * 0.5)], pal.trunk, 8)
                        let c1 = pal.tree
                        let c2 = loc.id == 2 ? UIColor(hex: 0xE8B23A) : pal.tree.lighter(0.15)
                        circle(cg, CGPoint(x: x - 18, y: base - hgt * 0.55), hgt * 0.22, c2)
                        circle(cg, CGPoint(x: x + 16, y: base - hgt * 0.6), hgt * 0.24, c1)
                        circle(cg, CGPoint(x: x, y: base - hgt * 0.78), hgt * 0.25, rng.chance(0.5) ? c1 : c2)
                        if loc.id == 3 && rng.chance(0.5) {
                            for k in 0..<3 {
                                let sx = x + 60 + CGFloat(k) * 16
                                limb(cg, [CGPoint(x: sx, y: base), CGPoint(x: sx, y: base - 70 - CGFloat(k) * 8)], UIColor(hex: 0x4E8A2E), 3)
                                circle(cg, CGPoint(x: sx, y: base - 74 - CGFloat(k) * 8), 9, UIColor(hex: 0xF5C518), line: 2)
                                circle(cg, CGPoint(x: sx, y: base - 74 - CGFloat(k) * 8), 4, UIColor(hex: 0x6B3E1E), line: 0)
                            }
                        }
                    }
                    x += rng.r(80, 170)
                }
            }
            return SKTexture(image: img)
        }
    }

    static func nearLayer(_ loc: LocationInfo) -> SKTexture {
        cached("near\(loc.id)") {
            let size = CGSize(width: tileW, height: 200)
            let pal = loc.palette
            let img = render(size, scale: 1.5) { cg in
                let base = size.height
                switch loc.id {
                case 0:
                    var x: CGFloat = 0
                    while x < size.width {
                        let r = CGRect(x: x + 1, y: base - 62, width: 126, height: 62)
                        shape(cg, CGPath(rect: r, transform: nil), pal.fence)
                        for k in 0..<3 {
                            let cr = CGRect(x: r.minX + 10 + CGFloat(k) * 38, y: r.minY + 14, width: 30, height: 34)
                            shape(cg, rr(cr, 4), pal.fence.darker(0.12), line: 1.5)
                        }
                        shape(cg, rr(CGRect(x: r.minX - 2, y: r.minY - 8, width: 130, height: 12), 6), UIColor.white, line: 1.5)
                        x += 128
                    }
                case 1:
                    cg.setStrokeColor(pal.fence.cgColor)
                    cg.setLineWidth(3)
                    cg.move(to: CGPoint(x: 0, y: base - 46)); cg.addLine(to: CGPoint(x: size.width, y: base - 46))
                    cg.move(to: CGPoint(x: 0, y: base - 10)); cg.addLine(to: CGPoint(x: size.width, y: base - 10))
                    var x: CGFloat = 4
                    while x < size.width {
                        cg.move(to: CGPoint(x: x, y: base)); cg.addLine(to: CGPoint(x: x, y: base - 54))
                        x += 14
                    }
                    cg.strokePath()
                    for lx in [CGFloat(180), 690] {
                        let top = CGPoint(x: lx, y: base - 180)
                        glow(cg, CGPoint(x: lx + 22, y: top.y + 12), 110, UIColor(hex: 0xFFD27F), 0.45)
                        limb(cg, [CGPoint(x: lx, y: base), top, CGPoint(x: lx + 22, y: top.y)], UIColor(hex: 0x2E3346), 6)
                        shape(cg, rr(CGRect(x: lx + 12, y: top.y, width: 22, height: 10), 4), UIColor(hex: 0x2E3346))
                        cg.setFillColor(UIColor(hex: 0xFFE6A8).cgColor)
                        cg.fillEllipse(in: CGRect(x: lx + 15, y: top.y + 7, width: 16, height: 7))
                    }
                case 2:
                    var x: CGFloat = 0
                    var rng = RNG(400)
                    var n = 12
                    while x < size.width {
                        let w: CGFloat = 112
                        let r = CGRect(x: x + 2, y: base - 92, width: w - 4, height: 92)
                        let rust = [UIColor(hex: 0x8A5A3C), UIColor(hex: 0x6E7B6A), UIColor(hex: 0x7A6E8A), UIColor(hex: 0x9C7B4E)][rng.int(4)]
                        shape(cg, CGPath(rect: r, transform: nil), rust)
                        let door = r.insetBy(dx: 10, dy: 14).offsetBy(dx: 0, dy: 12)
                        shape(cg, CGPath(rect: door, transform: nil), rust.darker(0.15), line: 1.5)
                        cg.setStrokeColor(rust.darker(0.3).cgColor)
                        cg.setLineWidth(1.5)
                        cg.move(to: CGPoint(x: door.midX, y: door.minY)); cg.addLine(to: CGPoint(x: door.midX, y: door.maxY))
                        cg.strokePath()
                        text("\(n)", CGPoint(x: door.midX, y: r.minY + 9), size: 9, color: UIColor.white.withAlphaComponent(0.85))
                        shape(cg, CGPath(rect: CGRect(x: r.minX - 3, y: r.minY - 6, width: w + 2, height: 7), transform: nil), rust.darker(0.35))
                        n += 1
                        x += w
                    }
                default:
                    var x: CGFloat = 0
                    cg.setFillColor(pal.fence.cgColor)
                    cg.fill(CGRect(x: 0, y: base - 40, width: size.width, height: 6))
                    cg.fill(CGRect(x: 0, y: base - 18, width: size.width, height: 6))
                    while x < size.width {
                        shape(cg, poly([CGPoint(x: x + 2, y: base), CGPoint(x: x + 2, y: base - 50), CGPoint(x: x + 7, y: base - 58),
                                        CGPoint(x: x + 12, y: base - 50), CGPoint(x: x + 12, y: base)]), pal.fence, line: 1.5)
                        x += 18
                    }
                }
            }
            return SKTexture(image: img)
        }
    }

    // MARK: Vehicles

    static let bikeCanvas = CGSize(width: 150, height: 120)
    static let bikeCOM = CGPoint(x: 75, y: 66)

    static func bike(_ v: VehicleInfo, paint: Int, sticker: Int) -> SKTexture {
        cached("bike\(v.id)-\(paint)-\(sticker)") {
            SKTexture(image: render(bikeCanvas) { cg in drawBike(cg, v, Paints.colors[paint % Paints.colors.count], sticker) })
        }
    }

    static func bikeAnchor() -> CGPoint {
        CGPoint(x: bikeCOM.x / bikeCanvas.width, y: (bikeCanvas.height - bikeCOM.y) / bikeCanvas.height)
    }

    private static func drawBike(_ cg: CGContext, _ v: VehicleInfo, _ paint: UIColor, _ sticker: Int) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: bikeCOM.x + x, y: bikeCOM.y - y) }
        let hb = v.wheelBase / 2
        let ay: CGFloat = -17
        let metal = UIColor(hex: 0xB9BEC7)
        let dark = UIColor(hex: 0x34343C)
        var stickerAt = p(8, 12)
        switch v.kind {
        case .pitbike:
            limb(cg, [p(-hb, ay), p(-2, -8)], dark, 5)
            limb(cg, [p(6, -10), p(-12, -6), p(-hb + 2, 0)], metal, 4)
            shape(cg, rr(CGRect(origin: p(-11, 2), size: CGSize(width: 22, height: 16)), 4), UIColor(hex: 0x7A7D86))
            limb(cg, [p(-2, -6), p(-6, 8), p(14, 18)], dark, 4)
            limb(cg, [p(18, 33), p(hb, ay)], metal, 4)
            shape(cg, poly([p(-hb - 6, 4), p(-8, 15), p(4, 15), p(-4, 6), p(-hb + 4, -1)]), paint)
            shape(cg, rr(CGRect(origin: p(-24, 17), size: CGSize(width: 28, height: 6)), 3), UIColor(hex: 0x1D1D22))
            shape(cg, poly([p(0, 14), p(16, 22), p(21, 13), p(8, 6)]), paint)
            shape(cg, poly([p(17, 28), p(27, 30), p(29, 18), p(21, 18)]), paint)
            limb(cg, [p(12, 36), p(22, 35)], UIColor(hex: 0x1D1D22), 3)
            shape(cg, rr(CGRect(origin: p(hb - 9, 0), size: CGSize(width: 18, height: 4)), 2), paint, line: 1.5)
            stickerAt = p(10, 14)
        case .moped:
            limb(cg, [p(-hb, ay), p(-4, -6)], dark, 5)
            limb(cg, [p(-4, -6), p(-2, 8), p(18, 20)], paint, 6)
            limb(cg, [p(20, 30), p(hb, ay)], metal, 4)
            shape(cg, rr(CGRect(origin: p(-10, 0), size: CGSize(width: 18, height: 12)), 3), UIColor(hex: 0x8E8F95))
            limb(cg, [p(4, -8), p(-24, -6), p(-hb, -2)], metal, 4)
            shape(cg, poly([p(-hb - 6, 2), p(-26, 14), p(-hb - 4, 14)]), metal, line: 2)
            limb(cg, [p(-hb - 4, 16), p(-14, 16)], dark, 3)
            shape(cg, rr(CGRect(origin: p(-28, 16), size: CGSize(width: 32, height: 7)), 3), UIColor(hex: 0x3A2A22))
            shape(cg, rr(CGRect(origin: p(2, 17), size: CGSize(width: 18, height: 9)), 4), paint)
            circle(cg, p(25, 27), 5, UIColor(hex: 0xFFF1B8), line: 2)
            limb(cg, [p(10, 34), p(22, 33)], dark, 3)
            shape(cg, rr(CGRect(origin: p(-hb - 10, 0), size: CGSize(width: 22, height: 4)), 2), metal, line: 1.5)
            shape(cg, rr(CGRect(origin: p(hb - 10, 2), size: CGSize(width: 20, height: 4)), 2), metal, line: 1.5)
            stickerAt = p(11, 13)
        case .bmx:
            let bb = p(0, -8), seat = p(-7, 15), head = p(15, 18)
            limb(cg, [p(-hb, ay), bb, head, seat, p(-hb, ay)], paint, 3.5)
            limb(cg, [seat, bb], paint, 3.5)
            limb(cg, [head, p(hb, ay)], paint, 3.5)
            limb(cg, [head, p(17, 34)], dark, 3)
            limb(cg, [p(12, 35), p(22, 35)], dark, 3)
            shape(cg, rr(CGRect(origin: p(-14, 20), size: CGSize(width: 14, height: 5)), 2), UIColor(hex: 0x1D1D22))
            circle(cg, bb, 4.5, metal, line: 2)
            limb(cg, [p(-4, -4), p(4, -12)], dark, 2.5)
            stickerAt = p(4, 6)
        case .scooter:
            shape(cg, rr(CGRect(origin: p(-hb + 2, -8), size: CGSize(width: v.wheelBase - 6, height: 6)), 3), paint)
            shape(cg, rr(CGRect(origin: p(-10, -3), size: CGSize(width: 18, height: 5)), 2), UIColor(hex: 0x2B2B30), line: 1.5)
            limb(cg, [p(hb - 4, -12), p(18, 34)], paint, 4)
            limb(cg, [p(hb - 4, -12), p(hb, ay)], metal, 3)
            limb(cg, [p(11, 35), p(25, 35)], dark, 3)
            limb(cg, [p(-hb + 2, -12), p(-hb, ay)], metal, 3)
            shape(cg, rr(CGRect(origin: p(-hb - 7, -3), size: CGSize(width: 14, height: 4)), 2), paint, line: 1.5)
            circle(cg, p(20, 24), 3, UIColor(hex: 0xFFF1B8), line: 1.5)
            stickerAt = p(0, -11)
        case .quad:
            shape(cg, rr(CGRect(origin: p(-20, 12), size: CGSize(width: 34, height: 20)), 6), UIColor(hex: 0x3B3B42))
            shape(cg, rr(CGRect(origin: p(-hb - 12, 2), size: CGSize(width: 34, height: 12)), 5), paint)
            shape(cg, rr(CGRect(origin: p(hb - 20, 4), size: CGSize(width: 34, height: 12)), 5), paint)
            shape(cg, poly([p(-14, 12), p(14, 12), p(20, 2), p(-20, 2)]), paint)
            limb(cg, [p(-hb - 8, 16), p(-hb + 16, 16)], dark, 3)
            limb(cg, [p(hb - 14, 18), p(hb + 10, 18)], dark, 3)
            limb(cg, [p(8, 12), p(16, 33)], dark, 4)
            limb(cg, [p(10, 37), p(22, 34)], dark, 3)
            shape(cg, rr(CGRect(origin: p(-26, 19), size: CGSize(width: 30, height: 7)), 3), UIColor(hex: 0x1D1D22))
            circle(cg, p(hb + 10, 8), 4, UIColor(hex: 0xFFF1B8), line: 2)
            stickerAt = p(hb - 3, 10)
        }
        drawSticker(cg, sticker, stickerAt)
    }

    private static func drawSticker(_ cg: CGContext, _ s: Int, _ c: CGPoint) {
        switch s {
        case 0:
            shape(cg, poly([CGPoint(x: c.x - 7, y: c.y + 3), CGPoint(x: c.x - 3, y: c.y - 5), CGPoint(x: c.x, y: c.y),
                            CGPoint(x: c.x + 3, y: c.y - 6), CGPoint(x: c.x + 7, y: c.y + 3)]), UIColor(hex: 0xFF8A1F), line: 1)
        case 1:
            var pts: [CGPoint] = []
            for k in 0..<10 {
                let a = CGFloat(k) * .pi / 5 - .pi / 2
                let r: CGFloat = k % 2 == 0 ? 6 : 2.6
                pts.append(CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
            }
            shape(cg, poly(pts), UIColor(hex: 0xFFE14D), line: 1)
        case 2:
            text("РАЙОН", c, size: 6, color: .white)
        case 3:
            circle(cg, c, 6, .white, line: 1)
            text("77", c, size: 7, color: ink)
        case 4:
            shape(cg, rr(CGRect(x: c.x - 8, y: c.y - 3, width: 16, height: 6), 3), UIColor(hex: 0x4FA83A), line: 1)
        case 5:
            shape(cg, poly([CGPoint(x: c.x + 2, y: c.y - 7), CGPoint(x: c.x - 4, y: c.y + 1), CGPoint(x: c.x, y: c.y + 1),
                            CGPoint(x: c.x - 2, y: c.y + 7), CGPoint(x: c.x + 4, y: c.y - 1), CGPoint(x: c.x, y: c.y - 1)]),
                  UIColor(hex: 0xFFE14D), line: 1)
        default:
            break
        }
    }

    static func wheel(_ v: VehicleInfo) -> SKTexture {
        cached("wheel\(v.id)") {
            let r = v.wheelR
            let size = CGSize(width: r * 2 + 4, height: r * 2 + 4)
            let img = render(size) { cg in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                circle(cg, c, r, UIColor(hex: 0x1E1E22))
                if v.kind == .quad {
                    for k in 0..<12 {
                        let a = CGFloat(k) * .pi / 6
                        cg.setFillColor(UIColor(hex: 0x2E2E34).cgColor)
                        cg.fillEllipse(in: CGRect(x: c.x + cos(a) * (r - 2) - 2.5, y: c.y + sin(a) * (r - 2) - 2.5, width: 5, height: 5))
                    }
                }
                let rim = r * (v.kind == .bmx ? 0.8 : 0.6)
                circle(cg, c, rim, UIColor(hex: 0xC9CED6), line: 1.5)
                circle(cg, c, rim * 0.72, UIColor(hex: 0x50525C), line: 0)
                let spokes = v.kind == .bmx ? 12 : 5
                cg.setStrokeColor(UIColor(hex: 0xC9CED6).cgColor)
                cg.setLineWidth(v.kind == .bmx ? 1 : 2.5)
                for k in 0..<spokes {
                    let a = CGFloat(k) * 2 * .pi / CGFloat(spokes)
                    cg.move(to: c)
                    cg.addLine(to: CGPoint(x: c.x + cos(a) * rim, y: c.y + sin(a) * rim))
                }
                cg.strokePath()
                circle(cg, c, r * 0.18, UIColor(hex: 0x8A8F98), line: 1.5)
            }
            return SKTexture(image: img)
        }
    }

    // MARK: People

    struct Look {
        let suit: UIColor
        let stripe: UIColor
        let skin: UIColor
        let hat: Int        // 0 cap, 1 flat cap, 2 rooster, 3 police cap, 4 headscarf
        let shoes: UIColor
    }

    static func look(skin: Int) -> Look {
        switch skin {
        case 1: return Look(suit: UIColor(hex: 0x2E5FB0), stripe: .white, skin: UIColor(hex: 0xF2C7A0), hat: 1, shoes: .white)
        case 2: return Look(suit: UIColor(hex: 0xF7F4EC), stripe: UIColor(hex: 0xE24A3B), skin: UIColor(hex: 0xF7F4EC), hat: 2,
                            shoes: UIColor(hex: 0xF29B30))
        default: return Look(suit: UIColor(hex: 0x1F2026), stripe: .white, skin: UIColor(hex: 0xEFC29A), hat: 0, shoes: .white)
        }
    }

    static let copLook = Look(suit: UIColor(hex: 0x4A5D7E), stripe: UIColor(hex: 0xD9B44A), skin: UIColor(hex: 0xF0C6A0), hat: 3,
                              shoes: UIColor(hex: 0x1D1D22))

    struct Body {
        var shoulder: CGPoint
        var head: CGPoint
        var elbow: CGPoint
        var hand: CGPoint
        var knee: CGPoint
        var foot: CGPoint
        var knee2: CGPoint
        var foot2: CGPoint
    }

    static func body(_ pose: Pose, standing: Bool) -> Body {
        var b: Body
        if standing {
            b = Body(shoulder: CGPoint(x: 5, y: 26), head: CGPoint(x: 9, y: 38), elbow: CGPoint(x: 14, y: 17), hand: CGPoint(x: 22, y: 12),
                     knee: CGPoint(x: 7, y: -14), foot: CGPoint(x: 2, y: -30), knee2: CGPoint(x: 3, y: -14), foot2: CGPoint(x: -4, y: -30))
        } else {
            b = Body(shoulder: CGPoint(x: 7, y: 25), head: CGPoint(x: 12, y: 37), elbow: CGPoint(x: 15, y: 14), hand: CGPoint(x: 24, y: 15),
                     knee: CGPoint(x: 14, y: 6), foot: CGPoint(x: 10, y: -14), knee2: CGPoint(x: 11, y: 5), foot2: CGPoint(x: 6, y: -14))
        }
        switch pose {
        case .ride:
            break
        case .superman:
            b = Body(shoulder: CGPoint(x: 24, y: 6), head: CGPoint(x: 35, y: 11), elbow: CGPoint(x: 32, y: 0), hand: CGPoint(x: 40, y: -4),
                     knee: CGPoint(x: -14, y: 3), foot: CGPoint(x: -30, y: 6), knee2: CGPoint(x: -13, y: -2), foot2: CGPoint(x: -29, y: 0))
        case .nohands:
            b.elbow = CGPoint(x: b.shoulder.x - 2, y: b.shoulder.y + 12)
            b.hand = CGPoint(x: b.shoulder.x + 4, y: b.shoulder.y + 24)
        case .swallow:
            b.knee = CGPoint(x: -10, y: 6)
            b.foot = CGPoint(x: -30, y: 12)
        }
        return b
    }

    static let riderCanvas = CGSize(width: 110, height: 110)
    static let riderHip = CGPoint(x: 50, y: 62)

    static func riderAnchor() -> CGPoint {
        CGPoint(x: riderHip.x / riderCanvas.width, y: (riderCanvas.height - riderHip.y) / riderCanvas.height)
    }

    static func rider(skin: Int, pose: Pose, standing: Bool) -> SKTexture {
        cached("rider\(skin)-\(pose.rawValue)-\(standing)") {
            SKTexture(image: render(riderCanvas) { cg in
                drawPerson(cg, look(skin: skin), body(pose, standing: standing), riderHip)
            })
        }
    }

    static func cop() -> SKTexture {
        cached("cop") {
            SKTexture(image: render(riderCanvas) { cg in
                drawPerson(cg, copLook, body(.ride, standing: false), riderHip)
            })
        }
    }

    static func drawPerson(_ cg: CGContext, _ l: Look, _ b: Body, _ hip: CGPoint, phone: Bool = false) {
        func q(_ v: CGPoint) -> CGPoint { CGPoint(x: hip.x + v.x, y: hip.y - v.y) }
        let back = l.suit.darker(0.25)
        limb(cg, [q(.zero), q(b.knee2), q(b.foot2)], back, 8)
        limb(cg, [q(b.foot2), q(CGPoint(x: b.foot2.x + 6, y: b.foot2.y))], l.shoes.darker(0.15), 6)
        limb(cg, [q(b.shoulder), q(CGPoint(x: b.elbow.x - 3, y: b.elbow.y + 2)), q(CGPoint(x: b.hand.x - 3, y: b.hand.y + 1))], back, 6.5)
        limb(cg, [q(.zero), q(b.shoulder)], l.suit, 14)
        limb(cg, [q(CGPoint(x: -1, y: 4)), q(CGPoint(x: b.shoulder.x - 1, y: b.shoulder.y - 3))], l.stripe, 2, outline: false)
        limb(cg, [q(.zero), q(b.knee), q(b.foot)], l.suit, 8.5)
        limb(cg, [q(CGPoint(x: 1, y: 2)), q(b.knee), q(b.foot)], l.stripe, 1.6, outline: false)
        limb(cg, [q(b.foot), q(CGPoint(x: b.foot.x + 7, y: b.foot.y))], l.shoes, 6.5)
        let h = q(b.head)
        if l.hat == 2 {
            circle(cg, CGPoint(x: h.x - 4, y: h.y - 10), 4, UIColor(hex: 0xE2382B), line: 1.5)
            circle(cg, CGPoint(x: h.x + 1, y: h.y - 12), 4.5, UIColor(hex: 0xE2382B), line: 1.5)
            circle(cg, CGPoint(x: h.x + 6, y: h.y - 10), 4, UIColor(hex: 0xE2382B), line: 1.5)
        }
        circle(cg, h, 9, l.skin)
        switch l.hat {
        case 0:
            shape(cg, CGPath(ellipseIn: CGRect(x: h.x - 9, y: h.y - 10, width: 18, height: 10), transform: nil), UIColor(hex: 0x1A1A1E), line: 2)
            shape(cg, rr(CGRect(x: h.x + 3, y: h.y - 4, width: 11, height: 3.5), 1.5), UIColor(hex: 0x1A1A1E), line: 1.5)
        case 1:
            shape(cg, poly([CGPoint(x: h.x - 10, y: h.y - 2), CGPoint(x: h.x - 6, y: h.y - 10), CGPoint(x: h.x + 8, y: h.y - 9),
                            CGPoint(x: h.x + 14, y: h.y - 3)]), UIColor(hex: 0x6F6A66), line: 2)
        case 2:
            shape(cg, poly([CGPoint(x: h.x + 7, y: h.y - 2), CGPoint(x: h.x + 16, y: h.y + 1), CGPoint(x: h.x + 7, y: h.y + 4)]),
                  UIColor(hex: 0xF5B52E), line: 1.5)
            circle(cg, CGPoint(x: h.x + 6, y: h.y + 8), 3, UIColor(hex: 0xE2382B), line: 1.2)
        case 3:
            shape(cg, CGPath(ellipseIn: CGRect(x: h.x - 11, y: h.y - 14, width: 22, height: 9), transform: nil), UIColor(hex: 0x3B4C6B), line: 2)
            shape(cg, rr(CGRect(x: h.x - 9, y: h.y - 8, width: 18, height: 4), 2), UIColor(hex: 0x1D1D22), line: 1.5)
            cg.setFillColor(UIColor(hex: 0xD9B44A).cgColor)
            cg.fillEllipse(in: CGRect(x: h.x - 2, y: h.y - 12, width: 4, height: 4))
        case 4:
            shape(cg, poly([CGPoint(x: h.x - 11, y: h.y + 6), CGPoint(x: h.x - 10, y: h.y - 8), CGPoint(x: h.x, y: h.y - 12),
                            CGPoint(x: h.x + 9, y: h.y - 7), CGPoint(x: h.x + 8, y: h.y), CGPoint(x: h.x - 2, y: h.y - 2)]),
                  UIColor(hex: 0xC8463D), line: 2)
        default:
            break
        }
        cg.setFillColor(ink.cgColor)
        cg.fillEllipse(in: CGRect(x: h.x + 3, y: h.y - 2, width: 2.6, height: 3))
        if l.hat != 2 {
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(1.3)
            cg.move(to: CGPoint(x: h.x + 2, y: h.y + 4.5)); cg.addLine(to: CGPoint(x: h.x + 6, y: h.y + 4))
            cg.strokePath()
        }
        limb(cg, [q(b.shoulder), q(b.elbow), q(b.hand)], l.suit, 7)
        circle(cg, q(b.hand), 3.4, l.skin, line: 1.5)
        if phone {
            shape(cg, rr(CGRect(x: q(b.hand).x - 1, y: q(b.hand).y - 10, width: 7, height: 12), 1.5), UIColor(hex: 0x222228), line: 1.5)
        }
    }

    static func jacket(skin: Int) -> SKTexture {
        cached("jacket\(skin)") {
            let l = look(skin: skin)
            return SKTexture(image: render(CGSize(width: 40, height: 30)) { cg in
                shape(cg, poly([CGPoint(x: 38, y: 4), CGPoint(x: 6, y: 2), CGPoint(x: 2, y: 16), CGPoint(x: 14, y: 26), CGPoint(x: 38, y: 24)]),
                      l.suit.lighter(0.08), line: 2)
                cg.setStrokeColor(l.stripe.cgColor)
                cg.setLineWidth(1.5)
                cg.move(to: CGPoint(x: 34, y: 10)); cg.addLine(to: CGPoint(x: 8, y: 9))
                cg.strokePath()
            })
        }
    }

    // MARK: NPC & props

    static func babushka() -> SKTexture {
        cached("babushka") {
            SKTexture(image: render(CGSize(width: 90, height: 90)) { cg in
                shape(cg, rr(CGRect(x: 4, y: 56, width: 82, height: 7), 3), UIColor(hex: 0x8B5A32))
                limb(cg, [CGPoint(x: 12, y: 62), CGPoint(x: 12, y: 88)], UIColor(hex: 0x3B3B40), 4)
                limb(cg, [CGPoint(x: 78, y: 62), CGPoint(x: 78, y: 88)], UIColor(hex: 0x3B3B40), 4)
                let l = Look(suit: UIColor(hex: 0x6E4A6E), stripe: UIColor(hex: 0x6E4A6E), skin: UIColor(hex: 0xF0C8A8), hat: 4,
                             shoes: UIColor(hex: 0x2A2A2E))
                let b = Body(shoulder: CGPoint(x: -2, y: 24), head: CGPoint(x: 0, y: 35), elbow: CGPoint(x: 6, y: 12), hand: CGPoint(x: 14, y: 8),
                             knee: CGPoint(x: 14, y: 0), foot: CGPoint(x: 13, y: -22), knee2: CGPoint(x: 12, y: -1), foot2: CGPoint(x: 9, y: -22))
                drawPerson(cg, l, b, CGPoint(x: 40, y: 56))
                shape(cg, rr(CGRect(x: 58, y: 40, width: 18, height: 16), 4), UIColor(hex: 0x3F7FBF))
                limb(cg, [CGPoint(x: 61, y: 41), CGPoint(x: 67, y: 32), CGPoint(x: 73, y: 41)], UIColor(hex: 0x3F7FBF), 2, outline: false)
            })
        }
    }

    static func tolyan() -> SKTexture {
        cached("tolyan") {
            SKTexture(image: render(CGSize(width: 70, height: 100)) { cg in
                var b = body(.ride, standing: true)
                b.elbow = CGPoint(x: 14, y: 30)
                b.hand = CGPoint(x: 20, y: 40)
                drawPerson(cg, look(skin: 1), b, CGPoint(x: 30, y: 62), phone: true)
            })
        }
    }

    static func pigeon(_ frame: Int) -> SKTexture {
        cached("pigeon\(frame)") {
            SKTexture(image: render(CGSize(width: 30, height: 24)) { cg in
                let gray = UIColor(hex: 0x8C93A3)
                shape(cg, CGPath(ellipseIn: CGRect(x: 5, y: 9, width: 18, height: 11), transform: nil), gray, line: 1.8)
                circle(cg, CGPoint(x: 22, y: 9), 4.5, UIColor(hex: 0x6E7A8E), line: 1.8)
                shape(cg, poly([CGPoint(x: 26, y: 8), CGPoint(x: 30, y: 10), CGPoint(x: 26, y: 11)]), UIColor(hex: 0xE8A33C), line: 1)
                cg.setFillColor(ink.cgColor)
                cg.fillEllipse(in: CGRect(x: 22, y: 7, width: 2, height: 2))
                if frame == 0 {
                    shape(cg, CGPath(ellipseIn: CGRect(x: 7, y: 11, width: 12, height: 6), transform: nil), gray.darker(0.15), line: 1.2)
                    limb(cg, [CGPoint(x: 13, y: 20), CGPoint(x: 13, y: 24)], UIColor(hex: 0xD9705A), 1.5, outline: false)
                } else {
                    shape(cg, poly([CGPoint(x: 9, y: 12), CGPoint(x: 2, y: 0), CGPoint(x: 18, y: 11)]), gray.darker(0.15), line: 1.2)
                }
            })
        }
    }

    static func copMoped() -> SKTexture {
        cached("copmoped") {
            let v = VehicleInfo.all[1]
            return SKTexture(image: render(bikeCanvas) { cg in
                drawBike(cg, v, UIColor(hex: 0xF2F2F2), -1)
                let c = CGPoint(x: bikeCOM.x - 26, y: bikeCOM.y - 26)
                shape(cg, rr(CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 6), 2), UIColor(hex: 0x3E6FE0), line: 1.5)
                text("ДПС", CGPoint(x: bikeCOM.x + 10, y: bikeCOM.y - 21), size: 6, color: UIColor(hex: 0x2B4FA8))
            })
        }
    }

    static func coin() -> SKTexture {
        cached("coin") {
            SKTexture(image: render(CGSize(width: 26, height: 26)) { cg in
                circle(cg, CGPoint(x: 13, y: 13), 11, UIColor(hex: 0xF7C531))
                circle(cg, CGPoint(x: 13, y: 13), 7, UIColor(hex: 0xFFDD5C), line: 1.2)
                text("₽", CGPoint(x: 13, y: 13), size: 11, color: UIColor(hex: 0xB07A12))
            })
        }
    }

    static func finish() -> SKTexture {
        cached("finish") {
            SKTexture(image: render(CGSize(width: 180, height: 170)) { cg in
                limb(cg, [CGPoint(x: 14, y: 170), CGPoint(x: 14, y: 20)], UIColor(hex: 0x9AA0AA), 6)
                limb(cg, [CGPoint(x: 166, y: 170), CGPoint(x: 166, y: 20)], UIColor(hex: 0x9AA0AA), 6)
                let r = CGRect(x: 6, y: 10, width: 168, height: 36)
                shape(cg, CGPath(rect: r, transform: nil), .white)
                for k in 0..<21 {
                    for j in 0..<2 where (k + j) % 2 == 0 {
                        cg.setFillColor(ink.cgColor)
                        cg.fill(CGRect(x: r.minX + CGFloat(k) * 8, y: r.minY + CGFloat(j) * 6, width: 8, height: 6))
                    }
                }
                text("ФИНИШ", CGPoint(x: 90, y: 34), size: 16, color: UIColor(hex: 0xE5392F))
            })
        }
    }

    static func dot(_ r: CGFloat, _ color: UIColor) -> SKTexture {
        cached("dot\(r)") {
            SKTexture(image: render(CGSize(width: r * 2, height: r * 2)) { cg in
                cg.setFillColor(UIColor.white.cgColor)
                cg.fillEllipse(in: CGRect(x: 0, y: 0, width: r * 2, height: r * 2))
            })
        }
    }

    static func leaf() -> SKTexture {
        cached("leaf") {
            SKTexture(image: render(CGSize(width: 12, height: 8)) { cg in
                cg.setFillColor(UIColor.white.cgColor)
                cg.fillEllipse(in: CGRect(x: 0, y: 0, width: 12, height: 8))
            })
        }
    }
}
