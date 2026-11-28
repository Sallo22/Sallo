import SwiftUI
import UIKit
import MapKit
import QuickLook
import SafariServices
import AssistantCore

enum Palette {
    static let base = Color(red: 0.980, green: 0.967, blue: 0.992)
    static let panel = Color(red: 1.0, green: 0.996, blue: 1.0)
    static let raised = Color(red: 0.925, green: 0.886, blue: 0.978)
    static let line = Color(red: 0.185, green: 0.079, blue: 0.307).opacity(0.13)
    static let primary = Color(red: 0.129, green: 0.082, blue: 0.192)
    static let secondary = Color(red: 0.360, green: 0.303, blue: 0.430)
    static let accent = Color(red: 0.317, green: 0.153, blue: 0.529)
}

@main struct LadnoApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-qwen-smoke") {
                QwenSmokeView(restored: ProcessInfo.processInfo.arguments.contains("-qwen-restored"))
            } else {
                appScreen
            }
            #else
            appScreen
            #endif
        }
    }

    @ViewBuilder private var appScreen: some View {
        if ProcessInfo.processInfo.arguments.contains("-core-smoke") {
            StudioView().ignoresSafeArea().preferredColorScheme(.dark)
        } else {
            ChatScreen()
                .preferredColorScheme(.light)
                .tint(Palette.accent)
        }
    }
}

@MainActor final class ChatModel: ObservableObject {
    struct Message: Identifiable {
        let id = UUID()
        let text: String
        let card: Card?
        let isUser: Bool
    }

    let configuration = Configuration()
    let tools = LiveTools()
    let voice = Voice()
    let qwen = LocalQwen()
    private let conversation: Conversation
    private var work: Task<Void, Never>?
    private var openingCheckout = false
    private var queuedFile: (file: URL, page: URL)?
    @Published var input = ""
    @Published var paymentPage: BrowserSession?
    @Published private(set) var messages: [Message] = []
    @Published private(set) var activeDraft: UUID?
    @Published private(set) var activeChoices: [String]?
    @Published private(set) var activePizza: UUID?
    @Published private(set) var activePayment: UUID?
    @Published private(set) var activeMeeting: UUID?
    @Published private(set) var activeDeliveryAuth: UUID?
    @Published private(set) var busy = false
    @Published private(set) var progress = ""
    @Published private(set) var started = Date()

    init() {
        conversation = Conversation(tools: tools, model: LanguageModel(local: qwen), loadRoutine: { name in
            guard let data = Data(base64Encoded: Vault.get("routine.\(name)")) else { return nil }
            return try? JSONDecoder().decode(Intent.self, from: data)
        }, saveRoutine: { name, intent in
            try Vault.save("routine.\(name)", JSONEncoder().encode(intent).base64EncodedString())
        }, pizza: PizzaGateway(), pizzaModel: qwen, personal: PersonalTools(telegram: tools.telegram),
           loadPrivate: { Vault.readData("household.\($0)") },
           savePrivate: { try Vault.writeData("household.\($0)", $1) })
        conversation.emit = { [weak self] event in self?.receive(event) }
        tools.telegram.start()
    }

    private func receive(_ event: Conversation.Event) {
        switch event {
        case .user(let text):
            activeDraft = nil
            activeChoices = nil
            messages.append(Message(text: text, card: nil, isUser: true))
        case .assistant(let text, let card):
            if case .draft(let draft) = card { activeDraft = draft.id }
            if case .choices(let options) = card { activeChoices = options }
            if case .pizza(let draft) = card { activePizza = draft.id; activePayment = nil }
            if case .pizzaPayment(let payment) = card {
                activePayment = payment.id
                activePizza = nil
                if openingCheckout, let url = payment.url { paymentPage = BrowserSession(url: url) }
            }
            if case .pizzaReceipt = card { activePayment = nil; activePizza = nil }
            if case .meeting(let meeting) = card { activeMeeting = meeting.id }
            if case .deliveryAuthorization(let auth) = card { activeDeliveryAuth = auth.id; activePizza = nil }
            messages.append(Message(text: text, card: card, isUser: false))
        case .progress(let label): progress = label
        case .speak(let text): voice.speak(text)
        }
    }

    func launch(_ operation: @escaping @MainActor () async -> Void) {
        guard work == nil else { return }
        busy = true
        progress = "Выполняю запрос"
        started = Date()
        work = Task { @MainActor in
            await operation()
            activePizza = conversation.activePizzaReviewID
            activeDeliveryAuth = conversation.activePizzaAuthorizationID
            activeMeeting = conversation.activeMeetingID
            work = nil
            busy = false
            progress = ""
            if let saved = queuedFile {
                queuedFile = nil
                browserSaved(saved.file, from: saved.page)
            }
        }
    }

    func send(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, work == nil else { return }
        input = ""
        launch { await self.conversation.submit(text) }
    }

    func payPizza(_ id: UUID) {
        launch {
            self.openingCheckout = true
            defer { self.openingCheckout = false }
            await self.conversation.payPizza(id)
        }
    }
    func testPayment(_ id: UUID) {
        activePayment = nil
        launch { await self.conversation.testPizzaPayment(id) }
    }
    func checkPizza() {
        activePayment = nil
        launch { await self.conversation.checkPizza() }
    }
    func authorizeDelivery(_ id: UUID) { launch { await self.conversation.authorizeDelivery(id) } }
    func addMeeting(_ id: UUID) { launch { await self.conversation.saveMeeting(id) } }

    func open(_ item: InboxItem) {
        activeDraft = nil
        activeChoices = nil
        launch { await self.conversation.readInboxItem(item) }
    }

    func choose(_ index: Int, options: [String]) {
        activeChoices = nil
        launch { await self.conversation.selectCurrent(index, matching: options) }
    }
    func approve(_ id: UUID) {
        activeDraft = nil
        launch { await self.conversation.approve(id) }
    }
    func edit(_ id: UUID, text: String) { conversation.replaceDraft(id, body: text) }
    func discard(_ id: UUID) { activeDraft = nil; conversation.discard(id) }
    func stop() { progress = "Останавливаю действие"; work?.cancel() }
    func browserSaved(_ url: URL, from page: URL) {
        if work != nil { queuedFile = (url, page) }
        else { launch { await self.conversation.browserSaved(url, from: page) } }
    }
}

@MainActor struct ChatScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = ChatModel()
    @State private var showConnections = false
    @State private var showStudio = false
    @State private var browser: BrowserSession?
    @State private var filePreview: URL?
    @State private var editing: Draft?
    @State private var editedText = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        if model.messages.isEmpty { welcome }
                        ForEach(model.messages) { message in row(message) }
                        Color.clear.frame(height: 2).id("bottom")
                    }
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.messages.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.20)) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
            if model.busy { taskStatus }
            Composer(model: model, voice: model.voice, focused: $focused)
        }
        .foregroundStyle(Palette.primary)
        .background(Palette.base.ignoresSafeArea())
        .sheet(isPresented: $showStudio) { StudioSheet() }
        .sheet(isPresented: $showConnections) {
            Connections(configuration: model.configuration, telegram: model.tools.telegram, qwen: model.qwen)
        }
        .sheet(item: $browser) { session in
            BrowserView(session: session, onSaved: { model.browserSaved($0, from: session.url) }) { model.send("Продолжи") }
        }
        .sheet(item: $model.paymentPage, onDismiss: model.checkPizza) { session in
            PaymentWebView(url: session.url) { model.paymentPage = nil }.ignoresSafeArea()
        }
        .sheet(item: $editing) { draft in
            NavigationStack {
                TextEditor(text: $editedText)
                    .font(.body)
                    .padding()
                    .navigationTitle("Ответ · \(draft.recipient.name)")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { editing = nil } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") { model.edit(draft.id, text: editedText); editing = nil }
                                .disabled(editedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
            }.presentationDetents([.medium, .large])
        }
        .quickLookPreview($filePreview)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.qwen.releaseMemory() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            model.qwen.releaseMemory()
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Image(systemName: "asterisk")
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Palette.base)
                .frame(width: 38, height: 38)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            Text("Ладно").font(.system(.title3, design: .rounded).weight(.heavy)).accessibilityAddTraits(.isHeader)
            Spacer()
            Menu {
                Button("Подключения", systemImage: "link") { focused = false; showConnections = true }
                Button("Студия", systemImage: "rectangle.stack") { focused = false; showStudio = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 44, height: 44)
                    .background(Palette.panel, in: Circle())
            }.accessibilityLabel("Меню")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("С чего начнём?")
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) {
                suggestion("Найди мастерскую рядом", icon: "map")
                suggestion("Кто написал в Telegram?", icon: "bubble.left.and.bubble.right")
                suggestion("Закажи домой пиццу", icon: "takeoutbag.and.cup.and.straw", insert: true)
            }
        }
        .padding(.top, 34)
        .padding(.bottom, 16)
    }

    private func suggestion(_ text: String, icon: String, insert: Bool = false) -> some View {
        Button {
            if insert { model.input = "\(text) "; focused = true }
            else { model.send(text) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Palette.accent).frame(width: 24)
                Text(text).foregroundStyle(Palette.primary)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.left").font(.caption).foregroundStyle(Palette.secondary)
            }
            .font(.body)
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Palette.line) }
        }
        .buttonStyle(.plain)
    }

    private func row(_ message: ChatModel.Message) -> some View {
        Group {
            if message.isUser {
                HStack {
                    Spacer(minLength: 42)
                    Text(message.text)
                        .textSelection(.enabled)
                        .padding(.vertical, 12).padding(.horizontal, 15)
                        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 17))
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(message.text).textSelection(.enabled)
                    if let card = message.card { cardView(card) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.body)
        .lineSpacing(4)
    }

    private var taskStatus: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small).tint(Palette.accent)
            TimelineView(.periodic(from: model.started, by: 1)) { time in
                Text("\(model.progress) · \(max(0, Int(time.date.timeIntervalSince(model.started)))) с")
                    .font(.footnote).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 8)
            Button(action: model.stop) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 44, height: 40)
            }.accessibilityLabel("Остановить действие")
        }.padding(.leading, 20).padding(.trailing, 12)
    }

    @ViewBuilder private func cardView(_ card: Card) -> some View {
        switch card {
        case .places(let items):
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, place in
                    if index > 0 { Divider().overlay(Palette.line).padding(.horizontal, 14) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(index + 1). \(place.name)").font(.headline)
                        Text(place.address).font(.subheadline).foregroundStyle(Palette.secondary)
                        HStack(spacing: 16) {
                            Button("Apple Maps") { place.point.mapItem(place.name).openInMaps(launchOptions: nil) }
                            if let url = place.website { Button("Сайт") { browser = BrowserSession(url: url) } }
                        }.font(.subheadline.weight(.medium))
                    }.padding(14)
                }
            }.cardSurface()
        case .sources(let sources):
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sources) { source in
                    Button {
                        browser = BrowserSession(url: source.url)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(source.title).font(.headline).foregroundStyle(Palette.primary)
                            if !source.summary.isEmpty { Text(source.summary).font(.subheadline).foregroundStyle(Palette.secondary) }
                            Label(source.url.host ?? "Открыть источник", systemImage: "arrow.up.right")
                                .font(.caption).foregroundStyle(Palette.accent)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    }.buttonStyle(.plain)
                    if source.id != sources.last?.id { Divider().overlay(Palette.line).padding(.horizontal, 14) }
                }
            }.cardSurface()
        case .route(let route):
            RouteCard(route: route)
        case .inbox(let items):
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { Divider().overlay(Palette.line).padding(.horizontal, 14) }
                    Button {
                        model.open(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(index + 1). \(item.recipient.label)").font(.headline).foregroundStyle(Palette.primary)
                            Text("\(item.unread) непрочит. · \(item.author.map { "\($0) — " } ?? "")\(item.preview)").font(.subheadline).foregroundStyle(Palette.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    }.buttonStyle(.plain).disabled(model.busy)
                }
            }.cardSurface()
        case .choices(let choices):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(choices.enumerated()), id: \.offset) { index, label in
                    Button { model.choose(index + 1, options: choices) } label: {
                        Text("\(index + 1). \(label)").frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    }.buttonStyle(.plain).cardSurface().disabled(model.busy || model.activeChoices != choices)
                }
            }
        case .draft(let draft):
            VStack(alignment: .leading, spacing: 12) {
                Text(draft.recipient.label).font(.headline)
                Text(draft.preview).textSelection(.enabled).foregroundStyle(Palette.secondary)
                if model.activeDraft == draft.id {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { draftActions(draft) }
                        VStack(alignment: .leading, spacing: 8) { draftActions(draft) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .disabled(model.busy)
                }
            }.padding(14).cardSurface()
        case .file(let url):
            fileRow(url).cardSurface()
        case .project(let files):
            VStack(spacing: 0) {
                ForEach(files, id: \.self) { url in
                    fileRow(url)
                    if url != files.last { Divider().overlay(Palette.line).padding(.horizontal, 14) }
                }
            }.cardSurface()
        case .browser(let url):
            Button { browser = BrowserSession(url: url) } label: {
                Label("Открыть \(url.host ?? "сайт")", systemImage: "safari")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14).cardSurface()
            }.buttonStyle(.plain)
        case .pizza(let review):
            VStack(alignment: .leading, spacing: 10) {
                if review.isTest { Label("Тестовый заказ", systemImage: "testtube.2").font(.caption).foregroundStyle(Palette.accent) }
                Text(review.cart.offer.restaurant).font(.subheadline).foregroundStyle(Palette.secondary)
                Text("\(review.cart.offer.name) · \(review.cart.offer.sizeCM) см").font(.headline)
                Text("Тесто — \(review.cart.offer.dough)").foregroundStyle(Palette.secondary)
                Label(review.cart.address, systemImage: "location")
                Label(review.cart.offer.estimate, systemImage: "clock")
                Text("Пицца \(PizzaOffer.rubles(review.cart.offer.food)) · доставка \(PizzaOffer.rubles(review.cart.offer.delivery)) · сборы \(PizzaOffer.rubles(review.cart.offer.fees))")
                    .font(.subheadline).foregroundStyle(Palette.secondary)
                if let source = review.cart.offer.freshReview()?.source {
                    Link("Источник отзыва", destination: source).font(.subheadline)
                }
                if let source = review.cart.offer.source, source.safeHTTPS {
                    Link("Источник предложения", destination: source).font(.subheadline)
                }
                if model.activePizza == review.id {
                    Button(review.isTest ? "Тестовая оплата \(review.cart.offer.amount)" : "Оплатить \(review.cart.offer.amount)") {
                        model.payPizza(review.id)
                    }.buttonStyle(.borderedProminent).tint(Palette.accent).foregroundStyle(Palette.base).disabled(model.busy)
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).cardSurface()
        case .deliveryWebsite(let url):
            Button {
                browser = BrowserSession(url: url, letsContinue: false)
            } label: {
                Label("Открыть Додо Пиццу", systemImage: "safari")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14).cardSurface()
            }.buttonStyle(.plain)
        case .deliveryAuthorization(let card):
            VStack(alignment: .leading, spacing: 10) {
                Text(card.authorization.site.host ?? "Сайт сервиса").font(.headline)
                if !card.authorization.fields.isEmpty {
                    let labels = card.authorization.fields.map { field in
                        ["address": "адрес доставки", "name": "имя", "phone": "телефон", "email": "электронная почта"][field] ?? field
                    }
                    Text("Данные формы — \(labels.joined(separator: ", "))").font(.subheadline).foregroundStyle(Palette.secondary)
                    let prefilled = zip(card.authorization.fields, labels).filter { card.prefilled.contains($0.0) }.map { $0.1 }
                    if !prefilled.isEmpty {
                        Text("Из профиля будут подставлены: \(prefilled.joined(separator: ", ")).")
                            .font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
                if model.activeDeliveryAuth == card.id {
                    Button(card.authorization.step == .registration ? "Согласен открыть регистрацию" : "Открыть вход") {
                        model.authorizeDelivery(card.id)
                    }.buttonStyle(.bordered).disabled(model.busy)
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).cardSurface()
        case .pizzaPayment(let payment):
            if model.activePayment == payment.id {
                VStack(alignment: .leading, spacing: 10) {
                    if let url = payment.url {
                        Button("Открыть платёжный интерфейс") { model.paymentPage = BrowserSession(url: url) }
                            .buttonStyle(.borderedProminent).tint(Palette.accent).foregroundStyle(Palette.base)
                    } else if let id = payment.testID {
                        Button("Подтвердить тестовую оплату") { model.testPayment(id) }
                            .buttonStyle(.borderedProminent).tint(Palette.accent).foregroundStyle(Palette.base)
                    }
                    Button("Проверить заказ", action: model.checkPizza)
                }.disabled(model.busy).padding(14).frame(maxWidth: .infinity, alignment: .leading).cardSurface()
            }
        case .pizzaReceipt(let receipt):
            VStack(alignment: .leading, spacing: 8) {
                Text("Заказ №\(receipt.id)").font(.headline)
                if let url = receipt.url { Link("Открыть заказ", destination: url) }
                Button("Обновить статус", action: model.checkPizza).disabled(model.busy)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).cardSurface()
        case .meeting(let meeting):
            VStack(alignment: .leading, spacing: 10) {
                Text(meeting.title).font(.headline)
                Text(meeting.start.formatted(date: .long, time: .shortened)).foregroundStyle(Palette.secondary)
                Text("Длительность — 1 час").font(.subheadline).foregroundStyle(Palette.secondary)
                Button("Добавить в календарь") { model.addMeeting(meeting.id) }
                    .buttonStyle(.borderedProminent).tint(Palette.accent).foregroundStyle(Palette.base)
                    .disabled(model.busy || model.activeMeeting != meeting.id)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).cardSurface()
        case .delivery(_, _, _):
            if let url = URL(string: "tg://") {
                Link(destination: url) { Label("Открыть Telegram", systemImage: "arrow.up.right.square") }
                    .font(.subheadline)
            }
        }
    }

    private func fileRow(_ url: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc").foregroundStyle(Palette.accent)
            Button(url.lastPathComponent) { filePreview = url }.multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            ShareLink(item: url) { Image(systemName: "square.and.arrow.up").accessibilityLabel("Поделиться файлом") }
        }.padding(14)
    }

    @ViewBuilder private func draftActions(_ draft: Draft) -> some View {
        Button("Отправить") { model.approve(draft.id) }
            .buttonStyle(.borderedProminent).tint(Palette.accent).foregroundStyle(Palette.base)
        if draft.body != nil {
            Button("Изменить") { editedText = draft.body ?? ""; editing = draft }
        }
        Button("Отмена") { model.discard(draft.id) }.foregroundStyle(Palette.secondary)
    }
}

private struct PaymentWebView: UIViewControllerRepresentable {
    let url: URL
    let close: () -> Void

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let close: () -> Void
        init(close: @escaping () -> Void) { self.close = close }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { close() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(close: close) }
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let browser = SFSafariViewController(url: url)
        browser.delegate = context.coordinator
        return browser
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

private struct RouteCard: View {
    let route: WalkingRoute
    private var region: MKCoordinateRegion {
        let lats = (route.path + [route.start, route.destination.point]).map(\.latitude)
        let lons = (route.path + [route.start, route.destination.point]).map(\.longitude)
        let minLat = lats.min() ?? route.start.latitude
        let maxLat = lats.max() ?? route.start.latitude
        let minLon = lons.min() ?? route.start.longitude
        let maxLon = lons.max() ?? route.start.longitude
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
                                  span: MKCoordinateSpan(latitudeDelta: max(0.004, (maxLat - minLat) * 1.35),
                                                         longitudeDelta: max(0.004, (maxLon - minLon) * 1.35)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Map(initialPosition: .region(region), interactionModes: []) {
                if route.path.count >= 2 {
                    MapPolyline(coordinates: route.path.map(\.coordinate)).stroke(Palette.accent, lineWidth: 5)
                }
                Marker(route.destination.name, coordinate: route.destination.point.coordinate).tint(Palette.accent)
            }.frame(height: 182)
            .accessibilityLabel("Карта пешего маршрута")
            VStack(alignment: .leading, spacing: 8) {
                Text(route.destination.name).font(.headline)
                let distance = route.meters < 1000 ? "\(Int(route.meters.rounded())) м" :
                    "\((route.meters / 1000).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "ru_RU")))) км"
                Label("\(max(1, Int(ceil(route.seconds / 60)))) мин · \(distance)", systemImage: "figure.walk")
                    .font(.subheadline).foregroundStyle(Palette.secondary)
                Button("Открыть в Apple Maps") {
                    MKMapItem.openMaps(with: [route.start.mapItem("Старт"), route.destination.point.mapItem(route.destination.name)],
                                       launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
                }.font(.subheadline.weight(.semibold))
            }.padding(14)
        }.cardSurface().clipShape(RoundedRectangle(cornerRadius: 17))
    }
}

@MainActor private struct Composer: View {
    @ObservedObject var model: ChatModel
    @ObservedObject var voice: Voice
    var focused: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !voice.issue.isEmpty { Text(voice.issue).font(.footnote).foregroundStyle(Palette.secondary) }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Что сделать?", text: $model.input, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.body)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 13)
                    .frame(minHeight: 48)
                    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 19))
                    .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(Palette.line))
                    .focused(focused)
                Button {
                    let text = model.input.trimmingCharacters(in: .whitespacesAndNewlines)
                    if voice.recording {
                        voice.finishRecording()
                        focused.wrappedValue = true
                    } else if text.isEmpty {
                        focused.wrappedValue = false
                        let draftAtStart = model.activeDraft
                        Task {
                            await voice.start { transcript, isFinal in
                                model.input = transcript
                                if isFinal, let draftAtStart, model.activeDraft == draftAtStart, Commands.isConfirmation(transcript),
                                   Commands.normalized(transcript) != "да" {
                                    model.send(transcript)
                                }
                            }
                        }
                    } else {
                        model.send(text)
                    }
                } label: {
                    let empty = model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Image(systemName: voice.recording ? "waveform" : (empty ? "mic.fill" : "arrow.up"))
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 48, height: 48)
                        .foregroundStyle(Palette.base)
                        .background(Palette.accent, in: Circle())
                        .opacity(model.busy ? 0.45 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(voice.recording ? "Завершить диктовку" : (model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Диктовать" : "Отправить"))
                .disabled(model.busy)
            }
        }
        .frame(maxWidth: 620)
        .padding(.horizontal, 20)
        .padding(.top, 9)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Palette.base)
    }
}

private extension View {
    func cardSurface() -> some View {
        self.background(Palette.panel, in: RoundedRectangle(cornerRadius: 17))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}
