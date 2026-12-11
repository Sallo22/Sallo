import UIKit

enum FactionID: String, Codable, CaseIterable { case norven, veltar }

/// Две вымышленные стороны. Символика, имена и звания придуманы для игры.
struct Faction {
    let id: FactionID
    let name: String
    let adjective: String
    let primary: UIColor
    let secondary: UIColor
    let accent: UIColor
    let ranks: [String]
    let givenNames: [String]
    let surnames: [String]
    let cityNames: [String]
    let townNames: [String]
    let villageNames: [String]
    let baseName: String
    let economy: String

    static let norven = Faction(
        id: .norven, name: "Норвен", adjective: "норвенский",
        primary: UIColor(hex: 0x24394A), secondary: UIColor(hex: 0xC9D3D6), accent: UIColor(hex: 0x7FB2C4),
        ranks: ["Рядовой", "Капрал", "Сержант", "Лейтенант", "Капитан", "Командор"],
        givenNames: ["Эйвар", "Торстен", "Ингмар", "Хальвен", "Сигрид", "Альвина", "Ренвальд", "Кьяра", "Остен", "Линнея", "Брандт", "Ульвен", "Мэйлин", "Тордис", "Эрланд", "Вигго"],
        surnames: ["Хольмвик", "Стенборг", "Ростальд", "Вальмер", "Эрмунд", "Тральвин", "Нордеск", "Скольвер", "Ильвенс", "Граннер", "Фьеллан", "Остраг"],
        cityNames: ["Эрдвальд"], townNames: ["Сольвик", "Мьёрнхольм"], villageNames: ["Каллахольм", "Тиндра", "Вестерби", "Ольмен"],
        baseName: "Учебный лагерь «Северный»",
        economy: "Лес, металл и топливо. Дорогая еда, крепкая промышленность."
    )

    static let veltar = Faction(
        id: .veltar, name: "Вельтар", adjective: "вельтарский",
        primary: UIColor(hex: 0x8A4B2E), secondary: UIColor(hex: 0xE8D6B0), accent: UIColor(hex: 0x6E7B3A),
        ranks: ["Стрелок", "Старший стрелок", "Декурион", "Сотник", "Префект", "Легат"],
        givenNames: ["Ринальдо", "Кассиан", "Луцелла", "Мирена", "Арвин", "Теодор", "Ведрана", "Орсо", "Фьяма", "Дамиан", "Селестра", "Марек", "Ливиа", "Тассо", "Эмилен", "Казимо"],
        surnames: ["Валлерано", "Кастрини", "Морвелли", "Аддарио", "Сантерра", "Брунелли", "Ортези", "Галлардо", "Феррунти", "Дельмаро", "Россетти", "Пальвани"],
        cityNames: ["Мирасоль"], townNames: ["Ведрана", "Калвера"], villageNames: ["Орвальда", "Тесселла", "Брунико", "Сан-Фаро"],
        baseName: "Форт «Ласточка»",
        economy: "Хлеб, масло и торговля. Мало топлива, сильное сельское хозяйство."
    )

    static func of(_ id: FactionID) -> Faction { id == .norven ? norven : veltar }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

enum FlagArt {
    private static var cache: [FactionID: UIImage] = [:]
    private static let lock = NSLock()

    static func image(_ id: FactionID) -> UIImage {
        lock.lock(); defer { lock.unlock() }
        if let cached = cache[id] { return cached }
        let size = CGSize(width: 384, height: 256)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let c = context.cgContext
            let f = Faction.of(id)
            f.primary.setFill(); c.fill(CGRect(origin: .zero, size: size))
            if id == .norven {
                // Светлая полоса и четырёхлучевая северная звезда.
                f.secondary.setFill(); c.fill(CGRect(x: 0, y: 150, width: size.width, height: 26))
                f.accent.setFill(); c.fill(CGRect(x: 0, y: 176, width: size.width, height: 8))
                let center = CGPoint(x: 120, y: 98)
                let star = UIBezierPath()
                for i in 0..<8 {
                    let r: CGFloat = i % 2 == 0 ? 62 : 14
                    let a = CGFloat(i) * .pi / 4 - .pi / 2
                    let p = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
                    i == 0 ? star.move(to: p) : star.addLine(to: p)
                }
                star.close(); f.secondary.setFill(); star.fill()
            } else {
                // Оливковый шеврон и светлая башня.
                let chevron = UIBezierPath()
                chevron.move(to: .zero); chevron.addLine(to: CGPoint(x: 150, y: 128))
                chevron.addLine(to: CGPoint(x: 0, y: 256)); chevron.close()
                f.accent.setFill(); chevron.fill()
                f.secondary.setFill()
                c.fill(CGRect(x: 236, y: 92, width: 44, height: 96))
                for i in 0..<3 { c.fill(CGRect(x: 230 + CGFloat(i) * 20, y: 74, width: 12, height: 22)) }
                f.primary.setFill(); c.fill(CGRect(x: 251, y: 150, width: 14, height: 38))
                f.secondary.setFill(); c.fill(CGRect(x: 0, y: 236, width: size.width, height: 20))
            }
        }
        cache[id] = image
        return image
    }
}
