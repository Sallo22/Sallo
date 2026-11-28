import Foundation
import XCTest
@testable import AssistantCore

final class ConversationTests: XCTestCase {
    @MainActor func testWorkshopThenSecondOnFoot() async {
        let tools = FixtureTools()
        let (chat, events) = conversation(tools)
        await chat.submit("Найди, где рядом починить самокат")
        XCTAssertEqual(tools.placesSearches, ["Ремонт самокатов"])
        guard case .places(let results) = events.cards.last else { return XCTFail("Missing places") }
        XCTAssertEqual(results.map(\.name), ["Мастерская А", "Мастерская Б"])
        await chat.submit("Проложи маршрут до второй пешком")
        guard case .route(let route) = events.cards.last else { return XCTFail("Missing route") }
        XCTAssertEqual(route.destination.name, "Мастерская Б")
        XCTAssertEqual(route.seconds, 720)
        XCTAssertEqual(tools.lastDestination, "Мастерская Б")
        await chat.submit("Как дойти туда пешком?")
        XCTAssertEqual(tools.lastDestination, "Мастерская Б")
    }

    @MainActor func testUnreadReadEditReplyAndConfirm() async {
        let tools = FixtureTools()
        let (chat, events) = conversation(tools)
        await chat.submit("Кто написал?")
        guard case .inbox(let items) = events.cards.last else { return XCTFail("Missing unread items") }
        XCTAssertEqual(items.first?.preview, "Ты уже дома?")
        await chat.submit("Прочитай первое")
        XCTAssertTrue(events.assistant.last?.contains("Напиши, когда доберёшься.") == true)
        await chat.submit("Ответь маме текстом: Я уже дома")
        guard case .draft(let original) = events.cards.last else { return XCTFail("Missing draft") }
        XCTAssertEqual(original.recipient.name, "Мама")
        XCTAssertEqual(original.replyID, 91)
        XCTAssertTrue(tools.sends.isEmpty)
        chat.replaceDraft(original.id, body: "Я дома, всё хорошо")
        await chat.approve(original.id)
        XCTAssertTrue(tools.sends.isEmpty)
        await chat.submit("Да, отправляй!")
        XCTAssertEqual(tools.sends.map(\.body), ["Я дома, всё хорошо"])
        XCTAssertTrue(events.assistant.last?.hasPrefix("Отправлено") == true)
    }

    @MainActor func testTwoContactsWithSameName() async {
        let tools = FixtureTools()
        tools.contacts.append(Recipient(id: 42, name: "Мама", detail: "@second"))
        let (chat, events) = conversation(tools)
        await chat.submit("Ответь маме: Буду в семь")
        guard case .choices(let choices) = events.cards.last else { return XCTFail("Missing choice") }
        XCTAssertEqual(choices, ["Мама · @first", "Мама · @second"])
        XCTAssertTrue(tools.sends.isEmpty)
        await chat.submit("Второй")
        guard case .draft(let draft) = events.cards.last else { return XCTFail("Missing draft") }
        XCTAssertEqual(draft.recipient.id, 42)
        await chat.submit("Да отправляй")
        XCTAssertEqual(tools.sends.map(\.recipient.id), [42])
    }

    @MainActor func testDeniedLocationUsesTypedStart() async {
        let tools = FixtureTools()
        let (chat, events) = conversation(tools)
        await chat.submit("Найди мастерскую рядом")
        tools.hasLocation = false
        await chat.submit("До второй пешком")
        XCTAssertTrue(events.assistant.last?.contains("адрес") == true)
        XCTAssertNil(tools.lastDestination)
        await chat.submit("Москва, Тверская улица, 7")
        guard case .route(let route) = events.cards.last else { return XCTFail("Missing route") }
        XCTAssertEqual(route.destination.name, "Мастерская Б")
        XCTAssertEqual(route.start, Point(55.76, 37.61))
    }

    @MainActor func testDownloadThenSavedMessagesAndNamedRoutine() async {
        let tools = FixtureTools()
        let (chat, events) = conversation(tools)
        await chat.submit("Скачай файл https://example.com/clip.mp4")
        guard case .file(let url) = events.cards.last else { return XCTFail("Missing file") }
        XCTAssertEqual(url.lastPathComponent, "clip.mp4")
        await chat.submit("Пришли в Избранное")
        guard case .draft(let draft) = events.cards.last else { return XCTFail("Missing file draft") }
        XCTAssertEqual(draft.file, url)
        XCTAssertEqual(draft.recipient.name, "Избранное")
        await chat.submit("Да, отправляй")
        XCTAssertEqual(tools.sends.count, 1)
        await chat.submit("Назови цепочку «Мой ролик»")
        await chat.submit("Мой ролик")
        guard case .draft(let savedRoutineDraft) = events.cards.last else { return XCTFail("Missing routine draft") }
        XCTAssertEqual(savedRoutineDraft.file, url)
        XCTAssertEqual(tools.downloadCount, 2)
    }

    @MainActor func testLostNetworkCheckNeverDispatchesSecondSend() async {
        let tools = FixtureTools()
        tools.delivery = .pending
        let (chat, events) = conversation(tools)
        await chat.submit("Ответь маме: Скоро буду")
        await chat.submit("Да, отправляй")
        XCTAssertEqual(tools.sends.count, 1)
        XCTAssertFalse(events.assistant.contains { $0.hasPrefix("Отправлено") })
        await chat.submit("Повтори отправку")
        XCTAssertEqual(tools.sends.count, 1)
        XCTAssertFalse(events.assistant.contains { $0.hasPrefix("Отправлено") })
        tools.delivery = .confirmed(122)
        let (reopened, reopenedEvents) = conversation(tools)
        await reopened.submit("Проверь отправку")
        XCTAssertEqual(tools.sends.count, 1)
        XCTAssertTrue(reopenedEvents.assistant.last?.hasPrefix("Отправлено") == true)
    }

    @MainActor func testManualBrowserContinuationAndActualProcessingStatus() async {
        let tools = FixtureTools()
        tools.assetStatus = .processing("Сервис обрабатывает файл · 37%")
        let (chat, events) = conversation(tools)
        await chat.submit("Забери готовый ролик и пришли в Избранное")
        XCTAssertTrue(events.assistant.last?.contains("37%") == true)
        XCTAssertEqual(tools.downloadCount, 0)
        tools.assetStatus = .manual(URL(string: "https://example.com/login")!)
        await chat.submit("Забери готовый ролик и пришли в Избранное")
        guard case .browser = events.cards.last else { return XCTFail("Missing browser step") }
        await chat.browserSaved(URL(fileURLWithPath: "/tmp/other.mp4"), from: URL(string: "https://unrelated.example"))
        XCTAssertTrue(tools.sends.isEmpty)
        guard case .file = events.cards.last else { return XCTFail("An unrelated file must stay separate") }
        await chat.browserSaved(URL(fileURLWithPath: "/tmp/render.mp4"), from: URL(string: "https://example.com/login"))
        guard case .draft(let draft) = events.cards.last else { return XCTFail("Missing resumed draft") }
        XCTAssertEqual(draft.file?.lastPathComponent, "render.mp4")
    }

    @MainActor func testModelReceivesContextAndPrivateEntriesStayOut() async {
        let tools = FixtureTools()
        let model = FixtureModel()
        let (chat, events) = conversation(tools, model: model)
        await chat.submit("Найди мастерскую рядом")
        await chat.submit("Отсюда до варианта номер два")
        XCTAssertEqual(model.lastContext?.placeCount, 2)
        XCTAssertEqual(tools.lastDestination, "Мастерская Б")
        await chat.submit("Мой пароль: secret")
        XCTAssertFalse(events.user.joined().contains("secret"))
        XCTAssertEqual(model.inputs, ["Отсюда до варианта номер два"])
    }

    @MainActor private func conversation(_ tools: FixtureTools, model: FixtureModel? = nil) -> (Conversation, Events) {
        let key = UUID().uuidString
        let defaults = UserDefaults(suiteName: key)!
        let chat = Conversation(tools: tools, model: model, defaults: defaults)
        let events = Events()
        chat.emit = { event in
            switch event {
            case .assistant(let text, let card):
                events.assistant.append(text)
                if let card { events.cards.append(card) }
            case .user(let text): events.user.append(text)
            default: break
            }
        }
        return (chat, events)
    }
}

@MainActor private final class Events {
    var assistant: [String] = []
    var user: [String] = []
    var cards: [Card] = []
}

@MainActor private final class FixtureModel: IntentModel {
    var lastContext: ConversationContext?
    var inputs: [String] = []
    func parse(_ text: String, context: ConversationContext) async throws -> Intent? {
        inputs.append(text)
        lastContext = context
        return Intent(.walk, index: 2)
    }
}

@MainActor private final class FixtureTools: AssistantTools {
    var hasLocation = true
    var lastDestination: String?
    var placesSearches: [String] = []
    var contacts = [Recipient(id: 41, name: "Мама", detail: "@first")]
    var sends: [Draft] = []
    var delivery: Delivery = .confirmed(113)
    var assetStatus: AssetStatus = .ready(URL(string: "https://example.com/clip.mp4")!)
    var downloadCount = 0
    func currentLocation() async throws -> Point {
        guard hasLocation else { throw LocationIssue.unavailable }
        return Point(55.75, 37.61)
    }
    func places(_ query: String, near: Point?) async throws -> [Place] {
        placesSearches.append(query)
        if near == nil { return [Place(name: "Тверская улица, 7", address: query, point: Point(55.76, 37.61))] }
        return [
            Place(name: "Мастерская А", address: "Улица А, 1", point: Point(55.75, 37.61)),
            Place(name: "Мастерская Б", address: "Улица Б, 2", point: Point(55.75, 37.63))
        ]
    }
    func walk(from: Point, to: Place) async throws -> WalkingRoute {
        lastDestination = to.name
        return WalkingRoute(start: from, destination: to, seconds: 720, meters: 900, path: [from, to.point])
    }
    func search(_ query: String) async throws -> [Source] { [] }
    func unread() async throws -> [InboxItem] {
        [InboxItem(recipient: contacts[0], messageID: 91, unread: 2, preview: "Ты уже дома?")]
    }
    func read(_ item: InboxItem) async throws -> String { "Ты уже дома? Напиши, когда доберёшься." }
    func recipients(_ query: String) async throws -> [Recipient] { query == "Мама" ? contacts : [] }
    func savedMessages() async throws -> Recipient { Recipient(id: 3, name: "Избранное") }
    func deliver(_ draft: Draft) async throws -> Delivery { sends.append(draft); return delivery }
    func checkDelivery() async throws -> (Draft, Delivery)? { sends.last.map { ($0, delivery) } }
    func asset(_ query: String?) async throws -> AssetStatus { assetStatus }
    func download(_ url: URL, useSiteSession: Bool) async throws -> URL {
        downloadCount += 1
        return URL(fileURLWithPath: "/tmp/" + url.lastPathComponent)
    }
}
