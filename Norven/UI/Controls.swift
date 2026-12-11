import UIKit

/// Сенсорное управление: плавающий джойстик слева, обзор свайпом справа, кнопки действий.
final class TouchControls: UIView {
    var onMove: ((SIMD2<Float>) -> Void)?
    var onLook: ((CGPoint) -> Void)?
    private var stickTouch: UITouch?
    private var lookTouch: UITouch?
    private var stickOrigin = CGPoint.zero
    private var lastLook = CGPoint.zero
    private let stickBase = UIView()
    private let stickKnob = UIView()
    private let stickRadius: CGFloat = 60

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        for (v, size, alpha) in [(stickBase, 2 * stickRadius, 0.18), (stickKnob, 56, 0.45)] as [(UIView, CGFloat, CGFloat)] {
            v.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            v.layer.cornerRadius = size / 2
            v.backgroundColor = UIColor(white: 1, alpha: alpha)
            v.layer.borderColor = UIColor(white: 1, alpha: 0.5).cgColor
            v.layer.borderWidth = 1.5
            v.isUserInteractionEnabled = false
            v.isHidden = true
            addSubview(v)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            if p.x < bounds.width * 0.42, stickTouch == nil {
                stickTouch = t; stickOrigin = p
                stickBase.center = p; stickKnob.center = p
                stickBase.isHidden = false; stickKnob.isHidden = false
            } else if lookTouch == nil {
                lookTouch = t; lastLook = p
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            if t === stickTouch {
                var d = CGPoint(x: p.x - stickOrigin.x, y: p.y - stickOrigin.y)
                let len = hypot(d.x, d.y)
                if len > stickRadius { d = CGPoint(x: d.x / len * stickRadius, y: d.y / len * stickRadius) }
                stickKnob.center = CGPoint(x: stickOrigin.x + d.x, y: stickOrigin.y + d.y)
                onMove?(SIMD2(Float(d.x / stickRadius), Float(-d.y / stickRadius)))
            } else if t === lookTouch {
                onLook?(CGPoint(x: p.x - lastLook.x, y: p.y - lastLook.y))
                lastLook = p
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            if t === stickTouch {
                stickTouch = nil; stickBase.isHidden = true; stickKnob.isHidden = true
                onMove?(.zero)
            } else if t === lookTouch { lookTouch = nil }
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }
}

/// Круглая полупрозрачная кнопка в стиле стороны.
final class RoundButton: UIButton {
    var handler: (() -> Void)?
    var isOn = false { didSet { backgroundColor = isOn ? tint.withAlphaComponent(0.75) : UIColor(white: 0.08, alpha: 0.45) } }
    private let tint: UIColor

    init(_ title: String, size: CGFloat, tint: UIColor, handler: @escaping () -> Void) {
        self.tint = tint
        self.handler = handler
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        setTitle(title, for: .normal)
        titleLabel?.font = .systemFont(ofSize: size > 70 ? 14 : 12, weight: .semibold)
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.6
        titleLabel?.textAlignment = .center
        titleLabel?.numberOfLines = 2
        layer.cornerRadius = size / 2
        layer.borderWidth = 1.5
        layer.borderColor = tint.withAlphaComponent(0.9).cgColor
        backgroundColor = UIColor(white: 0.08, alpha: 0.45)
        addAction(UIAction { [weak self] _ in self?.handler?() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }
}

func styledLabel(_ size: CGFloat, weight: UIFont.Weight = .regular) -> UILabel {
    let l = UILabel()
    l.font = .systemFont(ofSize: size, weight: weight)
    l.textColor = .white
    l.shadowColor = UIColor(white: 0, alpha: 0.7)
    l.shadowOffset = CGSize(width: 0, height: 1)
    l.numberOfLines = 0
    return l
}
