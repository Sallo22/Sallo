#if DEBUG
import Foundation
import SwiftUI
import AssistantCore

@MainActor struct QwenSmokeView: View {
    let restored: Bool
    @State private var result = "Проверяю Qwen…"

    var body: some View {
        Text(result)
            .padding()
            .task { await verify() }
    }

    private func verify() async {
        let home = "Москва, Тестовая улица, 12"
        let defaults = UserDefaults(suiteName: "app.ladno.qwen.smoke")!
        let qwen = LocalQwen(defaults: defaults)
        let interpreter = QwenSmokeInterpreter(qwen)
        let service = QwenSmokeDelivery()
        let chat = Conversation(tools: LiveTools(), pizza: service, pizzaModel: interpreter,
                                loadPrivate: { defaults.data(forKey: $0) },
                                savePrivate: { defaults.set($1, forKey: $0) })
        var lastMessage = ""
        var cart: PizzaCart?
        chat.emit = { event in
            if case .assistant(let message, let card) = event {
                lastMessage = message
                if case .pizza(let review) = card { cart = review.cart }
            }
        }
        do {
            if restored {
                try require(qwen.selected && qwen.available, "Выбор модели не восстановился после перезапуска.")
            } else {
                try await qwen.selectInstalledModelForSmokeTest()
                await chat.submit("Мой адрес: \(home)")
                await chat.submit("Найди пиццу домой до 900 рублей")
                try require(interpreter.edits == [.init(kind: .search, maxRub: 900, dough: nil)],
                            "Первый ответ Qwen: \(interpreter.edits)")
                try require(service.searches.count == 1 && service.searches[0].address == home &&
                            service.searches[0].maximumTotal == 90_000 && service.searches[0].dough == nil,
                            "Первый запрос не дошёл до службы доставки с адресом и потолком цены.")
            }
            await chat.submit("Только на тонком тесте")
            try require(interpreter.edits.last == .init(kind: .refine, maxRub: nil, dough: .thin),
                        "Уточнение Qwen: \(interpreter.edits)")
            let query = service.searches.last
            try require(query?.address == home && query?.maximumTotal == 90_000 && query?.dough == "тонкое",
                        "Уточнение изменило адрес или бюджет.")
            try require(cart?.offer.total == 78_900 && cart?.offer.minimumMinutes == 35 && cart?.offer.maximumMinutes == 45 &&
                        cart?.offer.dough == "тонкое" && service.checkoutCount == 0,
                        "Сумма и время должны приходить из сервиса, а оплата ждать подтверждения.")
            if !restored {
                service.connected = false
                await chat.submit("Только на тонком тесте")
                try require(lastMessage.contains("Доставка не подключена"), "Чат не сообщил об отсутствии доставки.")
            }
            result = "Проверка Qwen пройдена"
            try publish(["passed": true, "restored": restored, "turns": interpreter.edits.count])
        } catch {
            result = error.localizedDescription
            try? publish(["passed": false, "message": result])
        }
    }

    private func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw AssistantIssue(message) }
    }

    private func publish(_ output: [String: Any]) throws {
        let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        try JSONSerialization.data(withJSONObject: output).write(
            to: documents.appendingPathComponent("qwen-smoke.json"), options: .atomic
        )
    }
}

@MainActor private final class QwenSmokeInterpreter: PizzaInterpreting {
    let model: LocalQwen
    var edits: [PizzaEdit] = []

    init(_ model: LocalQwen) { self.model = model }

    func pizzaEdit(_ text: String, expected: PizzaEdit.Kind) async throws -> PizzaEdit? {
        let edit = try await model.pizzaEdit(text, expected: expected)
        if let edit { edits.append(edit) }
        return edit
    }
}

@MainActor private final class QwenSmokeDelivery: PizzaService {
    let testMode = true
    var connected = true
    var identity: String { connected ? "qwen-smoke-delivery" : "" }
    var searches: [PizzaSearch] = []
    var checkoutCount = 0

    func offers(_ search: PizzaSearch) async throws -> [PizzaOffer] {
        searches.append(search)
        let expiry = Date().addingTimeInterval(600)
        return [
            PizzaOffer(id: "cheap", restaurant: "Тест доставки", name: "Сырная", sizeCM: 30,
                       dough: "пышное", food: 65_000, delivery: 5_000, fees: 0, total: 70_000,
                       minimumMinutes: 25, maximumMinutes: 35, expires: expiry),
            PizzaOffer(id: "thin", restaurant: "Тест доставки", name: "Маргарита", sizeCM: 30,
                       dough: "тонкое", food: 73_900, delivery: 5_000, fees: 0, total: 78_900,
                       minimumMinutes: 35, maximumMinutes: 45, expires: expiry)
        ]
    }

    func cart(offer: PizzaOffer, address: String, courierNote: String?) async throws -> PizzaCart {
        PizzaCart(id: offer.id, version: "1", address: address, offer: offer)
    }

    func refresh(cart: PizzaCart) async throws -> PizzaCart { cart }

    func checkout(cart: PizzaCart, idempotencyKey: UUID) async throws -> CheckoutResult {
        checkoutCount += 1
        return .pending
    }

    func authorize(_ step: DeliveryAuthorization, fields: [String: String]) async throws -> URL {
        throw AssistantIssue("Вход не предусмотрен в проверке Qwen.")
    }

    func order(idempotencyKey: UUID) async throws -> OrderLookup { .pending }

    func authorizeTestPayment(idempotencyKey: UUID) async throws {
        throw AssistantIssue("Оплата не предусмотрена в проверке Qwen.")
    }
}
#endif
