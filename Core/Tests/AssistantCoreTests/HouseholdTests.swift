import Foundation
import XCTest
@testable import AssistantCore

final class HouseholdTests: XCTestCase {
    private let home = "Москва, улица Примерная, 7"
    private let friend = "Москва, Новая улица, 12"

    @MainActor func testProfilePersistsAndTemporaryAddressStaysOutOfIt() async throws {
        let store = TestStore()
        let provider = RecordingPizza()
        let first = make(provider, store)
        try await first.send("Запомни, я живу по адресу: \(home)")
        try await first.send("Домофон иногда не работает, пусть курьер позвонит")
        try await first.send("Люблю тонкое тесто")
        try await first.send("На доставку обычно трачу до 900 ₽ вместе со всеми сборами")

        let reopened = make(provider, store)
        try await reopened.send("Закажи домой вкусную недорогую пиццу")
        XCTAssertEqual(reopened.review()?.cart.address, home)
        XCTAssertEqual(provider.cartNotes.last!, "Домофон иногда не работает, пусть курьер позвонит")
        try await reopened.send("сегодня привези к другу")
        try await reopened.send(friend)
        XCTAssertEqual(reopened.review()?.cart.address, friend)
        XCTAssertNil(provider.cartNotes.last!)
        try await reopened.send("Что ты обо мне помнишь?")
        XCTAssertTrue(reopened.lastText.contains(home))
        XCTAssertTrue(reopened.lastText.contains("900 ₽"))
        XCTAssertFalse(reopened.lastText.contains(friend))
        try await reopened.send("Измени адрес")
        try await reopened.send(friend)
        try await reopened.send("Что ты обо мне помнишь?")
        XCTAssertTrue(reopened.lastText.contains(friend))
        try await reopened.send("Забудь это")
        XCTAssertTrue(reopened.lastText.contains("Что удалить"))
        try await reopened.send("адрес")
        try await reopened.send("Что ты обо мне помнишь?")
        XCTAssertFalse(reopened.lastText.contains(friend))
    }

    @MainActor func testBudgetIncludesFeesAndTimeOverridesPreference() async throws {
        let store = TestStore()
        let provider = RecordingPizza()
        let flow = make(provider, store)
        try await flow.send("Мой адрес: \(home)")
        try await flow.send("Люблю тонкое тесто")
        try await flow.send("Закажи домой пиццу до 900 ₽")
        XCTAssertLessThanOrEqual(try XCTUnwrap(flow.review()?.cart.offer.total), 90_000)
        XCTAssertEqual(flow.review()?.cart.offer.dough, "тонкое")
        try await flow.send("Главное, чтобы привезли за полчаса")
        XCTAssertEqual(flow.review()?.cart.offer.id, "cheeses")
        XCTAssertEqual(flow.review()?.cart.address, home)
        try await flow.send("до 700 ₽")
        XCTAssertNil(flow.flow.activeReviewID)
        XCTAssertTrue(flow.lastText.contains("всеми сборами"))
    }

    @MainActor func testCheaperRetainsAddressSizeAndExplicitTaste() async throws {
        let storage = TestStore()
        let provider = RecordingPizza()
        let flow = make(provider, storage)
        try await flow.send("Мой адрес: \(home)")
        try await flow.send("Закажи Пепперони 30 см")
        XCTAssertEqual(flow.review()?.cart.offer.id, "pepperoni")
        try await flow.send("дороговато, давай дешевле")
        XCTAssertEqual(flow.review()?.cart.offer.id, "lower")
        XCTAssertEqual(flow.review()?.cart.offer.sizeCM, 30)
        XCTAssertEqual(flow.review()?.cart.address, home)
        XCTAssertEqual(flow.review()?.cart.offer.name, "Пепперони")
    }

    @MainActor func testPriceChangeAndLostConnectionInSandboxAfterReopen() async throws {
        let storage = TestStore()
        let sandbox = PizzaSandbox(load: { storage.values["sandbox"] }, save: { storage.values["sandbox"] = $0 })
        sandbox.changePrice = true
        sandbox.loseConnection = true
        let flow = make(sandbox, storage)
        try await flow.send("Мой адрес: \(home)")
        try await flow.send("Закажи недорогую пиццу до 900 ₽")
        let original = try XCTUnwrap(flow.review())
        try await flow.flow.pay(original.id)
        let review = try XCTUnwrap(flow.review())
        XCTAssertNotEqual(original.id, review.id)
        XCTAssertEqual(review.cart.offer.total, original.cart.offer.total + 4_000)
        XCTAssertNil(flow.payment())
        try await flow.flow.pay(original.id)
        XCTAssertNil(flow.payment())
        try await flow.flow.pay(review.id)
        let testPayment = try XCTUnwrap(flow.payment()?.testID)
        XCTAssertNil(flow.receipt())
        try await flow.flow.testPayment(testPayment)
        XCTAssertNil(flow.receipt())
        XCTAssertTrue(flow.lastText.contains("Связь пропала"))

        let restarted = PizzaSandbox(load: { storage.values["sandbox"] }, save: { storage.values["sandbox"] = $0 })
        let recovered = make(restarted, storage)
        try await recovered.send("Закажи ещё пиццу")
        let receipt = try XCTUnwrap(recovered.receipt())
        XCTAssertTrue(receipt.id.hasPrefix("TEST-"))
        XCTAssertTrue(recovered.lastText.contains("Тестовый заказ оформлен"))
        try await recovered.send("Где пицца?")
        XCTAssertEqual(recovered.receipt()?.id, receipt.id)
        let orders = try JSONSerialization.jsonObject(with: XCTUnwrap(storage.values["sandbox"])) as? [String: Any]
        XCTAssertEqual(orders?.count, 1)
    }

    @MainActor func testUsualOrderUsesConfirmedHistoryAndCheaperPriority() async throws {
        let storage = TestStore()
        let provider = RecordingPizza()
        let flow = make(provider, storage)
        try await flow.send("Мой адрес: \(home)")
        try await flow.send("Закажи Пепперони 30 см до 900 ₽")
        let review = try XCTUnwrap(flow.review())
        try await flow.flow.pay(review.id)
        XCTAssertNil(flow.receipt())
        provider.confirmed = true
        try await flow.send("Где пицца?")
        XCTAssertTrue(flow.lastText.contains("Заказ оформлен"))

        let next = make(provider, storage)
        try await next.send("Закажи как обычно, только подешевле")
        XCTAssertEqual(next.review()?.cart.address, home)
        XCTAssertEqual(next.review()?.cart.offer.name, "Пепперони")
        XCTAssertEqual(next.review()?.cart.offer.id, "lower")
        XCTAssertEqual(provider.calls.count, 1)
    }

    @MainActor func testRepeatedChoicePromptsOnceAndOnlyAppliesAfterConsent() async throws {
        let store = TestStore()
        let provider = RecordingPizza()
        let flow = make(provider, store)
        try await flow.send("Мой адрес: \(home)")
        try await flow.send("Люблю пепперони")
        for _ in 0..<3 {
            try await flow.send("Закажи домой пиццу")
            XCTAssertEqual(flow.review()?.cart.offer.name, "Пепперони")
            try await flow.send("Давай маргариту")
            let changed = try XCTUnwrap(flow.review())
            XCTAssertEqual(changed.cart.offer.name, "Маргарита")
            try await flow.flow.pay(changed.id)
            provider.confirmed = true
            try await flow.send("Проверь заказ")
        }
        XCTAssertEqual(flow.texts.filter { $0.contains("В следующий раз") }.count, 1)
        try await flow.send("Да")
        try await flow.send("Закажи домой пиццу")
        XCTAssertEqual(flow.review()?.cart.offer.name, "Маргарита")
    }

    @MainActor func testRegistrationSharesOnlyRequestedFieldsAfterConsent() async throws {
        let store = TestStore()
        let provider = RecordingPizza()
        let flow = make(provider, store)
        try await flow.send("Мой адрес: \(home)")
        try await flow.send("Запомни, меня зовут Тест")
        try await flow.send("Запомни, моя почта test@example.com")
        provider.needsRegistration = true
        try await flow.send("Закажи пиццу")
        let cart = try XCTUnwrap(flow.review())
        try await flow.flow.pay(cart.id)
        XCTAssertTrue(provider.registrationData.isEmpty)
        guard case .deliveryAuthorization(let card) = flow.cards.last else { return XCTFail("Expected registration") }
        XCTAssertEqual(card.prefilled, ["address", "email"])
        try await flow.flow.authorize(card.id)
        XCTAssertEqual(provider.registrationData, ["address": home, "email": "test@example.com"])
        try await flow.send("Продолжи")
        XCTAssertNotEqual(flow.review()?.id, cart.id)
        XCTAssertTrue(provider.calls.isEmpty)
    }

    @MainActor func testFindPizzaThenThinDoughAfterRestart() async throws {
        let storage = TestStore()
        let provider = RecordingPizza()
        let model = RecordingPizzaInterpreter()
        let first = make(provider, storage, model: model)
        try await first.send("Мой адрес: \(home)")
        try await first.send("Найди пиццу домой до 900 рублей")
        XCTAssertEqual(provider.searches.count, 1)
        XCTAssertEqual(provider.searches.first?.address, home)
        XCTAssertEqual(provider.searches.first?.maximumTotal, 90_000)
        XCTAssertNil(provider.searches.first?.dough)

        let restored = make(provider, storage, model: model)
        try await restored.send("Только на тонком тесте")
        XCTAssertEqual(model.turns, [.search, .refine])
        XCTAssertEqual(provider.searches.last?.address, home)
        XCTAssertEqual(provider.searches.last?.maximumTotal, 90_000)
        XCTAssertEqual(provider.searches.last?.dough, "тонкое")
        let review = try XCTUnwrap(restored.review())
        XCTAssertEqual(review.cart.offer.total, 78_900)
        XCTAssertEqual(review.cart.offer.minimumMinutes, 35)
        XCTAssertEqual(review.cart.offer.maximumMinutes, 45)
        XCTAssertTrue(provider.calls.isEmpty)
    }

    @MainActor func testDisconnectedDeliveryReportsBothSavedConstraints() async throws {
        let service = RecordingPizza()
        service.connected = false
        let storage = TestStore()
        let chat = make(service, storage)
        try await chat.send("Найди пиццу домой до 900 рублей")
        XCTAssertTrue(chat.lastText.contains("Доставка не подключена"))
        XCTAssertTrue(chat.lastText.contains("Мой адрес"))
        try await chat.send("Только на тонком тесте")
        XCTAssertTrue(chat.lastText.contains("Доставка не подключена"))
        XCTAssertTrue(chat.lastText.contains("900 ₽"))
        XCTAssertTrue(chat.lastText.contains("тонкое тесто"))
        XCTAssertTrue(service.searches.isEmpty)
        XCTAssertTrue(service.calls.isEmpty)
    }

    func testPaymentSecretsAreRecognizedWithoutTreatingBudgetAsSecret() {
        XCTAssertTrue(Commands.sensitiveEntry("Моя карта 4111 1111 1111 1111"))
        XCTAssertTrue(Commands.sensitiveEntry("CVC 123"))
        XCTAssertTrue(Commands.sensitiveEntry("Код из СМС 123456"))
        XCTAssertFalse(Commands.sensitiveEntry("Закажи в пределах 900 ₽"))
    }

    func testMeetingUsesMessageDateForTomorrowAndRejectsAmbiguousDate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 13)))
        let output = MeetingParser.events(in: "Договорились, завтра в 18:30", received: anchor,
                                          source: "Мама", now: anchor, calendar: calendar)
        let event = try XCTUnwrap(output.first)
        XCTAssertEqual(calendar.component(.day, from: event.start), 29)
        XCTAssertEqual(calendar.component(.hour, from: event.start), 18)
        XCTAssertEqual(calendar.component(.minute, from: event.start), 30)
        XCTAssertTrue(MeetingParser.events(in: "В 18:30", received: anchor, source: "Мама", now: anchor, calendar: calendar).isEmpty)
        XCTAssertEqual(MeetingParser.events(in: "Завтра в 18:30 или в 19:00", received: anchor,
                                           source: "Мама", now: anchor, calendar: calendar).count, 2)
    }

    @MainActor private func make(_ service: PizzaService, _ store: TestStore, model: PizzaInterpreting? = nil) -> Captured {
        Captured(DeliveryConversation(service: service, model: model,
                                      load: { store.values[$0] }, save: { store.values[$0] = $1 }))
    }
}

@MainActor private final class TestStore {
    var values: [String: Data] = [:]
}

@MainActor private final class Captured {
    let flow: DeliveryConversation
    var texts: [String] = []
    var cards: [Card] = []
    var lastText: String { texts.last ?? "" }

    init(_ flow: DeliveryConversation) {
        self.flow = flow
        flow.emit = { [weak self] event in
            if case .assistant(let text, let card) = event {
                self?.texts.append(text)
                if let card { self?.cards.append(card) }
            }
        }
    }

    func send(_ text: String) async throws {
        let used = try await flow.handle(text, lastAddress: nil)
        XCTAssertTrue(used, "Unhandled command: \(text)")
    }
    func review() -> PizzaReviewCard? {
        cards.reversed().compactMap { if case .pizza(let value) = $0 { return value }; return nil }.first
    }
    func payment() -> PaymentCard? {
        cards.reversed().compactMap { if case .pizzaPayment(let value) = $0 { return value }; return nil }.first
    }
    func receipt() -> OrderReceipt? {
        cards.reversed().compactMap { if case .pizzaReceipt(let value) = $0 { return value }; return nil }.first
    }
}

@MainActor private final class RecordingPizzaInterpreter: PizzaInterpreting {
    var turns: [PizzaEdit.Kind] = []

    func pizzaEdit(_ text: String, expected: PizzaEdit.Kind) async throws -> PizzaEdit? {
        turns.append(expected)
        switch expected {
        case .search: return .init(kind: .search, maxRub: 900, dough: nil)
        case .refine: return .init(kind: .refine, maxRub: nil, dough: .thin)
        }
    }
}

@MainActor private final class RecordingPizza: PizzaService {
    let testMode = false
    var connected = true
    var identity: String { connected ? "fixture" : "" }
    var searches: [PizzaSearch] = []
    private let sandbox = PizzaSandbox()
    private var queryCount = 0
    var cartNotes: [String?] = []
    var calls: [UUID] = []
    var confirmed = false
    var needsRegistration = false
    var registrationData: [String: String] = [:]

    func offers(_ search: PizzaSearch) async throws -> [PizzaOffer] {
        searches.append(search)
        queryCount += 1
        let offers = try await sandbox.offers(search)
        let better = PizzaOffer(id: "lower", restaurant: "Другая пиццерия", name: "Пепперони", sizeCM: 30,
                                dough: "тонкое", food: 70_100, delivery: 9_900, fees: 3_000, total: 83_000,
                                minimumMinutes: 40, maximumMinutes: 50,
                                expires: Date().addingTimeInterval(900))
        if queryCount == 1 { return offers }
        return offers + [better]
    }

    func cart(offer: PizzaOffer, address: String, courierNote: String?) async throws -> PizzaCart {
        cartNotes.append(courierNote)
        return try await sandbox.cart(offer: offer, address: address, courierNote: courierNote)
    }
    func refresh(cart: PizzaCart) async throws -> PizzaCart { cart }
    func checkout(cart: PizzaCart, idempotencyKey: UUID) async throws -> CheckoutResult {
        if needsRegistration {
            return .authorization(DeliveryAuthorization(step: .registration, site: URL(string: "https://example.com/register")!,
                                                       fields: ["address", "email", "phone"]))
        }
        confirmed = false
        calls.append(idempotencyKey)
        return .payment(URL(string: "https://example.com/payment")!)
    }
    func authorize(_ step: DeliveryAuthorization, fields: [String: String]) async throws -> URL {
        registrationData = fields
        needsRegistration = false
        return step.site
    }
    func order(idempotencyKey: UUID) async throws -> OrderLookup {
        XCTAssertTrue(calls.contains(idempotencyKey))
        return confirmed ? .confirmed(OrderReceipt(id: "R-\(calls.count)", status: "Готовится", promisedTime: "35–45 мин")) : .pending
    }
    func authorizeTestPayment(idempotencyKey: UUID) async throws { XCTFail("No test payment for this provider") }
}
