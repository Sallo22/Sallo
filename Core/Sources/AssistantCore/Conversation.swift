import Foundation

@MainActor public final class Conversation {
    public enum Event {
        case user(String)
        case assistant(String, Card?)
        case progress(String)
        case speak(String)
    }

    private enum Selection {
        case place([Place])
        case read([InboxItem])
        case reply([Recipient], String?)
        case meeting([Meeting])
        var labels: [String] {
            switch self {
            case .place(let values): return values.map { "\($0.name) · \($0.address)" }
            case .read(let values): return values.map { $0.recipient.label }
            case .reply(let values, _): return values.map(\.label)
            case .meeting(let values): return values.map { "\($0.source) · \($0.start.formatted(date: .abbreviated, time: .shortened))" }
            }
        }
    }

    private enum LocationTask {
        case search(String)
        case walk(Place)
        case workshop(String)
    }

    private let tools: AssistantTools
    private let model: IntentModel?
    private let personal: PersonalTaskTools?
    private let household: DeliveryConversation?
    private var lastKnownAddress: String?
    private var readMessage: InboxItem?
    private var meeting: Meeting?
    private let loadRoutine: (String) -> Intent?
    private let saveRoutine: (String, Intent) throws -> Void
    public var emit: (Event) -> Void = { _ in }
    private var places: [Place] = []
    private var inbox: [InboxItem] = []
    private var recipient: Recipient?
    private var replyID: Int64?
    private var destination: Place?
    private var file: URL?
    private var latestDraft: Draft?
    private var uncertain: Draft?
    private var selection: Selection?
    private var locationTask: LocationTask?
    private var waitingForDestination = false
    private var recipientWaitingForBody: Recipient?
    private var awaitingBrowser = false
    private var sendAfterBrowser = false
    private var browserQuery: String?
    private var browserPage: URL?
    private var lastDownloadQuery: String?
    private var lastAssistant: String?
    private var lastSequence: Intent?
    private var recent: [Action] = []

    public init(tools: AssistantTools, model: IntentModel? = nil, defaults: UserDefaults = .standard,
                loadRoutine: ((String) -> Intent?)? = nil, saveRoutine: ((String, Intent) throws -> Void)? = nil,
                pizza: PizzaService? = nil, pizzaModel: PizzaInterpreting? = nil, personal: PersonalTaskTools? = nil,
                loadPrivate: @escaping (String) -> Data? = { _ in nil },
                savePrivate: @escaping (String, Data) throws -> Void = { _, _ in }) {
        self.tools = tools
        self.model = model
        self.personal = personal
        household = pizza.map { DeliveryConversation(service: $0, model: pizzaModel, load: loadPrivate, save: savePrivate) }
        self.loadRoutine = loadRoutine ?? { name in
            guard let data = defaults.data(forKey: "conversation.routine.\(name)") else { return nil }
            return try? JSONDecoder().decode(Intent.self, from: data)
        }
        self.saveRoutine = saveRoutine ?? { name, intent in
            defaults.set(try JSONEncoder().encode(intent), forKey: "conversation.routine.\(name)")
        }
        household?.emit = { [weak self] event in
            if case .assistant(let text, let card) = event { self?.say(text, card) }
            else { self?.emit(event) }
        }
    }

    public func submit(_ input: String) async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if Commands.sensitiveEntry(text) || (Commands.local(text)?.body.map(Commands.sensitiveEntry) ?? false) ||
            (household?.hasPaymentContext == true && Commands.captures(#"^[0-9]{3}$"#, in: text) != nil) {
            say("Пароли, платёжные данные и коды вводи в окне сервиса.")
            return
        }
        let display = text.replacingOccurrences(of: #"https://[^\s<>"]+"#, with: "[ссылка]", options: .regularExpression)
        emit(.user(display))
        let command = Commands.normalized(text)
        do {
            if try await household?.handle(text, lastAddress: lastKnownAddress) == true {
                clearDraftAndQuestion()
                return
            }
            if try await handlePersonal(text, command: command) { return }
            if ["отмена", "отмени", "не отправляй"].contains(command) {
                clearDraftAndQuestion()
                awaitingBrowser = false
                sendAfterBrowser = false
                say("Действие отменено.")
            } else if ["прочитай вслух", "прочти вслух", "озвучь ответ"].contains(command) {
                if let lastAssistant { emit(.speak(lastAssistant)) }
            } else if Commands.isConfirmation(command) {
                if let meeting { try await addMeeting(meeting.id); return }
                guard let draft = latestDraft else { say("Сейчас нет черновика для подтверждения."); return }
                try await confirm(draft.id)
            } else if ["проверь отправку", "проверь статус отправки", "повтори отправку"].contains(command) {
                emit(.progress("Проверяю отправку в Telegram"))
                guard let (draft, state) = try await tools.checkDelivery() else {
                    uncertain = nil
                    say("Сейчас нет отправки для проверки.")
                    return
                }
                showDelivery(state, for: uncertain?.id == draft.id ? uncertain ?? draft : draft)
            } else if ["продолжи", "продолжить", "я вошел", "я вошла"].contains(command), awaitingBrowser {
                try await continueBrowser()
            } else if let name = Commands.captures(#"^(?:назови|сохрани)(?:\s+(?:эту )?(?:цепочку|сценарий))?\s+[«"]?(.+?)[»"]?$"#, in: text)?.first, let lastSequence {
                let key = Commands.normalized(name)
                guard !key.isEmpty, key.count <= 60 else { say("Дай цепочке короткое имя."); return }
                try saveRoutine(key, lastSequence)
                say("Сохранил цепочку «\(key)». Чтобы запустить её, напиши или произнеси это имя.")
            } else if let routine = loadRoutine(command) {
                clearDraftAndQuestion()
                try await run(routine)
            } else if let selection, let index = Commands.ordinal(command), Commands.local(text) == nil {
                try await select(index, selection: selection)
            } else if let locationTask, Commands.local(text) == nil {
                try await useAddress(text, for: locationTask)
            } else if waitingForDestination, Commands.local(text) == nil {
                waitingForDestination = false
                try await run(Intent(.walk, query: text))
            } else if let waiting = recipientWaitingForBody, Commands.local(text) == nil {
                recipientWaitingForBody = nil
                prepare(Draft(recipient: waiting, body: text, replyID: replyID))
            } else {
                clearDraftAndQuestion()
                if let local = Commands.local(text) {
                    if [.download, .downloadAndSend].contains(local.action), local.query == nil,
                       ["тот ролик", "этот ролик", "тот файл", "этот файл"].contains(where: { command.contains($0) }) {
                        try await run(Intent(local.action, query: lastDownloadQuery))
                    } else { try await run(local) }
                } else if let model, Commands.httpsURL(text) == nil {
                    emit(.progress("Разбираю запрос"))
                    let context = ConversationContext(placeCount: places.count, inboxCount: inbox.count,
                        hasRecipient: recipient != nil, hasFile: file != nil, recentActions: recent)
                    try await run(try await model.parse(text, context: context) ?? Intent(.unknown))
                } else {
                    try await run(Intent(.unknown))
                }
            }
        } catch {
            report(error)
        }
    }

    public var activePizzaReviewID: UUID? { household?.activeReviewID }
    public var activePizzaAuthorizationID: UUID? { household?.activeAuthorizationID }
    public var activeMeetingID: UUID? { meeting?.id }

    public func payPizza(_ id: UUID) async {
        do { try await household?.pay(id) } catch { report(error) }
    }

    public func authorizeDelivery(_ id: UUID) async {
        do { try await household?.authorize(id) } catch { report(error) }
    }

    public func testPizzaPayment(_ id: UUID) async {
        do { try await household?.testPayment(id) } catch { report(error) }
    }

    public func checkPizza() async {
        do { try await household?.status() } catch { report(error) }
    }

    public func saveMeeting(_ id: UUID) async {
        do { try await addMeeting(id) } catch { report(error) }
    }

    private func addMeeting(_ id: UUID) async throws {
        guard let meeting, meeting.id == id, let personal else { return }
        emit(.progress("Сохраняю событие в календаре"))
        let title = try await personal.addMeeting(meeting)
        self.meeting = nil
        say("Событие «\(title)» добавлено в календарь.")
    }

    public func approve(_ id: UUID) async {
        do { try await confirm(id) } catch { report(error) }
    }
    public func replaceDraft(_ id: UUID, body: String) {
        guard let draft = latestDraft, draft.id == id, draft.body != nil else { return }
        let content = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        guard !Commands.sensitiveEntry(content) else { say("Введи пароль или код только в окне входа."); return }
        prepare(Draft(recipient: draft.recipient, body: content, replyID: draft.replyID))
    }
    public func discard(_ id: UUID) {
        guard latestDraft?.id == id else { return }
        latestDraft = nil
        say("Черновик отменён.")
    }
    public func selectCurrent(_ number: Int, matching labels: [String]) async {
        guard let selection, selection.labels == labels else { return }
        do { try await select(number, selection: selection) } catch { report(error) }
    }
    public func readInboxItem(_ item: InboxItem) async {
        clearDraftAndQuestion()
        do { try await open(item) } catch { report(error) }
    }

    public func browserSaved(_ localURL: URL, from page: URL? = nil) async {
        let belongsToPendingTask = awaitingBrowser && page == browserPage
        if !awaitingBrowser || belongsToPendingTask { file = localURL }
        say("Файл скачан.", .file(localURL))
        if belongsToPendingTask {
            let shouldSend = sendAfterBrowser
            awaitingBrowser = false
            sendAfterBrowser = false
            guard shouldSend else { return }
            do { try await prepareFile() } catch { report(error) }
        }
    }

    private func clearDraftAndQuestion() {
        latestDraft = nil
        selection = nil
        locationTask = nil
        waitingForDestination = false
        recipientWaitingForBody = nil
        meeting = nil
    }

    private func run(_ intent: Intent) async throws {
        try Task.checkCancellation()
        if intent.action != .unknown {
            recent = Array((recent + [intent.action]).suffix(5))
        }
        let query = intent.query?.trimmingCharacters(in: .whitespacesAndNewlines)
        switch intent.action {
        case .places:
            guard let query, !query.isEmpty else { say("Какое место поискать?"); return }
            emit(.progress("Определяю точку поиска"))
            let near: Point
            do { near = try await tools.currentLocation() }
            catch LocationIssue.unavailable {
                locationTask = .search(query)
                say("Геопозиция недоступна. Введи адрес или район, рядом с которым поискать.")
                return
            }
            try await findPlaces(query, near: near)
        case .web:
            guard let query, !query.isEmpty else { say("Что найти в интернете?"); return }
            emit(.progress("Ищу источники"))
            let results = try await tools.search(query)
            say(results.isEmpty ? "По этому запросу источников нет." : "Вот что нашлось.", results.isEmpty ? nil : .sources(results))
        case .walk:
            if let index = intent.index {
                guard index > 0, places.indices.contains(index - 1) else { say("В списке нет места с таким номером."); return }
                try await walk(to: places[index - 1])
            } else if let query, !["туда", "него", "нее", "туда пешком"].contains(Commands.normalized(query)) {
                emit(.progress("Уточняю место"))
                let matches = try await tools.places(query, near: nil)
                if matches.count == 1, let match = matches.first { try await walk(to: match) }
                else if matches.isEmpty { say("Такое место не нашлось. Укажи название и город.") }
                else { ask(.place(matches), "Куда проложить маршрут?") }
            } else if let destination {
                try await walk(to: destination)
            } else if places.count > 1 {
                ask(.place(places), "Куда проложить маршрут?")
            } else if let place = places.first {
                try await walk(to: place)
            } else {
                waitingForDestination = true
                say("Куда проложить маршрут? Напиши название или адрес.")
            }
        case .unread:
            emit(.progress("Проверяю Telegram"))
            inbox = try await tools.unread()
            if inbox.count == 1 { recipient = inbox[0].recipient; replyID = inbox[0].messageID }
            else { recipient = nil; replyID = nil }
            say(inbox.isEmpty ? "В проверенных чатах нет непрочитанных сообщений." : "Непрочитанные в Telegram.", inbox.isEmpty ? nil : .inbox(inbox))
        case .read:
            try await read(index: intent.index, query: query)
        case .reply:
            try await reply(query, body: intent.body)
        case .download, .downloadAndSend:
            if intent.action == .downloadAndSend { lastSequence = Intent(.downloadAndSend, query: query) }
            lastDownloadQuery = query
            file = nil
            awaitingBrowser = false
            try await download(query, send: intent.action == .downloadAndSend)
        case .sendFile:
            if file != nil { lastSequence = Intent(.downloadAndSend, query: lastDownloadQuery) }
            try await prepareFile()
        case .browser:
            guard let query, let url = Commands.httpsURL(query) else { say("Пришли HTTPS-ссылку на сайт."); return }
            say("Открой сайт, чтобы продолжить.", .browser(url))
        case .status:
            emit(.progress("Проверяю статус файла"))
            let previous = lastDownloadQuery.flatMap { Commands.httpsURL($0) == nil ? $0 : nil }
            let status = try await tools.asset(query ?? previous)
            switch status {
            case .ready: say("Сервис подтвердил, что файл готов.")
            case .processing(let detail): say(detail)
            case .manual(let url): say("Статус можно проверить на странице сервиса.", .browser(url))
            }
        case .calendar:
            try await prepareMeeting()
        case .pizzaOrder:
            if let household { _ = try await household.handle("Подбери пиццу \(query ?? "")", lastAddress: lastKnownAddress) }
            else { say("Доставка пока недоступна.") }
        case .unknown:
            say("Могу найти источники или места, построить пеший маршрут, проверить Telegram и скачать файл. Уточни, что сделать.")
        }
    }

    private func findPlaces(_ query: String, near: Point) async throws {
        emit(.progress("Ищу места"))
        places = try await tools.places(query, near: near)
        destination = places.count == 1 ? places.first : nil
        say(places.isEmpty ? "Поблизости подходящих мест не нашлось." : "Вот варианты поблизости.",
            places.isEmpty ? nil : .places(places))
    }

    private func startRoute(_ start: Point, _ end: Place) async throws {
        emit(.progress("Строю пеший маршрут"))
        let route = try await tools.walk(from: start, to: end)
        destination = end
        lastKnownAddress = end.address
        say("Пеший маршрут готов.", .route(route))
    }

    private func walk(to place: Place) async throws {
        emit(.progress("Определяю точку старта"))
        let start: Point
        do { start = try await tools.currentLocation() }
        catch LocationIssue.unavailable {
            locationTask = .walk(place)
            say("Геопозиция недоступна. Напиши адрес, откуда начать маршрут.")
            return
        }
        try await startRoute(start, place)
    }

    private func useAddress(_ text: String, for task: LocationTask) async throws {
        emit(.progress("Уточняю адрес"))
        let matches = try await tools.places(text, near: nil)
        guard !matches.isEmpty else { say("Адрес не нашёлся. Уточни город, улицу и номер дома."); return }
        guard matches.count == 1 || matches[0].address.localizedCaseInsensitiveContains(text) else {
            say("Нашлось несколько адресов. Добавь город и номер дома.")
            return
        }
        locationTask = nil
        lastKnownAddress = matches[0].address
        switch task {
        case .workshop(let query): try await findOpenWorkshop(query, from: matches[0].point)
        case .search(let query): try await findPlaces(query, near: matches[0].point)
        case .walk(let place): try await startRoute(matches[0].point, place)
        }
    }

    private func read(index: Int?, query: String?) async throws {
        guard !inbox.isEmpty else { say("Сначала запроси непрочитанные в Telegram."); return }
        if let index {
            guard index > 0, inbox.indices.contains(index - 1) else { say("Такого сообщения в списке нет."); return }
            try await open(inbox[index - 1])
            return
        }
        let candidates = query.map { term in
            inbox.filter { $0.recipient.label.localizedCaseInsensitiveContains(term) }
        } ?? inbox
        if candidates.count == 1, let item = candidates.first { try await open(item) }
        else if !candidates.isEmpty { ask(.read(candidates), "Какое сообщение прочитать?") }
        else { say("В сводке нет такого отправителя. Укажи номер сообщения.") }
    }

    private func open(_ item: InboxItem) async throws {
        emit(.progress("Открываю сообщение"))
        let content = try await tools.read(item)
        readMessage = item
        recipient = item.recipient
        replyID = item.messageID
        say("\(item.author ?? item.recipient.name)\n\(content)")
    }

    private func reply(_ query: String?, body: String?) async throws {
        let term = query.map(Commands.normalized)
        if term == nil || ["ему", "ей", "им", "туда"].contains(term ?? "") {
            guard let recipient else { say("Кому ответить? Назови контакт или открой сообщение."); return }
            prepareReply(recipient, body: body)
            return
        }
        let name = ["маме", "мам", "маму"].contains(term ?? "") ? "Мама" : (query ?? "")
        emit(.progress("Ищу контакт в Telegram"))
        let matches = try await tools.recipients(name)
        if matches.count == 1, let match = matches.first { prepareReply(match, body: body) }
        else if !matches.isEmpty { ask(.reply(matches, body), "Кому отправить ответ?") }
        else { say("Контакт «\(name)» не найден. Укажи имя или @username.") }
    }

    private func prepareReply(_ contact: Recipient, body: String?) {
        if recipient?.id != contact.id { replyID = inbox.first { $0.recipient.id == contact.id }?.messageID }
        recipient = contact
        if let body, !body.isEmpty { prepare(Draft(recipient: contact, body: body, replyID: replyID)) }
        else {
            recipientWaitingForBody = contact
            say("Что написать контакту «\(contact.name)»?")
        }
    }

    private func ask(_ choices: Selection, _ message: String) {
        selection = choices
        say(message, .choices(choices.labels))
    }

    private func select(_ index: Int, selection: Selection) async throws {
        guard index > 0, selection.labels.indices.contains(index - 1) else { say("Выбери номер из списка."); return }
        self.selection = nil
        switch selection {
        case .place(let options): try await walk(to: options[index - 1])
        case .read(let items): try await open(items[index - 1])
        case .reply(let options, let body): prepareReply(options[index - 1], body: body)
        case .meeting(let values): showMeeting(values[index - 1])
        }
    }

    private func handlePersonal(_ text: String, command: String) async throws -> Bool {
        guard let personal else { return false }
        if command.contains("календар"), command.contains("телеграм") || command.contains("telegram") || command.contains("договорил") {
            try await prepareMeeting()
        } else if command.contains("проект"),
                  let project = Commands.captures(#"проект\s+[«“"]?([^»”"]+?)[»”"]?(?:[.!?])?$"#, in: text)?.first {
            let folder = project.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...60).contains(folder.count), ![".", ".."].contains(folder),
                  folder.range(of: #"[/\\:]"#, options: .regularExpression) == nil else {
                say("Назови проект коротким именем без косых черт.")
                return true
            }
            if command.contains("ролик"), command.contains("бот") {
                emit(.progress("Ищу видео от бота в Telegram"))
                let saved = try await personal.saveBotVideo(project: folder, from: command.contains("этого бота") ? recipient : nil)
                try Task.checkCancellation()
                file = saved
                say("Ролик сохранён в проект «\(folder)».", .file(saved))
            } else if command.hasPrefix("открой проект") || command.hasPrefix("покажи проект") {
                let files = try personal.projectFiles(folder)
                say(files.isEmpty ? "В проекте «\(folder)» пока нет файлов." : "Файлы проекта «\(folder)».",
                    files.isEmpty ? nil : .project(files))
            } else { return false }
        } else if command.contains("мастерск"), command.contains("открыт"), command.contains("маршрут") {
            let model = Commands.captures(#"(Ninebot(?:\s+[A-Za-z0-9-]+){0,3})"#, in: text)?.first ?? household?.scooter
            let query = ["Ремонт электросамокатов", model].compactMap { $0 }.joined(separator: " ")
            emit(.progress("Определяю точку старта"))
            let start: Point
            do { start = try await tools.currentLocation() }
            catch LocationIssue.unavailable {
                locationTask = .workshop(query)
                say("Геопозиция недоступна. Напиши адрес, откуда искать открытую мастерскую.")
                return true
            }
            try await findOpenWorkshop(query, from: start)
        } else { return false }
        return true
    }

    private func findOpenWorkshop(_ query: String, from start: Point) async throws {
        guard let personal else { return }
        emit(.progress("Проверяю часы работы"))
        let open = try await personal.openWorkshops(query, near: start)
        places = open
        guard let first = open.first else { say("В доступных данных не нашлось открытой мастерской поблизости."); return }
        say("Из найденных открытых мастерских ближе всего «\(first.name)».", .places(open))
        try await startRoute(start, first)
    }

    private func prepareMeeting() async throws {
        guard let personal else { say("Календарь сейчас недоступен."); return }
        latestDraft = nil
        meeting = nil
        emit(.progress("Проверяю время встречи в Telegram"))
        let candidates: [InboxItem]
        if let readMessage { candidates = [readMessage] }
        else { candidates = try await personal.meetingCandidates() }
        var proposals: [Meeting] = []
        for item in candidates.prefix(8) {
            let message = try await tools.read(item)
            proposals.append(contentsOf: MeetingParser.events(in: message, received: item.date, source: item.recipient.label))
        }
        var seen = Set<String>()
        proposals = proposals.filter { seen.insert("\($0.source)|\($0.start.timeIntervalSince1970)").inserted }
        if proposals.count == 1 { showMeeting(proposals[0]) }
        else if proposals.isEmpty { say("Не нашёл будущую дату и время в сообщении. Открой нужное сообщение или уточни дату и время.") }
        else { ask(.meeting(proposals), "Какую встречу добавить в календарь?") }
    }

    private func showMeeting(_ meeting: Meeting) {
        self.meeting = meeting
        say("Проверь время встречи перед сохранением.", .meeting(meeting))
    }

    private func download(_ query: String?, send: Bool) async throws {
        emit(.progress("Проверяю источник файла"))
        let explicitURL = query.flatMap(Commands.httpsURL)
        let status: AssetStatus
        if let explicitURL { status = .ready(explicitURL) }
        else { status = try await tools.asset(query) }
        switch status {
        case .ready(let url):
            emit(.progress("Скачиваю файл"))
            let saved: URL
            do { saved = try await tools.download(url, useSiteSession: explicitURL != nil) }
            catch DownloadIssue.needsBrowser(let address) {
                openForDownload(address, query: query, send: send)
                return
            }
            try Task.checkCancellation()
            file = saved
            awaitingBrowser = false
            sendAfterBrowser = false
            say("Файл скачан.", .file(saved))
            if send { try await prepareFile() }
        case .processing(let detail):
            say(detail)
        case .manual(let url):
            openForDownload(url, query: query, send: send)
        }
    }

    private func openForDownload(_ url: URL, query: String?, send: Bool) {
        awaitingBrowser = true
        browserQuery = query
        browserPage = url
        sendAfterBrowser = send
        say("Открой страницу, войди при необходимости и нажми «Продолжить». Если на странице есть кнопка скачивания, можно нажать её.", .browser(url))
    }

    private func continueBrowser() async throws {
        try await download(browserQuery, send: sendAfterBrowser)
    }

    private func prepareFile() async throws {
        guard let file else { say("Сначала скачай файл. Пришли HTTPS-ссылку или настрой источник в меню."); return }
        emit(.progress("Открываю Избранное"))
        let saved = try await tools.savedMessages()
        prepare(Draft(recipient: saved, file: file))
    }

    private func prepare(_ draft: Draft) {
        latestDraft = draft
        say("Проверь получателя и содержимое.", .draft(draft))
    }

    private func confirm(_ id: UUID) async throws {
        guard let draft = latestDraft, draft.id == id else { return }
        if uncertain != nil {
            say("Сначала уточни статус предыдущей отправки командой «Проверь отправку».")
            return
        }
        try Task.checkCancellation()
        latestDraft = nil
        uncertain = draft
        do { try await send(draft) }
        catch {
            if !Task.isCancelled {
                uncertain = nil
                latestDraft = draft
            }
            throw error
        }
    }

    private func send(_ draft: Draft) async throws {
        emit(.progress("Проверяю отправку в Telegram"))
        showDelivery(try await tools.deliver(draft), for: draft)
    }

    private func showDelivery(_ delivery: Delivery, for draft: Draft) {
        switch delivery {
        case .confirmed(let messageID):
            uncertain = nil
            say("Отправлено в «\(draft.recipient.name)».", .delivery(draft.id, draft.recipient.id, messageID))
        case .pending:
            uncertain = draft
            say("Telegram ещё не подтвердил отправку. После восстановления сети скажи «Проверь отправку».")
        case .failed(let reason):
            uncertain = nil
            if draft.body != nil || draft.file != nil {
                let retry = Draft(recipient: draft.recipient, body: draft.body, file: draft.file, replyID: draft.replyID)
                latestDraft = retry
                say("Telegram отклонил отправку. \(reason)", .draft(retry))
            } else { say("Telegram отклонил отправку. \(reason)") }
        }
    }

    private func report(_ error: Error) {
        if error is CancellationError || Task.isCancelled {
            say(uncertain == nil ? "Действие остановлено." : "Ожидание остановлено. Скажи «Проверь отправку», чтобы уточнить статус в Telegram.")
        } else {
            say(error.localizedDescription)
        }
    }

    private func say(_ text: String, _ card: Card? = nil) {
        lastAssistant = text
        emit(.assistant(text, card))
    }
}
