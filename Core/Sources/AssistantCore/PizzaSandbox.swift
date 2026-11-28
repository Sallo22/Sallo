import Foundation

/// Local test provider. It has no network or payment integration.
@MainActor public final class PizzaSandbox: PizzaService {
    public let identity = "local-pizza-sandbox-v1"
    public let testMode = true
    private let save: (Data) throws -> Void
    private let now: () -> Date
    private var orders: [String: TestOrder] = [:]
    private var repriced = Set<String>()
    public var changePrice = false
    public var loseConnection = false

    private struct TestOrder: Codable {
        let number: String
        let time: String
        var paid: Bool
    }

    public init(load: () -> Data? = { nil }, save: @escaping (Data) throws -> Void = { _ in },
                now: @escaping () -> Date = Date.init) {
        self.save = save
        self.now = now
        if let data = load(), let decoded = try? JSONDecoder().decode([String: TestOrder].self, from: data) { orders = decoded }
    }

    public func offers(_ search: PizzaSearch) async throws -> [PizzaOffer] {
        let expires = now().addingTimeInterval(900)
        return [
            PizzaOffer(id: "pepperoni", restaurant: "Тестовая пиццерия", name: "Пепперони", sizeCM: 30,
                       dough: "тонкое", food: 72_000, delivery: 9_900, fees: 3_000, total: 84_900,
                       minimumMinutes: 35, maximumMinutes: 45, expires: expires),
            PizzaOffer(id: "margherita", restaurant: "Тестовая пиццерия", name: "Маргарита", sizeCM: 30,
                       dough: "тонкое", food: 66_000, delivery: 9_900, fees: 3_000, total: 78_900,
                       minimumMinutes: 35, maximumMinutes: 45, expires: expires),
            PizzaOffer(id: "cheeses", restaurant: "Тестовая быстрая пиццерия", name: "Четыре сыра", sizeCM: 30,
                       dough: "пышное", food: 70_000, delivery: 12_000, fees: 3_000, total: 85_000,
                       minimumMinutes: 20, maximumMinutes: 29, expires: expires),
            PizzaOffer(id: "large", restaurant: "Тестовая пиццерия", name: "Маргарита", sizeCM: 35,
                       dough: "тонкое", food: 79_900, delivery: 9_900, fees: 3_000, total: 92_800,
                       minimumMinutes: 35, maximumMinutes: 45, expires: expires)
        ]
    }

    public func cart(offer: PizzaOffer, address: String, courierNote: String?) async throws -> PizzaCart {
        PizzaCart(id: UUID().uuidString, version: "1|\(offer.id)", address: address, offer: offer)
    }

    public func refresh(cart: PizzaCart) async throws -> PizzaCart {
        guard changePrice, repriced.insert(cart.id).inserted else { return cart }
        let old = cart.offer
        let new = PizzaOffer(id: old.id, restaurant: old.restaurant, name: old.name, sizeCM: old.sizeCM,
                             dough: old.dough, food: old.food + 4_000, delivery: old.delivery, fees: old.fees, total: old.total + 4_000,
                             minimumMinutes: old.minimumMinutes, maximumMinutes: old.maximumMinutes, expires: now().addingTimeInterval(900))
        return PizzaCart(id: cart.id, version: "2|\(old.id)", address: cart.address, offer: new)
    }

    public func checkout(cart: PizzaCart, idempotencyKey: UUID) async throws -> CheckoutResult {
        let key = idempotencyKey.uuidString
        if orders[key] == nil {
            var revised = orders
            revised[key] = TestOrder(number: "TEST-\(key.prefix(8))", time: cart.offer.estimate, paid: false)
            try write(revised)
        }
        return .testPayment
    }

    public func authorize(_ step: DeliveryAuthorization, fields: [String: String]) async throws -> URL {
        throw AssistantIssue("В тестовом режиме вход не нужен.")
    }

    public func order(idempotencyKey: UUID) async throws -> OrderLookup {
        guard let order = orders[idempotencyKey.uuidString] else { return .pending }
        if !order.paid { return .testPayment }
        return .confirmed(OrderReceipt(id: order.number, status: "Тестовое подтверждение", promisedTime: order.time))
    }

    public func authorizeTestPayment(idempotencyKey: UUID) async throws {
        let key = idempotencyKey.uuidString
        guard var order = orders[key] else { throw AssistantIssue("Тестовая сессия оплаты не найдена.") }
        if order.paid { return }
        order.paid = true
        var revised = orders
        revised[key] = order
        try write(revised)
        if loseConnection { throw URLError(.networkConnectionLost) }
    }

    private func write(_ revised: [String: TestOrder]) throws {
        try save(JSONEncoder().encode(revised))
        orders = revised
    }
}
