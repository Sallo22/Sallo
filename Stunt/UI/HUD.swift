import SpriteKit

enum UIFonts {
    static let heavy = "AvenirNext-Heavy"
    static let bold = "AvenirNext-DemiBold"
}

func makeLabel(_ text: String, size: CGFloat, color: UIColor = .white, font: String = UIFonts.heavy,
               align: SKLabelHorizontalAlignmentMode = .center) -> SKLabelNode {
    let l = SKLabelNode(text: text)
    l.fontName = font
    l.fontSize = size
    l.fontColor = color
    l.horizontalAlignmentMode = align
    l.verticalAlignmentMode = .center
    return l
}

/// Label with a dark cartoon outline (drawn as offset copies).
@MainActor
final class OutlinedLabel: SKNode {
    private let main: SKLabelNode
    private var shadows: [SKLabelNode] = []

    init(_ text: String, size: CGFloat, color: UIColor = .white, align: SKLabelHorizontalAlignmentMode = .center) {
        main = makeLabel(text, size: size, color: color, align: align)
        super.init()
        let d = max(1.5, size / 14)
        for o in [CGPoint(x: d, y: 0), CGPoint(x: -d, y: 0), CGPoint(x: 0, y: d), CGPoint(x: 0, y: -d), CGPoint(x: d, y: -d * 1.6)] {
            let s = makeLabel(text, size: size, color: Art.ink, align: align)
            s.position = o
            addChild(s)
            shadows.append(s)
        }
        addChild(main)
    }

    required init?(coder: NSCoder) { fatalError() }

    var text: String {
        get { main.text ?? "" }
        set { main.text = newValue; shadows.forEach { $0.text = newValue } }
    }

    var color: UIColor {
        get { main.fontColor ?? .white }
        set { main.fontColor = newValue }
    }
}

@MainActor
final class Button: SKNode {
    let size: CGSize
    private let bg: SKShapeNode
    private let label: OutlinedLabel
    var action: (() -> Void)?
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?
    var enabled = true { didSet { alpha = enabled ? 1 : 0.45 } }

    init(_ text: String, size: CGSize, color: UIColor, fontSize: CGFloat = 18, action: (() -> Void)? = nil) {
        self.size = size
        bg = SKShapeNode(path: Art.rr(CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height),
                                      min(18, size.height / 2)))
        bg.fillColor = color
        bg.strokeColor = Art.ink
        bg.lineWidth = 3
        label = OutlinedLabel(text, size: fontSize)
        self.action = action
        super.init()
        let shade = SKShapeNode(path: bg.path!)
        shade.fillColor = Art.ink
        shade.strokeColor = .clear
        shade.position = CGPoint(x: 0, y: -4)
        addChild(shade)
        addChild(bg)
        addChild(label)
        isUserInteractionEnabled = true
    }

    required init?(coder: NSCoder) { fatalError() }

    var text: String {
        get { label.text }
        set { label.text = newValue }
    }

    var color: UIColor {
        get { bg.fillColor }
        set { bg.fillColor = newValue }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard enabled else { return }
        setScale(0.93)
        onDown?()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        setScale(1)
        guard enabled else { return }
        onUp?()
        if let t = touches.first, let p = parent {
            let loc = t.location(in: p)
            if abs(loc.x - position.x) < size.width / 2 + 10 && abs(loc.y - position.y) < size.height / 2 + 10 {
                action?()
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        setScale(1)
        if enabled { onUp?() }
    }
}

/// In-ride heads-up display. Lives on the camera, so coordinates are screen points around the centre.
@MainActor
final class HUD: SKNode {
    let score = OutlinedLabel("0", size: 30)
    let combo = OutlinedLabel("", size: 18, color: UIColor(hex: 0xFFE14D))
    let coins = OutlinedLabel("0", size: 20, color: UIColor(hex: 0xFFD54A), align: .right)
    let wind = OutlinedLabel("", size: 13, align: .left)
    let lives = OutlinedLabel("", size: 16, align: .left)
    let copWarn = OutlinedLabel("УЧАСТКОВЫЙ!", size: 18, color: UIColor(hex: 0x8FB4FF))
    let pause: Button
    let trick: Button
    private let healthBar = SKSpriteNode(color: UIColor(hex: 0x55D16A), size: CGSize(width: 120, height: 10))
    private let noiseBar = SKSpriteNode(color: UIColor(hex: 0xFF9A3C), size: CGSize(width: 120, height: 8))
    private let progressFill = SKSpriteNode(color: UIColor(hex: 0xFFE14D), size: CGSize(width: 10, height: 6))
    private let progressBack = SKShapeNode()
    private let gasHint = OutlinedLabel("ГАЗ ▶", size: 15)
    private let brakeHint = OutlinedLabel("◀ ТОРМОЗ", size: 15)
    private let popupRoot = SKNode()
    private var progressWidth: CGFloat = 300
    private let showProgress: Bool

    init(showProgress: Bool) {
        self.showProgress = showProgress
        pause = Button("II", size: CGSize(width: 46, height: 40), color: UIColor(hex: 0x6C7A96), fontSize: 18)
        trick = Button("ТРЮК", size: CGSize(width: 104, height: 58), color: UIColor(hex: 0xE5392F), fontSize: 20)
        super.init()
        zPosition = 100
        for n in [score, combo, coins, wind, lives, copWarn, gasHint, brakeHint] as [SKNode] { addChild(n) }
        addChild(pause)
        addChild(trick)
        addChild(popupRoot)
        copWarn.isHidden = true
        gasHint.alpha = 0.55
        brakeHint.alpha = 0.55
        for b in [healthBar, noiseBar] { b.anchorPoint = CGPoint(x: 0, y: 0.5) }
        progressFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        addChild(healthBar)
        addChild(noiseBar)
        if showProgress {
            addChild(progressBack)
            addChild(progressFill)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var frameBoxes: [SKShapeNode] = []

    func layout(size: CGSize, insets: UIEdgeInsets) {
        let l = -size.width / 2 + max(16, insets.left + 4)
        let r = size.width / 2 - max(16, insets.right + 4)
        let top = size.height / 2 - max(14, insets.top)
        let bottom = -size.height / 2 + max(12, insets.bottom)
        pause.position = CGPoint(x: l + 23, y: top - 22)
        score.position = CGPoint(x: 0, y: top - 26)
        combo.position = CGPoint(x: 0, y: top - 60)
        coins.position = CGPoint(x: r, y: top - 22)
        healthBar.position = CGPoint(x: l + 56, y: top - 14)
        noiseBar.position = CGPoint(x: l + 56, y: top - 30)
        lives.position = CGPoint(x: l + 56, y: top - 48)
        wind.position = CGPoint(x: l, y: bottom + 86)
        copWarn.position = CGPoint(x: l + 80, y: 0)
        trick.position = CGPoint(x: 0, y: bottom + 40)
        gasHint.position = CGPoint(x: r - 60, y: bottom + 18)
        brakeHint.position = CGPoint(x: l + 60, y: bottom + 18)
        frameBoxes.forEach { $0.removeFromParent() }
        frameBoxes = []
        for (bar, w, h) in [(healthBar, CGFloat(120), CGFloat(10)), (noiseBar, CGFloat(120), CGFloat(8))] {
            let box = SKShapeNode(path: Art.rr(CGRect(x: bar.position.x - 2, y: bar.position.y - h / 2 - 2, width: w + 4, height: h + 4), 4))
            box.strokeColor = Art.ink
            box.lineWidth = 2
            box.fillColor = UIColor.black.withAlphaComponent(0.35)
            box.zPosition = -1
            addChild(box)
            frameBoxes.append(box)
        }
        let icons = [("♥", healthBar.position), ("📢", noiseBar.position)]
        for (s, p) in icons {
            let lab = makeLabel(s, size: 11)
            lab.position = CGPoint(x: p.x - 12, y: p.y)
            addChild(lab)
        }
        if showProgress {
            progressWidth = min(300, size.width * 0.32)
            progressBack.path = Art.rr(CGRect(x: -progressWidth / 2 - 2, y: top - 88 - 5, width: progressWidth + 4, height: 10), 5)
            progressBack.fillColor = UIColor.black.withAlphaComponent(0.35)
            progressBack.strokeColor = Art.ink
            progressBack.lineWidth = 2
            progressFill.position = CGPoint(x: -progressWidth / 2, y: top - 88)
        }
    }

    func update(health: CGFloat, noise: CGFloat, progress: CGFloat, windValue: CGFloat, gas: Bool, brake: Bool) {
        healthBar.size.width = 120 * clamp(health / 100, 0, 1)
        healthBar.color = health > 50 ? UIColor(hex: 0x55D16A) : (health > 25 ? UIColor(hex: 0xF2C230) : UIColor(hex: 0xE5392F))
        noiseBar.size.width = 120 * clamp(noise / 100, 0, 1)
        progressFill.size.width = max(4, progressWidth * clamp(progress, 0, 1))
        let strength = abs(windValue)
        if strength < 25 {
            wind.text = "Штиль"
        } else {
            let arrows = String(repeating: windValue > 0 ? "→" : "←", count: strength > 200 ? 3 : (strength > 100 ? 2 : 1))
            wind.text = "Ветер \(arrows)"
        }
        gasHint.alpha = gas ? 1 : 0.5
        brakeHint.alpha = brake ? 1 : 0.5
    }

    func popup(_ text: String, color: UIColor = .white, size: CGFloat = 24, y: CGFloat = 60) {
        let l = OutlinedLabel(text, size: size, color: color)
        let shift = CGFloat(popupRoot.children.count % 3) * 26
        l.position = CGPoint(x: 0, y: y - shift)
        l.setScale(0.3)
        popupRoot.addChild(l)
        l.run(.sequence([.scale(to: 1.1, duration: 0.12), .scale(to: 1, duration: 0.08), .wait(forDuration: 0.9),
                         .group([.moveBy(x: 0, y: 30, duration: 0.4), .fadeOut(withDuration: 0.4)]), .removeFromParent()]))
    }
}

/// Modal panel used for pause and results.
@MainActor
final class Panel: SKNode {
    init(size: CGSize, title: String, lines: [String], buttons: [(String, UIColor, () -> Void)]) {
        super.init()
        zPosition = 200
        let dim = SKSpriteNode(color: UIColor.black.withAlphaComponent(0.5), size: CGSize(width: size.width * 2, height: size.height * 2))
        addChild(dim)
        let w = min(440, size.width - 60)
        let h = min(size.height - 30, CGFloat(130 + lines.count * 28 + 70))
        let box = SKShapeNode(path: Art.rr(CGRect(x: -w / 2, y: -h / 2, width: w, height: h), 22))
        box.fillColor = UIColor(hex: 0xFFF6E0)
        box.strokeColor = Art.ink
        box.lineWidth = 4
        addChild(box)
        let t = OutlinedLabel(title, size: 28, color: UIColor(hex: 0xFFC93C))
        t.position = CGPoint(x: 0, y: h / 2 - 34)
        addChild(t)
        for (i, s) in lines.enumerated() {
            let l = makeLabel(s, size: 18, color: Art.ink, font: UIFonts.bold)
            l.position = CGPoint(x: 0, y: h / 2 - 76 - CGFloat(i) * 28)
            addChild(l)
        }
        let bw = min(130, (w - 30) / CGFloat(max(1, buttons.count)) - 10)
        for (i, b) in buttons.enumerated() {
            let btn = Button(b.0, size: CGSize(width: bw, height: 46), color: b.1, fontSize: 16, action: b.2)
            btn.position = CGPoint(x: (CGFloat(i) - CGFloat(buttons.count - 1) / 2) * (bw + 12), y: -h / 2 + 38)
            addChild(btn)
        }
    }

    required init?(coder: NSCoder) { fatalError() }
}
