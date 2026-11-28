import Foundation

struct PersonalProfile: Codable {
    enum Field: String, CaseIterable, Codable {
        case address = "Домашний адрес"
        case courier = "Инструкция курьеру"
        case dough = "Тесто"
        case budget = "Бюджет доставки"
        case pizza = "Любимая пицца"
        case scooter = "Самокат"
        case usual = "Обычный заказ"
        case name = "Имя для регистрации"
        case phone = "Телефон для регистрации"
        case email = "Почта для регистрации"
    }

    var address: String?
    var courier: String?
    var dough: String?
    var budget: Int?
    var pizza: String?
    var scooter: String?
    var name: String?
    var phone: String?
    var email: String?
    var usualName: String?
    var usualSize: Int?
    var lastField: Field?
    var lastReplacement: String?
    var repetitions = 0
    var suggested: [String] = []

    var entries: [(Field, String)] {
        Field.allCases.compactMap { field in
            let value: String?
            switch field {
            case .address: value = address
            case .courier: value = courier
            case .dough: value = dough
            case .budget: value = budget.map(PizzaOffer.rubles)
            case .pizza: value = pizza
            case .scooter: value = scooter
            case .name: value = name
            case .phone: value = phone
            case .email: value = email
            case .usual:
                value = usualName.map { name in usualSize.map { "\(name), \($0) см" } ?? name }
            }
            return value.map { (field, $0) }
        }
    }

    mutating func remove(_ field: Field) {
        switch field {
        case .address: address = nil
        case .courier: courier = nil
        case .dough: dough = nil
        case .budget: budget = nil
        case .pizza: pizza = nil; lastReplacement = nil; repetitions = 0
        case .scooter: scooter = nil
        case .name: name = nil
        case .phone: phone = nil
        case .email: email = nil
        case .usual: usualName = nil; usualSize = nil
        }
        if lastField == field { lastField = nil }
    }

    static func field(in command: String) -> Field? {
        if command.contains("имя") { return .name }
        if command.contains("телефон") { return .phone }
        if command.contains("почт") || command.contains("email") { return .email }
        if command.contains("адрес") || command.contains("переехал") { return .address }
        if command.contains("курьер") || command.contains("домофон") { return .courier }
        if command.contains("тест") { return .dough }
        if command.contains("бюджет") || command.contains("₽") { return .budget }
        if command.contains("обычный заказ") || command.contains("как обычно") { return .usual }
        if command.contains("пицц") || command.contains("маргарит") { return .pizza }
        if command.contains("самокат") || command.contains("ninebot") { return .scooter }
        return nil
    }
}
