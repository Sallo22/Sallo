import Foundation

enum Difficulty: String, Codable, CaseIterable {
    case easy, medium, hard, expert
    var title: String {
        switch self { case .easy: "Лёгкий"; case .medium: "Средний"; case .hard: "Сложный"; case .expert: "Эксперт" }
    }
    var startMoney: Int { [.easy: 12000, .medium: 8000, .hard: 5000, .expert: 3500][self]! }
    var enemyAggression: Float { [.easy: 0.35, .medium: 0.55, .hard: 0.75, .expert: 0.9][self]! }
}

enum Resource: String, Codable, CaseIterable {
    case money, food, fuel, medicine, materials, ammo
    var title: String {
        switch self {
        case .money: "Деньги"; case .food: "Еда"; case .fuel: "Топливо"
        case .medicine: "Медикаменты"; case .materials: "Материалы"; case .ammo: "Боеприпасы"
        }
    }
}

/// Сохраняемое состояние кампании. Версия формата проверяется при загрузке.
struct CampaignState: Codable {
    static let formatVersion = 1
    var version = CampaignState.formatVersion
    var seed: UInt64
    var faction: FactionID
    var difficulty: Difficulty
    var day = 1
    var timeOfDay: Float = 8.5
    var rankIndex = 0
    var reputation = 0
    var stock: [Resource: Int]
    var playerX: Float = 0, playerY: Float = 0, playerZ: Float = 0, playerYaw: Float = 0
    var objective = "Осмотрите учебный лагерь и найдите штаб."
    var created = Date()

    static func new(seed: UInt64, faction: FactionID, difficulty: Difficulty) -> CampaignState {
        let s: [Resource: Int] = [.money: difficulty.startMoney, .food: 400, .fuel: 300, .medicine: 120, .materials: 500, .ammo: 900]
        return CampaignState(seed: seed, faction: faction, difficulty: difficulty, stock: s)
    }
}
