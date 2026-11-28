import Foundation
import WebKit
import AssistantCore

final class SameOriginRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let destination = request.url, let origin = task.originalRequest?.url, destination.sameOrigin(as: origin) else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

enum HTTP {
    static func check(_ response: URLResponse, service: String) throws {
        guard let response = response as? HTTPURLResponse else { throw AssistantIssue("\(service) не вернул HTTP-ответ.") }
        guard (200...299).contains(response.statusCode) else {
            throw AssistantIssue("\(service) вернул HTTP \(response.statusCode). Проверь доступ и настройки.")
        }
    }

    static func request(_ url: URL, site: URL? = nil) async -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpShouldHandleCookies = false
        if let site, url.sameOrigin(as: site), let host = url.host {
            let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies().filter { cookie in
                let domain = cookie.domain.lowercased()
                let path = url.path.isEmpty ? "/" : url.path
                let domainMatches = host == domain || (domain.hasPrefix(".") && (host == String(domain.dropFirst()) || host.hasSuffix(domain)))
                let cookiePath = cookie.path
                let pathMatches = path == cookiePath || path.hasPrefix(cookiePath.hasSuffix("/") ? cookiePath : "\(cookiePath)/")
                return domainMatches && pathMatches && (cookie.expiresDate.map { $0 > Date() } ?? true)
            }
            for (field, value) in HTTPCookie.requestHeaderFields(with: cookies) { request.setValue(value, forHTTPHeaderField: field) }
        }
        return request
    }

    static func data(_ request: URLRequest, service: String) async throws -> Data {
        let client = URLSession(configuration: .ephemeral, delegate: SameOriginRedirects(), delegateQueue: nil)
        defer { client.finishTasksAndInvalidate() }
        let (data, response) = try await client.data(for: request)
        try check(response, service: service)
        return data
    }
}

@MainActor final class LanguageModel: IntentModel {
    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    private let local: LocalQwen

    init(local: LocalQwen) { self.local = local }

    private static let intentGrammar = #"""
    root ::= "{" ws "\"action\"" ws ":" ws action ws "," ws "\"query\"" ws ":" ws optionalText ws "," ws "\"index\"" ws ":" ws optionalNumber ws "," ws "\"body\"" ws ":" ws optionalText ws "}"
    action ::= "\"" ("places" | "web" | "walk" | "unread" | "read" | "reply" | "download" | "downloadAndSend" | "sendFile" | "status" | "calendar" | "pizzaOrder" | "unknown") "\""
    optionalText ::= "null" | "\"" ([^"\\\x00-\x1F] | "\\" ["\\/bfnrt])* "\""
    optionalNumber ::= "null" | [1-9] [0-9]{0,2}
    ws ::= [ \t\n]?
    """#

    func parse(_ text: String, context: ConversationContext) async throws -> Intent? {
        let instruction = """
        Ты классифицируешь пользовательскую команду для личного iOS-помощника.
        Верни один JSON-объект с action, query, index, body. Допустимые action:
        places (найти место рядом), web (найти информацию), walk (пеший маршрут),
        unread (непрочитанные Telegram), read (прочитать сообщение из списка),
        reply (подготовить ответ, без отправки), download, downloadAndSend (скачать и подготовить отправку в Избранное),
        sendFile (подготовить последний файл для Избранного), status (статус файла),
        calendar (извлечь встречу из Telegram и предложить сохранить в календарь),
        pizzaOrder (подготовить корзину пиццы, query — только название и условия без адреса), unknown.
        Используй index с 1 для порядка в последнем списке. Для places и web дай краткий поисковый запрос,
        для walk дай query как точное название или адрес, либо null для «туда». Для reply query — имя,
        null для выбранного контакта, body — только явно продиктованный текст без исправлений.
        Никогда не придумывай адресатов, URL, текст ответа или состояние доставки.
        Только классифицируй запрос. В последней выдаче мест: \(context.placeCount), в сводке: \(context.inboxCount).
        Выбран контакт: \(context.hasRecipient), есть файл: \(context.hasFile).
        Последние типы действий: \(context.recentActions.map(\.rawValue).joined(separator: ", ")).
        """
        if local.selected {
            let result = try await local.complete(prompt: QwenPrompt.chat(system: instruction, user: text),
                                                  grammar: Self.intentGrammar, maxTokens: 160)
            return validate(result, text: text)
        }
        let key = Vault.get("model.key")
        guard !key.isEmpty else {
            throw AssistantIssue("Для свободных фраз скачай Qwen3‑1.7B в меню «Подключения».")
        }
        let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let model = Vault.get("model")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model.isEmpty ? "gpt-4.1-mini" : model,
            "response_format": ["type": "json_object"],
            "messages": [["role": "system", "content": instruction], ["role": "user", "content": String(text.prefix(3000))]]
        ])
        let payload = try await HTTP.data(request, service: "Модель")
        return validate(try JSONDecoder().decode(Response.self, from: payload).choices.first?.message.content, text: text)
    }

    private func validate(_ result: String?, text: String) -> Intent? {
        guard let result, let intent = try? JSONDecoder().decode(Intent.self, from: Data(result.utf8)),
              intent.action != .browser,
              intent.query.map({ Commands.httpsURL($0) == nil && $0.count <= 400 }) ?? true,
              intent.body.map({ text.contains($0) }) ?? true else { return nil }
        return intent
    }
}

@MainActor final class RemoteServices {
    private struct BraveResponse: Decodable {
        struct Web: Decodable {
            struct Result: Decodable { let title: String; let url: String; let description: String? }
            let results: [Result]
        }
        let web: Web?
    }

    private struct AssetResponse: Decodable {
        let status: String
        let downloadURL: URL?
        let pageURL: URL?
        let progress: Int?
        enum CodingKeys: String, CodingKey {
            case status, progress
            case downloadURL = "download_url"
            case pageURL = "page_url"
        }
    }

    func search(_ query: String) async throws -> [Source] {
        let key = Vault.get("brave.key")
        guard !key.isEmpty else { throw AssistantIssue("Подключи Brave Search в меню «Подключения».") }
        var endpoint = URLComponents(string: "https://api.search.brave.com/res/v1/web/search")!
        endpoint.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "count", value: "5"),
                               URLQueryItem(name: "search_lang", value: "ru")]
        var request = URLRequest(url: endpoint.url!, timeoutInterval: 20)
        request.setValue(key, forHTTPHeaderField: "X-Subscription-Token")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let payload = try await HTTP.data(request, service: "Brave Search")
        return try (JSONDecoder().decode(BraveResponse.self, from: payload).web?.results ?? []).compactMap { item in
            guard let url = URL(string: item.url), url.safeHTTPS else { return nil }
            let summary = item.description?.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) ?? ""
            return Source(title: item.title, url: url, summary: summary)
        }
    }

    func asset(_ query: String?) async throws -> AssetStatus {
        let page = URL(string: Vault.get("site.page")).flatMap { $0.safeHTTPS ? $0 : nil }
        let configured = Vault.get("site.status")
        guard !configured.isEmpty else {
            if let page { return .manual(page) }
            throw AssistantIssue("Пришли HTTPS-ссылку на файл или укажи страницу сервиса в меню «Подключения».")
        }
        guard let page, let endpoint = URL(string: configured), endpoint.sameOrigin(as: page),
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw AssistantIssue("Страница сервиса и адрес проверки статуса должны быть на одном HTTPS-сайте.")
        }
        if let query, !query.isEmpty {
            components.queryItems = (components.queryItems ?? []).filter { $0.name != "q" } + [.init(name: "q", value: query)]
        }
        guard let url = components.url else { throw AssistantIssue("Проверь адрес сервиса в настройках.") }
        let request = await HTTP.request(url, site: page)
        do {
            let payload = try await HTTP.data(request, service: "Сервис файлов")
            let prefix = String(decoding: payload.prefix(160), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if prefix.hasPrefix("<!doctype html") || prefix.hasPrefix("<html") { return .manual(page) }
            let result = try JSONDecoder().decode(AssetResponse.self, from: payload)
            switch result.status {
            case "ready":
                guard let url = result.downloadURL, url.safeHTTPS else { throw AssistantIssue("Сервис сообщил о готовности без HTTPS-ссылки на файл.") }
                return .ready(url)
            case "processing":
                if let percent = result.progress, (0...100).contains(percent) {
                    return .processing("Сервис обрабатывает файл · \(percent)%")
                }
                return .processing("Сервис сообщил, что файл ещё обрабатывается.")
            case "login_required", "manual":
                let target = result.pageURL.flatMap { $0.sameOrigin(as: page) ? $0 : nil } ?? page
                return .manual(target)
            case "failed": throw AssistantIssue("Сервис сообщил, что обработка файла завершилась ошибкой.")
            default: throw AssistantIssue("Сервис вернул неизвестный статус файла.")
            }
        } catch let issue as AssistantIssue {
            if let description = issue.errorDescription, description.contains("HTTP 401") || description.contains("HTTP 403") {
                return .manual(page)
            }
            throw issue
        } catch is DecodingError {
            throw AssistantIssue("Сервис вернул статус в неожиданном формате. Проверь адрес и контракт API.")
        }
    }

    func download(_ url: URL, useSiteSession: Bool) async throws -> URL {
        guard url.safeHTTPS else { throw AssistantIssue("Для скачивания нужна HTTPS-ссылка.") }
        let session = URLSession(configuration: .ephemeral, delegate: SameOriginRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let site = useSiteSession ? url : URL(string: Vault.get("site.page"))
        let request = await HTTP.request(url, site: site)
        let (temporary, response) = try await session.download(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, [301, 302, 303, 307, 308, 401, 403].contains(status) {
            throw DownloadIssue.needsBrowser(url)
        }
        try HTTP.check(response, service: "Загрузка")
        try Task.checkCancellation()
        guard response.mimeType != "text/html" else { throw DownloadIssue.needsBrowser(url) }
        let destination = try PrivateFiles.destination(response.suggestedFilename ?? url.lastPathComponent)
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }
}
