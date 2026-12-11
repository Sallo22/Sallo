import UIKit

// MARK: - Surfaces

enum Surface: Int {
    case asphalt, snow, ice, mud, sand, puddle

    /// Grip multiplier for traction and braking force.
    var grip: CGFloat {
        switch self {
        case .asphalt: return 1.0
        case .snow: return 0.55
        case .ice: return 0.16
        case .mud: return 0.6
        case .sand: return 0.8
        case .puddle: return 0.35
        }
    }

    /// Velocity damping per second while a wheel rolls on it.
    var drag: CGFloat {
        switch self {
        case .asphalt: return 0.0
        case .snow: return 0.22
        case .ice: return 0.0
        case .mud: return 1.0
        case .sand: return 1.5
        case .puddle: return 0.25
        }
    }

    var brake: CGFloat {
        switch self {
        case .asphalt: return 1.0
        case .snow: return 0.45
        case .ice: return 0.12
        case .mud: return 0.8
        case .sand: return 0.9
        case .puddle: return 0.35
        }
    }

    var title: String {
        switch self {
        case .asphalt: return "Асфальт"
        case .snow: return "Снег"
        case .ice: return "Лёд!"
        case .mud: return "Грязь"
        case .sand: return "Песок"
        case .puddle: return "Лужа!"
        }
    }
}

// MARK: - Locations

struct Palette {
    let skyTop: UIColor
    let skyBottom: UIColor
    let far: UIColor
    let house: UIColor
    let houseDark: UIColor
    let window: UIColor
    let windowLit: UIColor
    let tree: UIColor
    let trunk: UIColor
    let fence: UIColor
    let ground: UIColor
    let groundDark: UIColor
    let road: UIColor
    let roadEdge: UIColor
}

enum Weather { case clear, snow, leaves, dust }

struct LocationInfo {
    let id: Int
    let name: String
    let subtitle: String
    let patches: [Surface]
    let patchChance: CGFloat
    let wind: CGFloat
    let difficulty: CGFloat
    let length: CGFloat
    let night: Bool
    let snowy: Bool
    let weather: Weather
    let palette: Palette

    static let all: [LocationInfo] = [
        LocationInfo(id: 0, name: "Зимний двор", subtitle: "Снег и лёд: тормоза хуже, легко перевернуться",
                     patches: [.snow, .snow, .ice], patchChance: 0.55, wind: 160, difficulty: 1.0, length: 9000,
                     night: false, snowy: true, weather: .snow,
                     palette: Palette(skyTop: UIColor(hex: 0x8FB0D6), skyBottom: UIColor(hex: 0xE4EDF6),
                                      far: UIColor(hex: 0xB9C9DC), house: UIColor(hex: 0xD8C7B0),
                                      houseDark: UIColor(hex: 0xAE9C86), window: UIColor(hex: 0x5D6F86),
                                      windowLit: UIColor(hex: 0xFFE3A1), tree: UIColor(hex: 0x2F5D50),
                                      trunk: UIColor(hex: 0x5B4033), fence: UIColor(hex: 0x9AA79E),
                                      ground: UIColor(hex: 0xEEF3F9), groundDark: UIColor(hex: 0xC3D0DF),
                                      road: UIColor(hex: 0x55565E), roadEdge: UIColor(hex: 0x7C7E88))),
        LocationInfo(id: 1, name: "Ночной город", subtitle: "Тёплые фонари, лужи, большие трамплины",
                     patches: [.puddle], patchChance: 0.3, wind: 90, difficulty: 1.4, length: 11000,
                     night: true, snowy: false, weather: .clear,
                     palette: Palette(skyTop: UIColor(hex: 0x0B1430), skyBottom: UIColor(hex: 0x2E3D6E),
                                      far: UIColor(hex: 0x1D2648), house: UIColor(hex: 0x2B3150),
                                      houseDark: UIColor(hex: 0x1C2038), window: UIColor(hex: 0x3A4266),
                                      windowLit: UIColor(hex: 0xFFC766), tree: UIColor(hex: 0x1B2B30),
                                      trunk: UIColor(hex: 0x2A211C), fence: UIColor(hex: 0x3B4156),
                                      ground: UIColor(hex: 0x3B342E), groundDark: UIColor(hex: 0x2A2521),
                                      road: UIColor(hex: 0x3D3E46), roadEdge: UIColor(hex: 0x6A6658))),
        LocationInfo(id: 2, name: "Осенние гаражи", subtitle: "Грязь, лужи и сильный ветер",
                     patches: [.mud, .puddle, .mud], patchChance: 0.5, wind: 300, difficulty: 1.6, length: 12000,
                     night: false, snowy: false, weather: .leaves,
                     palette: Palette(skyTop: UIColor(hex: 0xD99A5E), skyBottom: UIColor(hex: 0xF5DDAE),
                                      far: UIColor(hex: 0xC99A78), house: UIColor(hex: 0x9C6B4E),
                                      houseDark: UIColor(hex: 0x6F4A36), window: UIColor(hex: 0x4D3B33),
                                      windowLit: UIColor(hex: 0xFFD58A), tree: UIColor(hex: 0xD9772B),
                                      trunk: UIColor(hex: 0x4A3226), fence: UIColor(hex: 0x7E6A5A),
                                      ground: UIColor(hex: 0x6B4A2F), groundDark: UIColor(hex: 0x4E3522),
                                      road: UIColor(hex: 0x4F4C4C), roadEdge: UIColor(hex: 0x77706A))),
        LocationInfo(id: 3, name: "Дачный карьер", subtitle: "Песок вязнет, огромные прыжки",
                     patches: [.sand, .sand, .puddle], patchChance: 0.55, wind: 200, difficulty: 2.0, length: 13000,
                     night: false, snowy: false, weather: .dust,
                     palette: Palette(skyTop: UIColor(hex: 0x5DB6F2), skyBottom: UIColor(hex: 0xD6F0FF),
                                      far: UIColor(hex: 0x9FC7A6), house: UIColor(hex: 0xC98F5A),
                                      houseDark: UIColor(hex: 0x8E5F3A), window: UIColor(hex: 0x6FA8C9),
                                      windowLit: UIColor(hex: 0xBFE6FF), tree: UIColor(hex: 0x4E9A3E),
                                      trunk: UIColor(hex: 0x6A4A2C), fence: UIColor(hex: 0xB98A55),
                                      ground: UIColor(hex: 0xDDBB72), groundDark: UIColor(hex: 0xB8924F),
                                      road: UIColor(hex: 0x5A5856), roadEdge: UIColor(hex: 0x86827A))),
    ]
}

// MARK: - Vehicles

enum VehicleKind { case pitbike, moped, bmx, scooter, quad }

struct VehicleInfo {
    let id: Int
    let kind: VehicleKind
    let name: String
    let desc: String
    let price: Int
    let mass: CGFloat
    let engine: CGFloat
    let maxSpeed: CGFloat
    let wheelie: CGFloat
    let airSpin: CGFloat
    let toughness: CGFloat
    let wheelBase: CGFloat
    let wheelR: CGFloat
    let noise: CGFloat
    let standing: Bool

    static let all: [VehicleInfo] = [
        VehicleInfo(id: 0, kind: .pitbike, name: "Питбайк", desc: "Золотая середина. Любит вилли.", price: 0,
                    mass: 1.0, engine: 520, maxSpeed: 760, wheelie: 70, airSpin: 11, toughness: 1.0,
                    wheelBase: 60, wheelR: 14, noise: 1.0, standing: false),
        VehicleInfo(id: 1, kind: .moped, name: "Мопед «Альфа»", desc: "Тяжёлый и тупой, но не переворачивается.", price: 500,
                    mass: 1.35, engine: 430, maxSpeed: 650, wheelie: 58, airSpin: 7.5, toughness: 1.35,
                    wheelBase: 64, wheelR: 15, noise: 1.3, standing: false),
        VehicleInfo(id: 2, kind: .bmx, name: "BMX", desc: "Без мотора и шума. Крутится как юла.", price: 800,
                    mass: 0.7, engine: 330, maxSpeed: 560, wheelie: 64, airSpin: 15, toughness: 0.85,
                    wheelBase: 50, wheelR: 13, noise: 0.1, standing: true),
        VehicleInfo(id: 3, kind: .scooter, name: "Электросамокат", desc: "Резкий старт, слабая подвеска.", price: 1200,
                    mass: 0.75, engine: 600, maxSpeed: 640, wheelie: 62, airSpin: 12, toughness: 0.7,
                    wheelBase: 46, wheelR: 9, noise: 0.3, standing: true),
        VehicleInfo(id: 4, kind: .quad, name: "Квадроцикл", desc: "Танк. Жёсткие приземления не страшны.", price: 2000,
                    mass: 1.7, engine: 560, maxSpeed: 720, wheelie: 64, airSpin: 7, toughness: 1.9,
                    wheelBase: 66, wheelR: 17, noise: 1.5, standing: false),
    ]
}

// MARK: - Skins, paint, stickers

struct SkinInfo {
    let id: Int
    let name: String
    let price: Int
    static let all: [SkinInfo] = [
        SkinInfo(id: 0, name: "Колян", price: 0),
        SkinInfo(id: 1, name: "Толян", price: 300),
        SkinInfo(id: 2, name: "Петух", price: 700),
    ]
}

enum Paints {
    static let colors: [UIColor] = [
        UIColor(hex: 0xE5392F), UIColor(hex: 0x2F7DE5), UIColor(hex: 0x2FB35A), UIColor(hex: 0xF2B632),
        UIColor(hex: 0x1F1F24), UIColor(hex: 0xF2F2F2), UIColor(hex: 0x9B4DE0), UIColor(hex: 0xF27A2F),
    ]
    static let names = ["Красный", "Синий", "Зелёный", "Жёлтый", "Чёрный", "Белый", "Фиолет", "Оранж"]
}

struct StickerInfo {
    let id: Int
    let name: String
    let price: Int
    static let all: [StickerInfo] = [
        StickerInfo(id: 0, name: "Пламя", price: 150),
        StickerInfo(id: 1, name: "Звезда", price: 150),
        StickerInfo(id: 2, name: "«РАЙОН»", price: 250),
        StickerInfo(id: 3, name: "Номер 77", price: 200),
        StickerInfo(id: 4, name: "Огурец", price: 300),
        StickerInfo(id: 5, name: "Молния", price: 200),
    ]
}

enum Upgrade: Int, CaseIterable {
    case engine, suspension, tires
    var title: String {
        switch self {
        case .engine: return "Двигатель"
        case .suspension: return "Подвеска"
        case .tires: return "Резина"
        }
    }
    var hint: String {
        switch self {
        case .engine: return "разгон и скорость"
        case .suspension: return "держит жёсткие посадки"
        case .tires: return "сцепление на льду и в грязи"
        }
    }
    static let maxLevel = 5
    static func price(level: Int) -> Int { 150 * (level + 1) + 50 * level * level }
}

// MARK: - Save

struct SaveData: Codable {
    var coins = 0
    var vehicle = 0
    var ownedVehicles: [Int] = [0]
    var skin = 0
    var ownedSkins: [Int] = [0]
    var paint = 0
    var sticker = -1
    var ownedStickers: [Int] = []
    var upgrades: [Int] = [0, 0, 0]
    var unlocked = 1
    var best: [String: Int] = [:]
    var location = 0
    var freeRide = false
    var cargo = false
}

@MainActor
enum Store {
    private static let key = "stunt.save.v1"
    static var data: SaveData = load()

    private static func load() -> SaveData {
        guard let raw = UserDefaults.standard.data(forKey: key),
              let d = try? JSONDecoder().decode(SaveData.self, from: raw) else { return SaveData() }
        return d
    }

    static func save() {
        if let raw = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(raw, forKey: key)
        }
    }

    static func level(_ u: Upgrade) -> Int { data.upgrades.indices.contains(u.rawValue) ? data.upgrades[u.rawValue] : 0 }

    static func bestKey(location: Int, free: Bool) -> String { "\(location)-\(free ? "free" : "run")" }
}

// MARK: - Helpers

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    func mix(_ other: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }

    func darker(_ t: CGFloat = 0.25) -> UIColor { mix(.black, t) }
    func lighter(_ t: CGFloat = 0.25) -> UIColor { mix(.white, t) }
}

struct RNG {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x9E3779B97F4A7C15 }

    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func f() -> CGFloat { CGFloat(next() >> 11) / CGFloat(UInt64(1) << 53) }
    mutating func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * f() }
    mutating func chance(_ p: CGFloat) -> Bool { f() < p }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
    mutating func pick<T>(_ a: [T]) -> T { a[int(a.count)] }
}

func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
