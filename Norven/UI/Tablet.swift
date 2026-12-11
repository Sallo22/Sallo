import UIKit
import simd

/// Командирский планшет. Оформление зависит от стороны.
final class TabletController: UIViewController, UIScrollViewDelegate {
    enum Section: String, CaseIterable {
        case map = "Карта", personnel = "Личный состав", economy = "Экономика", warehouses = "Склады",
             transport = "Транспорт", messages = "Сообщения", events = "События", stats = "Статистика",
             talks = "Переговоры", settings = "Настройки"
    }
    private let state: CampaignState
    private let field: TerrainField
    private let playerPos: SIMD3<Float>
    private let onClose: () -> Void
    private let content = UIView()
    private var mapView: UIImageView?
    private var faction: Faction { Faction.of(state.faction) }

    init(state: CampaignState, field: TerrainField, playerPos: SIMD3<Float>, onClose: @escaping () -> Void) {
        self.state = state; self.field = field; self.playerPos = playerPos; self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0, alpha: 0.55)
        let frame = UIView()
        frame.backgroundColor = faction.primary.withAlphaComponent(0.96)
        frame.layer.cornerRadius = 22
        frame.layer.borderWidth = 6
        frame.layer.borderColor = UIColor(white: 0.08, alpha: 1).cgColor
        frame.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(frame)
        NSLayoutConstraint.activate([
            frame.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            frame.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            frame.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            frame.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14)])

        let flag = UIImageView(image: FlagArt.image(faction.id))
        flag.contentMode = .scaleAspectFit
        let title = styledLabel(15, weight: .bold)
        title.text = "\(faction.name.uppercased()) · ПЛАНШЕТ"
        let close = UIButton(type: .system)
        close.setTitle("Закрыть", for: .normal); close.setTitleColor(faction.secondary, for: .normal)
        close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) { self?.onClose() } }, for: .touchUpInside)

        let menu = UIStackView(); menu.axis = .vertical; menu.spacing = 4
        for s in Section.allCases {
            let b = UIButton(type: .system)
            b.setTitle(s.rawValue, for: .normal); b.contentHorizontalAlignment = .left
            b.setTitleColor(faction.secondary, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
            b.addAction(UIAction { [weak self] _ in self?.show(s) }, for: .touchUpInside)
            menu.addArrangedSubview(b)
        }
        content.backgroundColor = UIColor(white: 0.05, alpha: 0.55)
        content.layer.cornerRadius = 12
        content.clipsToBounds = true
        for v in [flag, title, close, menu, content] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; frame.addSubview(v) }
        NSLayoutConstraint.activate([
            flag.leadingAnchor.constraint(equalTo: frame.leadingAnchor, constant: 16), flag.topAnchor.constraint(equalTo: frame.topAnchor, constant: 10),
            flag.widthAnchor.constraint(equalToConstant: 36), flag.heightAnchor.constraint(equalToConstant: 24),
            title.leadingAnchor.constraint(equalTo: flag.trailingAnchor, constant: 10), title.centerYAnchor.constraint(equalTo: flag.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: frame.trailingAnchor, constant: -16), close.centerYAnchor.constraint(equalTo: flag.centerYAnchor),
            menu.leadingAnchor.constraint(equalTo: frame.leadingAnchor, constant: 16), menu.topAnchor.constraint(equalTo: flag.bottomAnchor, constant: 10),
            menu.widthAnchor.constraint(equalToConstant: 130),
            content.leadingAnchor.constraint(equalTo: menu.trailingAnchor, constant: 10), content.topAnchor.constraint(equalTo: flag.bottomAnchor, constant: 10),
            content.trailingAnchor.constraint(equalTo: frame.trailingAnchor, constant: -14), content.bottomAnchor.constraint(equalTo: frame.bottomAnchor, constant: -14)])
        show(.map)
    }

    private func show(_ s: Section) {
        content.subviews.forEach { $0.removeFromSuperview() }
        switch s {
        case .map: showMap()
        case .economy:
            text(Resource.allCases.map { "\($0.title): \(state.stock[$0] ?? 0)" }.joined(separator: "\n")
                 + "\n\n" + faction.economy + "\n\nСклады, транзакции и снабжение — этап 6 (в разработке).")
        case .settings: showSettings()
        case .stats:
            text("Кампания: seed \(state.seed)\nСложность: \(state.difficulty.title)\nДень: \(state.day)\nЗвание: \(faction.ranks[state.rankIndex])\nРепутация: \(state.reputation)")
        default:
            text("\(s.rawValue)\n\nРаздел ещё не реализован. Он появится на следующих этапах разработки — см. STATE.md в репозитории.")
        }
    }

    private func text(_ t: String) {
        let l = styledLabel(15); l.text = t
        l.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(l)
        NSLayoutConstraint.activate([l.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
                                     l.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
                                     l.topAnchor.constraint(equalTo: content.topAnchor, constant: 14)])
    }

    private static var mapCache: [UInt64: UIImage] = [:]

    private func mapImage() -> UIImage {
        if let m = TabletController.mapCache[state.seed] { return m }
        let n = 256
        let half = TerrainField.worldHalf
        var pixels = [UInt8](repeating: 255, count: n * n * 4)
        for j in 0..<n { for i in 0..<n {
            let x = (Float(i) / Float(n - 1) * 2 - 1) * half, z = (Float(j) / Float(n - 1) * 2 - 1) * half
            let h = field.height(x, z)
            var c: SIMD3<Float>
            if field.riverDistance(x, z) < 12 { c = SIMD3(0.25, 0.42, 0.6) }
            else { c = field.color(x, z, h, SIMD3(0, 1, 0)) * (0.75 + clampf(h / 120, -0.2, 0.5)) }
            let o = (j * n + i) * 4
            pixels[o] = UInt8(clampf(c.x, 0, 1) * 255); pixels[o + 1] = UInt8(clampf(c.y, 0, 1) * 255); pixels[o + 2] = UInt8(clampf(c.z, 0, 1) * 255)
        } }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        let img = UIImage(cgImage: cg)
        TabletController.mapCache[state.seed] = img
        return img
    }

    private func showMap() {
        let scroll = UIScrollView()
        scroll.minimumZoomScale = 1; scroll.maximumZoomScale = 6; scroll.delegate = self
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(scroll)
        NSLayoutConstraint.activate([scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                                     scroll.topAnchor.constraint(equalTo: content.topAnchor), scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor)])
        content.layoutIfNeeded()
        let side = min(content.bounds.width, content.bounds.height)
        let iv = UIImageView(image: mapImage())
        iv.frame = CGRect(x: (content.bounds.width - side) / 2, y: 0, width: side, height: side)
        iv.layer.magnificationFilter = .nearest
        let half = CGFloat(TerrainField.worldHalf)
        func pt(_ x: Float, _ z: Float) -> CGPoint { CGPoint(x: (CGFloat(x) / half + 1) / 2 * side, y: (CGFloat(z) / half + 1) / 2 * side) }
        let camp = UIView(frame: CGRect(x: 0, y: 0, width: 8, height: 8)); camp.backgroundColor = faction.secondary; camp.center = pt(0, 0)
        let me = UIView(frame: CGRect(x: 0, y: 0, width: 6, height: 6)); me.backgroundColor = .systemYellow; me.layer.cornerRadius = 3
        me.center = pt(playerPos.x, playerPos.z)
        iv.addSubview(camp); iv.addSubview(me)
        scroll.addSubview(iv); scroll.contentSize = CGSize(width: content.bounds.width, height: side)
        mapView = iv
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { mapView }

    private func showSettings() {
        let stack = UIStackView(); stack.axis = .vertical; stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
                                     stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
                                     stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 14)])
        let sens = styledLabel(14); sens.text = "Чувствительность обзора"
        let slider = UISlider(); slider.minimumValue = 0.3; slider.maximumValue = 2.5; slider.value = Settings.current.lookSensitivity
        slider.addAction(UIAction { _ in Settings.current.lookSensitivity = slider.value }, for: .valueChanged)
        let inv = UISwitch(); inv.isOn = Settings.current.invertY
        inv.addAction(UIAction { _ in Settings.current.invertY = inv.isOn }, for: .valueChanged)
        let invRow = UIStackView(arrangedSubviews: [{ let l = styledLabel(14); l.text = "Инверсия по вертикали"; return l }(), inv])
        let note = styledLabel(12); note.text = "Качество графики и 60 к/с меняются в настройках главного меню."
        [sens, slider, invRow, note].forEach(stack.addArrangedSubview)
    }
}
