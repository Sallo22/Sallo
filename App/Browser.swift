import SwiftUI
import WebKit
import AssistantCore

struct BrowserSession: Identifiable {
    let id = UUID()
    let url: URL
    var letsContinue = true
}

@MainActor final class BrowserController: NSObject, ObservableObject, WKNavigationDelegate, WKDownloadDelegate, WKUIDelegate {
    let web: WKWebView
    @Published private(set) var currentURL: URL?
    @Published var issue = ""
    @Published var downloading = false
    private var downloads: [ObjectIdentifier: (download: WKDownload, destination: URL)] = [:]
    private var mailRequest: MailRequest?
    private let onSaved: @MainActor (URL) -> Void

    init(url: URL, onSaved: @escaping @MainActor (URL) -> Void) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        web = WKWebView(frame: .zero, configuration: configuration)
        self.onSaved = onSaved
        super.init()
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        currentURL = webView.url
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        currentURL = webView.url
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        issue = "Не удалось открыть страницу. Проверь подключение."
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { issue = "Не удалось открыть страницу. Проверь подключение." }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, url.safeHTTPS || url.scheme == "blob" || url.absoluteString == "about:blank" else {
            return .cancel
        }
        return action.shouldPerformDownload ? .download : .allow
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        return disposition.hasPrefix("attachment") || !response.canShowMIMEType ? .download : .allow
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, action.request.url?.safeHTTPS == true { webView.load(action.request) }
        return nil
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        do {
            let url = try PrivateFiles.destination(suggestedFilename)
            downloads[ObjectIdentifier(download)] = (download, url)
            downloading = true
            return url
        } catch {
            issue = "Не удалось подготовить место для файла."
            return nil
        }
    }
    func downloadDidFinish(_ download: WKDownload) {
        if let item = downloads.removeValue(forKey: ObjectIdentifier(download)) { onSaved(item.destination) }
        downloading = !downloads.isEmpty
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let item = downloads.removeValue(forKey: ObjectIdentifier(download)) {
            try? FileManager.default.removeItem(at: item.destination.deletingLastPathComponent())
        }
        downloading = !downloads.isEmpty
        issue = "Браузер не завершил загрузку файла."
    }
    func stopDownloads() {
        let active = Array(downloads.values)
        downloads.removeAll()
        downloading = false
        for item in active {
            item.download.cancel { _ in
                try? FileManager.default.removeItem(at: item.destination.deletingLastPathComponent())
            }
        }
    }

    var supportsMail: Bool {
        guard let url = currentURL, let configured = URL(string: Vault.get("site.page")) else { return false }
        return url.sameOrigin(as: configured) && !Vault.get("site.otp.field").isEmpty && !Vault.get("site.mail.sender").isEmpty
    }

    func beginMail(_ reference: String) throws {
        guard supportsMail, let origin = currentURL else { throw AssistantIssue("Открой настроенный сайт, чтобы связать письмо со входом.") }
        let value = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 6, value.count <= 80,
              value.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil else {
            throw AssistantIssue("Введи идентификатор запроса с сайта. Он должен содержать 6–80 латинских букв, цифр, дефисов или подчёркиваний.")
        }
        mailRequest = MailRequest(origin: origin, reference: value, started: Date())
    }

    func fillCode() async throws {
        guard let request = mailRequest, let active = web.url, active.sameOrigin(as: request.origin),
              Date().timeIntervalSince(request.started) < 600 else {
            throw AssistantIssue("Укажи идентификатор нового запроса и запроси письмо на странице сайта.")
        }
        let code = try await Gmail().code(for: request)
        try Task.checkCancellation()
        guard let active = web.url, active.sameOrigin(as: request.origin),
              mailRequest?.reference == request.reference, mailRequest?.started == request.started else {
            throw AssistantIssue("Страница входа изменилась.")
        }
        let script = """
        if (location.hostname.toLowerCase() !== expectedHost || (location.port || '443') !== expectedPort ||
            location.protocol !== 'https:') return false;
        const matches = document.querySelectorAll(selector);
        if (matches.length !== 1 || !(matches[0] instanceof HTMLInputElement)) return false;
        const field = matches[0];
        if (field.disabled || field.readOnly || field.getClientRects().length === 0) return false;
        const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
        setter.call(field, code);
        field.dispatchEvent(new Event('input', {bubbles: true}));
        field.dispatchEvent(new Event('change', {bubbles: true}));
        return true;
        """
        let result = try await web.callAsyncJavaScript(script, arguments: [
            "expectedHost": request.origin.host?.lowercased() ?? "", "expectedPort": String(request.origin.port ?? 443),
            "selector": Vault.get("site.otp.field"), "code": code
        ], in: nil, contentWorld: .page)
        guard result as? Bool == true else { throw AssistantIssue("Поле кода не найдено на странице. Проверь селектор в настройках.") }
        mailRequest = nil
    }
}

struct BrowserWebView: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

@MainActor struct BrowserView: View {
    @StateObject private var browser: BrowserController
    @State private var mailSheet = false
    @State private var reference = ""
    @State private var mailPrepared = false
    @State private var mailCheck: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss
    let continueTask: () -> Void
    let letsContinue: Bool

    init(session: BrowserSession, onSaved: @escaping @MainActor (URL) -> Void, continueTask: @escaping () -> Void) {
        _browser = StateObject(wrappedValue: BrowserController(url: session.url, onSaved: onSaved))
        self.continueTask = continueTask
        letsContinue = session.letsContinue
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !browser.issue.isEmpty {
                    Text(browser.issue).font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                if browser.downloading {
                    HStack {
                        ProgressView()
                        Text("Скачиваю файл")
                        Spacer()
                        Button("Остановить") { browser.stopDownloads() }
                    }.padding(12).font(.footnote)
                }
                BrowserWebView(web: browser.web)
            }
            .navigationTitle(browser.currentURL?.host ?? "Браузер")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Закрыть") { dismiss() } }
                if letsContinue {
                    ToolbarItem(placement: .topBarTrailing) { Button("Продолжить") { dismiss(); continueTask() } }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button { browser.web.goBack() } label: { Label("Назад", systemImage: "chevron.left") }
                    Spacer()
                    Button { browser.web.reload() } label: { Label("Обновить", systemImage: "arrow.clockwise") }
                    if browser.supportsMail {
                        Spacer()
                        if mailPrepared {
                            Button("Вставить код") {
                                guard mailCheck == nil else { return }
                                mailCheck = Task {
                                    defer { mailCheck = nil }
                                    do {
                                        try await browser.fillCode()
                                        mailPrepared = false
                                        browser.issue = "Код вставлен. Подтверди вход на странице."
                                    } catch is CancellationError {} catch {
                                        browser.issue = (error as? AssistantIssue)?.errorDescription ?? "Не удалось получить или вставить код."
                                    }
                                }
                            }.disabled(mailCheck != nil)
                        } else { Button("Связать письмо") { mailSheet = true } }
                    }
                }
            }
        }
        .onDisappear { mailCheck?.cancel(); browser.stopDownloads() }
        .sheet(isPresented: $mailSheet) {
            NavigationStack {
                Form {
                    Text("Введи идентификатор, который сайт добавит в тему письма. Затем запроси письмо на сайте и нажми «Вставить код».")
                    TextField("Идентификатор запроса", text: $reference)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Начать проверку") {
                        do {
                            try browser.beginMail(reference)
                            mailPrepared = true
                            reference = ""
                            mailSheet = false
                        } catch { browser.issue = error.localizedDescription; mailSheet = false }
                    }
                }.navigationTitle("Вход по письму").navigationBarTitleDisplayMode(.inline)
            }.presentationDetents([.medium, .large])
        }
    }
}

struct MailRequest {
    let origin: URL
    let reference: String
    let started: Date
}

private struct Gmail {
    private struct List: Decodable {
        struct Result: Decodable { let id: String }
        let messages: [Result]?
        let nextPageToken: String?
    }

    private struct Message: Decodable {
        struct Part: Decodable {
            struct Header: Decodable { let name: String; let value: String }
            struct Body: Decodable { let data: String? }
            let mimeType: String?
            let headers: [Header]?
            let body: Body?
            let parts: [Part]?
            var plainText: [String] {
                if mimeType == "text/plain", var value = body?.data {
                    value = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                    value += String(repeating: "=", count: (4 - value.count % 4) % 4)
                    if let data = Data(base64Encoded: value) { return [String(decoding: data, as: UTF8.self)] }
                }
                return (parts ?? []).flatMap(\.plainText)
            }
            func header(_ name: String) -> String? {
                headers?.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
            }
        }

        let internalDate: String
        let payload: Part
    }

    func code(for login: MailRequest) async throws -> String {
        let sender = Vault.get("site.mail.sender").lowercased()
        guard sender.range(of: #"^[a-z0-9._+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$"#, options: .regularExpression) != nil else {
            throw AssistantIssue("Укажи точный адрес отправителя в настройках сайта.")
        }
        let token = Vault.get("gmail.token")
        guard !token.isEmpty else { throw AssistantIssue("Для поиска письма нужен токен Gmail в меню «Подключения».") }
        let after = Int(login.started.timeIntervalSince1970)
        let base = URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages")!
        var listURL = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        listURL.queryItems = [.init(name: "q", value: "from:\(sender) after:\(after) subject:\"\(login.reference)\""),
                              .init(name: "maxResults", value: "10")]
        let list = try JSONDecoder().decode(List.self, from: try await get(listURL.url!, token: token))
        guard list.nextPageToken == nil else { throw AssistantIssue("Нашлось слишком много писем для запроса.") }
        var matches: [[String]] = []
        for item in list.messages ?? [] {
            guard item.id.range(of: #"^[a-zA-Z0-9_-]+$"#, options: .regularExpression) != nil else { continue }
            var detail = URLComponents(url: base.appendingPathComponent(item.id), resolvingAgainstBaseURL: false)!
            detail.queryItems = [.init(name: "format", value: "full")]
            let message = try JSONDecoder().decode(Message.self, from: try await get(detail.url!, token: token))
            guard let millis = Double(message.internalDate), millis / 1000 >= login.started.timeIntervalSince1970,
                  let from = message.payload.header("From"),
                  (Commands.captures(#"<([^<>]+)>\s*$"#, in: from)?.first ?? from).lowercased() == sender,
                  let subject = message.payload.header("Subject"),
                  subject.range(of: "(?<![A-Za-z0-9_-])" + NSRegularExpression.escapedPattern(for: login.reference) +
                                "(?![A-Za-z0-9_-])", options: .regularExpression) != nil else { continue }
            let senderDomain = sender.split(separator: "@").last.map(String.init) ?? ""
            let authentication = message.payload.header("Authentication-Results")?.lowercased() ?? ""
            let domainPattern = #"\bdmarc=pass[^;]*\bheader\.from="# +
                NSRegularExpression.escapedPattern(for: senderDomain) + #"(?=[\s;]|$)"#
            guard authentication.hasPrefix("mx.google.com;"),
                  authentication.range(of: domainPattern, options: .regularExpression) != nil else { continue }
            let body = message.payload.plainText.joined(separator: "\n")
            let pattern = try NSRegularExpression(pattern: #"(?i)(?:код(?: подтверждения| входа)?|verification code|login code)\s*[:—-]?\s*([0-9]{4,8})(?![0-9])"#)
            let codes = pattern.matches(in: body, range: NSRange(body.startIndex..., in: body)).compactMap { match in
                Range(match.range(at: 1), in: body).map { String(body[$0]) }
            }
            matches.append(codes)
        }
        guard !matches.isEmpty else { throw AssistantIssue("Подходящее письмо ещё не найдено. Проверь идентификатор и повтори.") }
        guard matches.count == 1, let only = matches.first, Set(only).count == 1, let code = only.first else {
            throw AssistantIssue("В почте не удалось однозначно выбрать код для этого запроса.")
        }
        return code
    }

    private func get(_ url: URL, token: String) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await HTTP.data(request, service: "Gmail")
    }
}
