import Foundation

@MainActor final class DeliveryConversation {
    private struct Journal: Codable {
        struct Attempt: Codable {
            let id: UUID
            let service: String
            let testMode: Bool
            let name: String
            let size: Int
            let replacement: String?
        }

        struct Confirmed: Codable {
            let id: UUID
            let service: String
            let testMode: Bool
            var receipt: OrderReceipt
        }

        var pending: Attempt?
        var last: [String: Confirmed] = [:]
    }

    private struct SavedSearch: Codable {
        let request: PizzaRequest
        let changedAt: Date
    }

    private let service: PizzaService
    private let model: PizzaInterpreting?
    private let store: (String, Data) throws -> Void
    private let now: () -> Date
    private var profile: PersonalProfile
    private var journal: Journal
    private let readableJournal: Bool
    private var request: PizzaRequest?
    private var review: PizzaReviewCard?
    private var reviewService: String?
    private var authentication: (DeliveryAuthorizationCard, PizzaCart, String)?
    private var waitingForAddress = false
    private var waitingForDeliveryAddress = false
    private var waitingToForget = false
    private var justShowedProfile = false
    private var preferencePrompt: String?
    private var reason: String?
    private var priorTotal: Int?
    private var pendingReplacement: String?
    var emit: (Conversation.Event) -> Void = { _ in }

    init(service: PizzaService, model: PizzaInterpreting? = nil, load: (String) -> Data?,
         save: @escaping (String, Data) throws -> Void, now: @escaping () -> Date = Date.init) {
        self.service = service
        self.model = model
        store = save
        self.now = now
        profile = load("profile").flatMap { try? JSONDecoder().decode(PersonalProfile.self, from: $0) } ?? PersonalProfile()
        let storedJournal = load("orders")
        let decodedJournal = storedJournal.flatMap { try? JSONDecoder().decode(Journal.self, from: $0) }
        journal = decodedJournal ?? Journal()
        readableJournal = storedJournal == nil || decodedJournal != nil
        if let data = load("pizza.search"), let saved = try? JSONDecoder().decode(SavedSearch.self, from: data),
           (0...21_600).contains(now().timeIntervalSince(saved.changedAt)) {
            request = saved.request
            waitingForDeliveryAddress = saved.request.address.isEmpty
        }
    }

    var scooter: String? { profile.scooter }
    var hasPaymentContext: Bool { review != nil || journal.pending != nil }
    var activeReviewID: UUID? { review?.id }
    var activeAuthorizationID: UUID? { authentication?.0.id }

    func handle(_ text: String, lastAddress: String?) async throws -> Bool {
        let command = Commands.normalized(text)
        let showingProfile = justShowedProfile
        justShowedProfile = false
        if command.contains("обо мне помнишь") || command.contains("ты обо мне знаешь") || command == "покажи профиль" {
            justShowedProfile = true
            let entries = profile.entries.map { "\($0.0.rawValue) — \($0.1)" }
            say(entries.isEmpty ? "Пока ничего. Можно сообщить домашний адрес, бюджет или предпочтения." : entries.joined(separator: "\n"))
        } else if command.hasPrefix("забудь") {
            try forget(command, afterListing: showingProfile)
        } else if waitingToForget, let field = PersonalProfile.field(in: command) {
            try forgetField(field)
            waitingToForget = false
            say("Удалено: \(field.rawValue.lowercased()).")
        } else if ["отмена", "отмени заказ", "отмени"].contains(command), waitingForAddress || request != nil {
            waitingForAddress = false
            waitingForDeliveryAddress = false
            review = nil
            authentication = nil
            try setRequest(nil)
            say("Подготовка заказа остановлена.")
        } else if ["измени адрес", "поменяй адрес", "я переехал", "я переехала"].contains(command) ||
                    (command.hasPrefix("запомни") && command.contains("по этому адресу") && lastAddress == nil) {
            waitingForAddress = true
            say("Какой адрес сохранить как домашний? Укажи город, улицу и номер дома.")
        } else if let address = homeAddress(in: text, lastAddress: lastAddress) {
            try await saveHomeAndContinue(address)
        } else if let preference = preferencePrompt, ["да", "да, запомни", "да запомни"].contains(command) {
            preferencePrompt = nil
            try remember(.pizza) { $0.pizza = preference }
        } else if preferencePrompt != nil, ["нет", "нет, спасибо"].contains(command) {
            preferencePrompt = nil
            say("Хорошо, оставлю прежнее предпочтение.")
        } else if try rememberPreference(text, command: command) {
            return true
        } else if waitingForAddress, isAddress(text) {
            waitingForAddress = false
            try await saveHomeAndContinue(text)
        } else if waitingForDeliveryAddress, isAddress(text) {
            waitingForDeliveryAddress = false
            guard var request else { return true }
            request.address = text
            request.courierNote = text == profile.address ? profile.courier : nil
            try setRequest(request)
            try await find()
        } else if command.contains("где пицца") || command.contains("статус заказа") || command.contains("проверь заказ") ||
                    command.contains("где заказ") || command.contains("проверь оплату") {
            try await status()
        } else if command.contains("почему выбрал"), let reason {
            say(reason)
        } else if ["продолжи", "продолжить", "я вошел", "я вошла"].contains(command), let (_, cart, identity) = authentication {
            guard service.identity == identity else { throw AssistantIssue("Для продолжения выбери исходный сервис доставки.") }
            let refreshed = try await service.refresh(cart: cart)
            try Task.checkCancellation()
            authentication = nil
            show(refreshed, introductory: "Продолжил оформление. Проверь корзину перед оплатой.")
        } else if isPizzaOrder(command) {
            preferencePrompt = nil
            try await start(text)
        } else if request != nil, isRevision(command) {
            try await revise(text)
        } else if command.hasPrefix("запомни") || command.hasPrefix("я живу") || command.hasPrefix("я переехал") {
            say("Могу запомнить домашний адрес с номером дома, инструкцию курьеру, бюджет, любимую пиццу, тесто и модель самоката.")
        } else {
            return false
        }
        return true
    }

    private func isPizzaOrder(_ command: String) -> Bool {
        let food = command.contains("пицц") || command.contains("маргарит") || command.contains("пепперони") || command.contains("как обычно")
        return food && (
            ["закаж", "привези", "хочу", "подбери", "заказ"].contains(where: { command.contains($0) }) ||
            command.hasPrefix("найди пиццу") || command.hasPrefix("поищи пиццу") ||
            (["найди", "поищи"].contains(where: { command.hasPrefix($0) }) &&
             ["домой", "доставк"].contains(where: { command.contains($0) }))
        )
    }

    private func isRevision(_ command: String) -> Bool {
        ["дешевле", "дороговато", "подешевле", "побыстрее", "быстрее", "полчаса", "маргарит", "пепперони",
         "не домой", "к другу", "по адресу"].contains(where: { command.contains($0) }) || dough(in: command) != nil ||
            Commands.captures(#"^(?:до|не дороже|в пределах)\s+([0-9]+)"#, in: command) != nil ||
            Commands.captures(#"(?:за|до)\s+([1-9][0-9]?)\s*(?:минут|мин\b)"#, in: command) != nil
    }

    private func homeAddress(in text: String, lastAddress: String?) -> String? {
        let command = Commands.normalized(text)
        if command.hasPrefix("запомни"), command.contains("по этому адресу"), let lastAddress { return lastAddress }
        let value = Commands.captures(#"^(?:запомни[,: ]+)?(?:я\s+живу(?:\s+по адресу)?|мой домашний адрес|мой адрес|(?:я\s+)?переехал[а]?\s+(?:по адресу|на|в)|(?:измени|поменяй)\s+(?:домашний\s+)?адрес(?:\s+на)?)\s*[:—,]?\s+(.+)$"#, in: text)?.first
        return value.flatMap { isAddress($0) ? $0 : nil }
    }

    private func isAddress(_ text: String) -> Bool {
        (6...250).contains(text.count) && text.range(of: #"[0-9]"#, options: .regularExpression) != nil &&
            !Commands.sensitiveEntry(text) && Commands.httpsURL(text) == nil
    }

    private func rememberPreference(_ text: String, command: String) throws -> Bool {
        if command.hasPrefix("запомни"), let name = Commands.captures(#"(?:меня зовут|мое имя|моё имя)\s*[:—]?\s+([\p{L} -]{2,80})[.!]?$"#, in: text)?.first {
            try remember(.name) { $0.name = name }
        } else if command.hasPrefix("запомни"), let phone = Commands.captures(#"(?:мой телефон|мой номер)\s*[:—]?\s+(\+?[0-9][0-9() -]{8,20})[.!]?$"#, in: text)?.first {
            try remember(.phone) { $0.phone = phone }
        } else if command.hasPrefix("запомни"), let email = Commands.captures(#"(?:моя почта|мой email)\s*[:—]?\s+([A-Za-z0-9._+%-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})[.!]?$"#, in: text)?.first {
            try remember(.email) { $0.email = email }
        } else if command.contains("не люблю") {
            say("Скажи, какой вариант предпочитаешь, или попроси удалить прежнее предпочтение.")
        } else if (command.contains("домофон") && !command.contains("сегодня") && !command.contains("в этот раз")) ||
            (command.hasPrefix("запомни") && command.contains("курьер")) {
            let note = Commands.captures(#"^(?:запомни[,: ]+)?(.+)$"#, in: text)?.first ?? text
            try remember(.courier) { $0.courier = String(note.prefix(280)) }
        } else if command.contains("люблю") || command.hasPrefix("запомни") {
            if let dough = dough(in: command) { try remember(.dough) { $0.dough = dough } }
            else if let name = pizzaName(in: command) { try remember(.pizza) { $0.pizza = name } }
            else if let match = Commands.captures(#"(Ninebot(?:\s+[A-Za-z0-9-]+){0,3})"#, in: text)?.first {
                try remember(.scooter) { $0.scooter = match }
            } else if let maximum = budget(in: command), command.contains("доставк") || command.contains("бюджет") {
                try remember(.budget) { $0.budget = maximum }
            } else { return false }
        } else if (command.contains("обычно") || command.contains("мой бюджет")), command.contains("доставк"),
                  let maximum = budget(in: command) {
            try remember(.budget) { $0.budget = maximum }
        } else if command.hasPrefix("курьер"), command.contains("позвон") {
            try remember(.courier) { $0.courier = String(text.prefix(280)) }
        } else { return false }
        return true
    }

    private func forget(_ command: String, afterListing: Bool) throws {
        if command == "забудь все" || command == "забудь весь профиль" {
            try update { $0 = PersonalProfile() }
            try clearSearch()
            waitingToForget = false
            say("Личный профиль очищен.")
        } else if let field = PersonalProfile.field(in: command) ?? (afterListing && profile.entries.count > 1 ? nil : profile.lastField) ?? (profile.entries.count == 1 ? profile.entries[0].0 : nil) {
            try forgetField(field)
            say("Удалено: \(field.rawValue.lowercased()).")
        } else if !profile.entries.isEmpty {
            waitingToForget = true
            say("Что удалить? \(profile.entries.map { $0.0.rawValue }.joined(separator: ", ")).")
        } else { say("В профиле пока ничего нет.") }
    }

    private func forgetField(_ field: PersonalProfile.Field) throws {
        try update { $0.remove(field) }
        if field == .address || field == .budget { try clearSearch() }
    }

    private func clearSearch() throws {
        try setRequest(nil)
        waitingForDeliveryAddress = false
        review = nil
        authentication = nil
    }

    private func saveHomeAndContinue(_ address: String) async throws {
        let awaiting = waitingForDeliveryAddress
        try rememberAddress(address)
        if awaiting, var next = request, next.address.isEmpty {
            next.address = address
            next.courierNote = profile.courier
            try setRequest(next)
            waitingForDeliveryAddress = false
            try await find()
        }
    }

    private func rememberAddress(_ address: String) throws {
        let oldAddress = profile.address
        try remember(.address) { stored in
            stored.address = address
            if oldAddress != nil && oldAddress != address { stored.courier = nil }
        }
        if request?.address == oldAddress, oldAddress != address { try clearSearch() }
    }

    private func remember(_ field: PersonalProfile.Field, _ assignment: (inout PersonalProfile) -> Void) throws {
        try update { profile in
            assignment(&profile)
            profile.lastField = field
        }
        say("Сохранено: \(field.rawValue.lowercased()).")
    }

    private func update(_ change: (inout PersonalProfile) -> Void) throws {
        var revised = profile
        change(&revised)
        try store("profile", JSONEncoder().encode(revised))
        profile = revised
    }

    private func setRequest(_ revised: PizzaRequest?) throws {
        let data = try revised.map { try JSONEncoder().encode(SavedSearch(request: $0, changedAt: now())) } ?? Data()
        try store("pizza.search", data)
        request = revised
    }

    private func save(_ revised: Journal) throws {
        guard readableJournal else { throw AssistantIssue("Журнал заказов повреждён. Сначала проверь историю заказов в сервисе.") }
        try store("orders", JSONEncoder().encode(revised))
        journal = revised
    }

    private func start(_ text: String) async throws {
        guard readableJournal else { throw AssistantIssue("Журнал заказов недоступен.") }
        if journal.pending != nil { try await status(); return }
        review = nil
        authentication = nil
        priorTotal = nil
        pendingReplacement = nil
        waitingForAddress = false
        waitingForDeliveryAddress = false
        let command = Commands.normalized(text)
        let temporary = address(in: text)
        let alternate = command.contains("к другу") || command.contains("не домой") || command.contains("по адресу")
        var next = PizzaRequest(address: temporary ?? (alternate ? "" : profile.address ?? ""))
        next.courierNote = next.address == profile.address ? profile.courier : nil
        next.maximumTotal = profile.budget
        if command.contains("как обычно") {
            next.name = profile.usualName
            next.sizeCM = profile.usualSize
        }
        let edit = await interpret(text, expected: .search)
        try Task.checkCancellation()
        apply(text, edit: edit, to: &next)
        try setRequest(next)
        try await runSearch()
    }

    private func revise(_ text: String) async throws {
        if journal.pending != nil { try await status(); return }
        guard var next = request else { return }
        let command = Commands.normalized(text)
        let oldReview = review
        if ["дороговато", "дешевле", "подешевле"].contains(where: { command.contains($0) }) {
            priorTotal = oldReview?.cart.offer.total ?? priorTotal
            next.sizeCM = next.sizeCM ?? oldReview?.cart.offer.sizeCM
        }
        if let name = pizzaName(in: command), let offered = oldReview?.cart.offer.name,
           !Commands.normalized(offered).contains(Commands.normalized(name)) {
            pendingReplacement = name
        }
        if let alternate = address(in: text) {
            next.address = alternate
            next.courierNote = alternate == profile.address ? profile.courier : nil
        } else if command.contains("к другу") || command.contains("не домой") {
            next.address = ""
            next.courierNote = nil
        }
        let edit = await interpret(text, expected: .refine)
        try Task.checkCancellation()
        apply(text, edit: edit, to: &next)
        try setRequest(next)
        review = nil
        authentication = nil
        try await runSearch()
    }

    private func address(in text: String) -> String? {
        let extracted = Commands.captures(#"(?:по адресу|к другу[: ,]+|доставка по адресу)\s*[:—]?\s+(.+?)(?=\s*[,;]\s*(?:до\s+\d|главное|пицц)|$)"#, in: text)?.first
        return extracted.flatMap { isAddress($0) ? $0 : nil }
    }

    private func runSearch() async throws {
        guard let request else { return }
        waitingForDeliveryAddress = request.address.isEmpty
        if waitingForDeliveryAddress, !service.identity.isEmpty {
            say("Куда доставить? Для сохранения дома напиши «Мой адрес» и укажи город, улицу и номер дома.")
        } else {
            try await find()
        }
    }

    private func interpret(_ text: String, expected: PizzaEdit.Kind) async -> PizzaEdit? {
        guard let model else { return nil }
        return try? await model.pizzaEdit(text, expected: expected)
    }

    private func apply(_ text: String, edit: PizzaEdit?, to next: inout PizzaRequest) {
        let command = Commands.normalized(text)
        let explicitBudget = budget(in: command)
        if let rubles = edit?.maxRub, (1...100_000).contains(rubles), rubles * 100 == explicitBudget {
            next.maximumTotal = rubles * 100
        } else if let explicitBudget {
            next.maximumTotal = explicitBudget
        }
        if (command.contains("сегодня") || command.contains("в этот раз")) && command.contains("курьер"), command.contains("позвон") {
            next.courierNote = "Позвонить при доставке."
        }
        let explicitDough = dough(in: command)
        if let candidate = edit?.dough?.searchValue,
           candidate == explicitDough || explicitDough == nil && matchesDoughWord(candidate, in: command) {
            next.dough = candidate
        } else if let explicitDough {
            next.dough = explicitDough
        }
        if let name = pizzaName(in: command) { next.name = name }
        if let size = Commands.captures(#"\b([1-9][0-9])\s*см\b"#, in: command)?.first.flatMap(Int.init) { next.sizeCM = size }
        if command.contains("полчаса") || command.contains("пол часа") {
            next.maximumMinutes = 30
        } else if let minutes = Commands.captures(#"(?:за|до)\s+([1-9][0-9]?)\s*(?:минут|мин\b)"#, in: command)?.first.flatMap(Int.init) {
            next.maximumMinutes = minutes
        }
        if command.contains("быстрее") || command.contains("главное") && next.maximumMinutes != nil {
            next.priority = .faster
        } else if ["дешевле", "подешевле", "самую дешевую", "дороговато"].contains(where: { command.contains($0) }) {
            next.priority = .cheaper
        }
    }

    private func dough(in command: String) -> String? {
        guard command.contains("тест") || command.contains("основ") else { return nil }
        return ["тонкое", "пышное"].first { matchesDoughWord($0, in: command) }
    }

    private func matchesDoughWord(_ dough: String, in command: String) -> Bool {
        let root = dough == "тонкое" ? "тонк" : "(?:пышн|толст)"
        let positive = #"\b"# + root + #"\p{L}*"#
        let negated = #"\bне\s+"# + positive
        return Commands.captures(positive, in: command) != nil && Commands.captures(negated, in: command) == nil
    }

    private func pizzaName(in command: String) -> String? {
        if command.contains("маргарит") { return "Маргарита" }
        if command.contains("пепперони") { return "Пепперони" }
        if command.contains("четыре сыра") || command.contains("4 сыра") { return "Четыре сыра" }
        return Commands.captures(#"пицц\p{L}*\s+[«\"]([^»\"]{2,60})[»\"]"#, in: command)?.first
    }

    private func budget(in command: String) -> Int? {
        guard let amount = Commands.captures(#"(?:до|не дороже|не больше|бюджет|в пределах)\s*[:—]?\s*([0-9][0-9\x{00A0}\x{202F} ]{0,7})(?:\s*(?:₽|руб\p{L}*|р\b)|(?=$|[,!.?]))"#, in: command)?.first,
              let rubles = Int(amount.filter(\.isASCII).filter(\.isNumber)), (1...100_000).contains(rubles) else { return nil }
        return rubles * 100
    }

    private func matches(_ offer: PizzaOffer, _ request: PizzaRequest) -> Bool {
        offer.valid(at: now()) &&
            (request.maximumTotal.map { offer.total <= $0 } ?? true) &&
            (request.maximumMinutes.map { offer.maximumMinutes <= $0 } ?? true) &&
            (request.sizeCM.map { offer.sizeCM == $0 } ?? true) &&
            (request.dough.map { Commands.normalized(offer.dough).contains($0) } ?? true) &&
            (request.name.map { Commands.normalized(offer.name).contains(Commands.normalized($0)) } ?? true)
    }

    private func rank(_ offer: PizzaOffer, _ request: PizzaRequest) -> [Double] {
        let prefersDough = profile.dough.map { Commands.normalized(offer.dough).contains($0) } ?? false
        let prefersName = profile.pizza.map { Commands.normalized(offer.name).contains(Commands.normalized($0)) } ?? false
        let preference = Double((prefersName ? 2 : 0) + (prefersDough ? 1 : 0))
        let rating = offer.freshReview(at: now())?.rating ?? 0
        let price = Double(offer.total)
        let time = Double(offer.maximumMinutes)
        switch request.priority {
        case .balanced: return [-preference, -rating, price, time]
        case .cheaper: return [price, -preference, -rating, time]
        case .faster: return [time, -preference, price, -rating]
        }
    }

    private func find() async throws {
        guard let request else { return }
        guard !service.identity.isEmpty else {
            let conditions = [request.maximumTotal.map { "до \(PizzaOffer.rubles($0))" }, request.dough.map { "\($0) тесто" }]
                .compactMap { $0 }.joined(separator: ", ")
            let details = conditions.isEmpty ? "" : " Сохранены условия — \(conditions)."
            let address = request.address.isEmpty ? " Домашний адрес можно сохранить командой «Мой адрес …»." : ""
            say("Доставка не подключена.\(details) Настрой сервис в меню «Подключения».\(address)",
                .deliveryWebsite(URL(string: "https://dodopizza.ru/")!))
            return
        }
        emit(.progress("Проверяю пиццерии и итоговые цены"))
        let offers = try await service.offers(PizzaSearch(request)).filter { $0.valid(at: now()) }
        try Task.checkCancellation()
        let eligible = offers.filter { offer in
            matches(offer, request) && (priorTotal.map { offer.total < $0 } ?? true)
        }
        guard let chosen = eligible.min(by: { left, right in
            let lhs = rank(left, request), rhs = rank(right, request)
            return lhs == rhs ? left.id < right.id : lhs.lexicographicallyPrecedes(rhs)
        }) else {
            let configured = request.name.map { "вкус «\($0)»" }
            var requirements = [configured, request.sizeCM.map { "\($0) см" }, request.dough,
                                request.maximumTotal.map { "до \(PizzaOffer.rubles($0)) со всеми сборами" },
                                request.maximumMinutes.map { "до \($0) мин" }, priorTotal.map { "дешевле \(PizzaOffer.rubles($0))" }]
                .compactMap { $0 }
            if requirements.isEmpty { requirements = ["для этого адреса"] }
            let cheapest = offers.map(\.total).min().map { " Минимальная полная цена среди доступных вариантов — \(PizzaOffer.rubles($0))." } ?? ""
            say(offers.isEmpty ? "Сервис сейчас не вернул доступных пицц для этого адреса." :
                "Не нашёл варианта, который подходит по всем условиям: \(requirements.joined(separator: ", ")).\(cheapest)")
            return
        }
        emit(.progress("Собираю корзину"))
        let cart = try await service.cart(offer: chosen, address: request.address, courierNote: request.courierNote)
        try Task.checkCancellation()
        let why: String
        switch request.priority {
        case .cheaper: why = "Самый доступный вариант среди подходящих."
        case .faster: why = "Сервис обещает самый короткий срок среди подходящих."
        case .balanced:
            why = profile.dough.map { Commands.normalized(chosen.dough).contains($0) } == true
                ? "Подходит по твоему предпочтению к тесту." : "Подходит по итоговой цене, вкусу и сроку."
        }
        let reviewText = cart.offer.freshReview(at: now()).flatMap { $0.excerpt.isEmpty ? nil : " В свежем отзыве: «\(String($0.excerpt.prefix(95)))»." } ?? ""
        let explanation = "\(cart.offer.name), \(cart.offer.sizeCM) см, \(cart.offer.dough) тесто. \(why)\(reviewText) Итого \(cart.offer.amount), \(cart.offer.estimate)."
        show(cart, introductory: explanation)
    }

    private func show(_ cart: PizzaCart, introductory: String) {
        review = nil
        guard let request, cart.address == request.address, !cart.id.isEmpty, !cart.version.isEmpty,
              matches(cart.offer, request), priorTotal.map({ cart.offer.total < $0 }) ?? true else {
            let amount = cart.offer.valid(at: now()) ? " Сервис вернул \(cart.offer.amount) и \(cart.offer.estimate)." : ""
            say("Корзина больше не соответствует запросу.\(amount) Назови новые условия, если хочешь продолжить.")
            return
        }
        let card = PizzaReviewCard(cart: cart, isTest: service.testMode)
        review = card
        reviewService = service.identity
        reason = introductory
        say(introductory, .pizza(card))
    }

    func pay(_ id: UUID) async throws {
        guard let review, review.id == id else { return }
        guard reviewService == service.identity else { throw AssistantIssue("Режим доставки изменился. Попроси подобрать пиццу заново.") }
        if journal.pending != nil { try await status(); return }
        emit(.progress("Перепроверяю корзину"))
        let current = try await service.refresh(cart: review.cart)
        try Task.checkCancellation()
        guard current.sameContents(as: review.cart) else {
            show(current, introductory: "Сервис обновил корзину. Проверь новый состав, сумму и срок.")
            return
        }
        guard let request, matches(current.offer, request), priorTotal.map({ current.offer.total < $0 }) ?? true else {
            show(current, introductory: "Сервис обновил корзину.")
            return
        }

        let attempt = Journal.Attempt(id: UUID(), service: service.identity, testMode: service.testMode,
                                      name: current.offer.name, size: current.offer.sizeCM, replacement: pendingReplacement)
        var next = journal
        next.pending = attempt
        try save(next)
        self.review = nil
        emit(.progress("Открываю оплату сервиса"))
        let result: CheckoutResult
        do { result = try await service.checkout(cart: current, idempotencyKey: attempt.id) }
        catch {
            say("Ответ от сервиса не получен. Скажи «Проверь заказ»: проверю эту попытку по её номеру.")
            return
        }
        switch result {
        case .changed(let updated):
            try clearPending()
            show(updated, introductory: "Цена или состав изменились. Проверь обновлённую корзину.")
        case .authorization(let step):
            try clearPending()
            let values = registrationFields(for: step, address: current.address)
            let card = DeliveryAuthorizationCard(authorization: step, prefilled: step.fields.filter { values[$0] != nil })
            authentication = (card, current, service.identity)
            say(step.step == .registration ? "Сервис просит согласие на регистрацию." : "Сервис просит войти в аккаунт.",
                .deliveryAuthorization(card))
        case .payment(let url):
            say("Подтверди платёж в интерфейсе сервиса. После возврата проверь заказ.", .pizzaPayment(PaymentCard(url: url, testID: nil)))
        case .testPayment:
            guard service.testMode else { throw AssistantIssue("Сервис вернул неподходящий режим оплаты.") }
            say("Это тестовая оплата без списания.", .pizzaPayment(PaymentCard(url: nil, testID: attempt.id)))
        case .pending:
            say("Сервис ещё проверяет эту попытку. Скажи «Проверь заказ».")
        }
    }

    func authorize(_ id: UUID) async throws {
        guard let (card, cart, identity) = authentication, card.id == id, identity == service.identity else { return }
        let values = registrationFields(for: card.authorization, address: cart.address).filter { card.prefilled.contains($0.key) }
        let url = try await service.authorize(card.authorization, fields: values)
        say("Заверши шаг на сайте и нажми «Продолжить».", .browser(url))
    }

    private func registrationFields(for step: DeliveryAuthorization, address: String) -> [String: String] {
        guard step.step == .registration else { return [:] }
        let safe: [String: String?] = ["address": address, "name": profile.name, "email": profile.email, "phone": profile.phone]
        return safe.compactMapValues { $0 }.filter { step.fields.contains($0.key) }
    }

    func testPayment(_ id: UUID) async throws {
        guard let pending = journal.pending, pending.id == id, pending.testMode, service.testMode,
              pending.service == service.identity else { return }
        do { try await service.authorizeTestPayment(idempotencyKey: id) }
        catch {
            say("Связь пропала после тестовой оплаты. Скажи «Проверь заказ».")
            return
        }
        try await status()
    }

    func status() async throws {
        guard readableJournal else { throw AssistantIssue("Журнал заказов недоступен. Проверь историю на сайте сервиса.") }
        let id: UUID
        let test: Bool
        if let pending = journal.pending {
            guard pending.service == service.identity else { throw AssistantIssue("Для проверки включи исходный сервис или тестовый режим.") }
            id = pending.id; test = pending.testMode
        } else if let last = journal.last[service.identity] {
            id = last.id; test = last.testMode
        } else { say("В этом приложении ещё нет заказа для проверки."); return }
        emit(.progress("Проверяю историю заказов"))
        let result: OrderLookup
        do { result = try await service.order(idempotencyKey: id) }
        catch {
            if let last = journal.last[service.identity], journal.pending == nil {
                say("Не удалось обновить статус. Последний ответ сервиса для заказа №\(last.receipt.id) — «\(last.receipt.status)».", .pizzaReceipt(last.receipt))
                return
            }
            throw error
        }
        switch result {
        case .pending:
            say("Сервис пока не подтвердил заказ. Повтори проверку позже.")
        case .payment(let url):
            guard journal.pending != nil else { throw AssistantIssue("Сервис вернул неожиданный статус заказа.") }
            say("Тот же заказ ждёт оплаты.", .pizzaPayment(PaymentCard(url: url, testID: nil)))
        case .testPayment:
            guard test, journal.pending != nil else { throw AssistantIssue("Сервис вернул неожиданный статус заказа.") }
            say("Открыта та же тестовая оплата.", .pizzaPayment(PaymentCard(url: nil, testID: id)))
        case .cancelled:
            if journal.pending != nil { try clearPending() }
            say("Сервис подтвердил отмену этой попытки.")
        case .confirmed(let receipt):
            guard !receipt.id.isEmpty, !receipt.status.isEmpty else { throw AssistantIssue("Сервис не вернул номер или статус заказа.") }
            let completed = journal.pending
            var next = journal
            next.pending = nil
            next.last[service.identity] = Journal.Confirmed(id: id, service: service.identity, testMode: test, receipt: receipt)
            try save(next)
            let prefix = completed != nil ? (test ? "Тестовый заказ оформлен" : "Заказ оформлен") : "Заказ"
            let time = receipt.promisedTime.map { " · срок \($0)" } ?? ""
            say("\(prefix) №\(receipt.id) · \(receipt.status)\(time).", .pizzaReceipt(receipt))
            if let completed {
                try clearSearch()
                if !test { try learn(completed) }
            }
        }
    }

    private func clearPending() throws {
        var next = journal
        next.pending = nil
        try save(next)
    }

    private func learn(_ completed: Journal.Attempt) throws {
        let changedTo = completed.replacement
        pendingReplacement = nil
        try update { stored in
            stored.usualName = completed.name
            stored.usualSize = completed.size
            if let changedTo {
                stored.repetitions = stored.lastReplacement == changedTo ? stored.repetitions + 1 : 1
                stored.lastReplacement = changedTo
            }
        }
        if let changedTo, profile.repetitions >= 3, !profile.suggested.contains(changedTo), profile.pizza != changedTo {
            try update { $0.suggested.append(changedTo) }
            preferencePrompt = changedTo
            say("В следующий раз сначала искать «\(changedTo)»?")
        }
    }

    private func say(_ text: String, _ card: Card? = nil) { emit(.assistant(text, card)) }
}
