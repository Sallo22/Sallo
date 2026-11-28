import Foundation
import JavaScriptCore
import UIKit
import WebKit

private struct HostError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private actor LocalFiles {
    let stateURL: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        stateURL = support.appendingPathComponent("core-projects", isDirectory: true)
            .appendingPathComponent("state.json")
    }

    func read() throws -> Any {
        guard FileManager.default.fileExists(atPath: stateURL.path) else { return NSNull() }
        return try JSONSerialization.jsonObject(with: Data(contentsOf: stateURL))
    }

    func write(_ value: String) throws {
        try FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(value.utf8).write(to: stateURL, options: .atomic)
    }

    func artifact(_ marker: String, _ value: String) throws {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try Data(value.utf8).write(to: folder.appendingPathComponent(marker), options: .atomic)
    }
}

private final class ClientScheme: NSObject, WKURLSchemeHandler {
    static let root = Bundle.main.resourceURL!.appendingPathComponent("Client", isDirectory: true)

    static func resource(_ path: String) throws -> URL {
        let components = path.split(separator: "/")
        guard !components.isEmpty,
              components.allSatisfy({ $0 != ".." && $0 != "." && !$0.contains("\\") }) else {
            throw HostError("Недопустимое имя ресурса.")
        }
        return components.reduce(root) { $0.appendingPathComponent(String($1)) }
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        do {
            guard let url = task.request.url, url.scheme == "ladnostudio", url.host == "client" else {
                throw HostError("Адрес интерфейса не найден.")
            }
            let file = try Self.resource(url.path)
            let data = try Data(contentsOf: file)
            let type: String
            switch file.pathExtension {
            case "html": type = "text/html"
            case "js": type = "text/javascript"
            case "css": type = "text/css"
            case "json", "webmanifest": type = "application/json"
            case "svg": type = "image/svg+xml"
            case "txt": type = "text/plain"
            default: type = "application/octet-stream"
            }
            task.didReceive(URLResponse(url: url, mimeType: type, expectedContentLength: data.count,
                                        textEncodingName: type == "application/octet-stream" ? nil : "UTF-8"))
            task.didReceive(data)
            task.didFinish()
        } catch {
            task.didFailWithError(error)
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

@MainActor
final class ClientController: UIViewController, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
    private let files = LocalFiles()
    private var readers: [Int: PageReader] = [:]
    private var client: WKWebView!
    private let smoke = ProcessInfo.processInfo.arguments.contains("-core-smoke")
    private let schemeHandler = ClientScheme()

    override func loadView() {
        view = UIView()
        view.backgroundColor = UIColor(red: 0.08, green: 0.05, blue: 0.13, alpha: 1)
        let settings = WKWebViewConfiguration()
        settings.setURLSchemeHandler(schemeHandler, forURLScheme: "ladnostudio")
        settings.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "ladnostudio")
        if smoke {
            settings.userContentController.addUserScript(WKUserScript(
                source: "window.ladnoStudioSmoke = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        client = WKWebView(frame: .zero, configuration: settings)
        client.translatesAutoresizingMaskIntoConstraints = false
        client.backgroundColor = view.backgroundColor
        client.scrollView.backgroundColor = view.backgroundColor
        client.isOpaque = false
        client.scrollView.contentInsetAdjustmentBehavior = .never
        client.scrollView.bounces = false
        client.navigationDelegate = self
        view.addSubview(client)
        NSLayoutConstraint.activate([
            client.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            client.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            client.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            client.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        client.load(URLRequest(url: URL(string: "ladnostudio://client/index.html")!))
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        if url.scheme == "ladnostudio" && url.host == "client" {
            decisionHandler(.allow)
            return
        }
        if action.navigationType == .linkActivated && PageReader.valid(url) {
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.scheme == "ladnostudio",
              let input = message.body as? [String: Any], let operation = input["op"] as? String else {
            replyHandler(nil, "Недопустимый запрос интерфейса.")
            return
        }
        Task { @MainActor in
            do {
                replyHandler(try await self.perform(operation, input), nil)
            } catch {
                replyHandler(nil, error.localizedDescription)
            }
        }
    }

    private func perform(_ operation: String, _ input: [String: Any]) async throws -> Any {
        switch operation {
        case "state":
            return try await files.read()
        case "save":
            guard let state = input["state"] as? String else { throw HostError("Пустое состояние.") }
            try await files.write(state)
            return true
        case "asset":
            guard let name = input["name"] as? String, name.hasPrefix("models/") || name == "fixtures/courier.txt" else {
                throw HostError("Ресурс не найден.")
            }
            let url = try ClientScheme.resource(name)
            let data = try await Task.detached { try Data(contentsOf: url) }.value
            return url.pathExtension == "f32" ? data.base64EncodedString() : String(decoding: data, as: UTF8.self)
        case "browse":
            guard let value = input["url"] as? String, let url = URL(string: value), PageReader.valid(url),
                  let job = input["job"] as? Int else {
                throw HostError("Укажи адрес HTTP или HTTPS.")
            }
            let reader = PageReader()
            readers[job] = reader
            let port = UIView()
            port.translatesAutoresizingMaskIntoConstraints = false
            port.clipsToBounds = true
            port.isUserInteractionEnabled = false
            view.insertSubview(port, belowSubview: client)
            NSLayoutConstraint.activate([
                port.topAnchor.constraint(equalTo: client.topAnchor),
                port.leadingAnchor.constraint(equalTo: client.leadingAnchor),
                port.trailingAnchor.constraint(equalTo: client.trailingAnchor),
                port.bottomAnchor.constraint(equalTo: client.bottomAnchor)
            ])
            view.layoutIfNeeded()
            reader.view.frame = CGRect(x: 0, y: 0, width: max(390, port.bounds.width), height: 600)
            port.addSubview(reader.view)
            let cover = UIView(frame: port.bounds)
            cover.backgroundColor = view.backgroundColor
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            port.addSubview(cover)
            defer { readers.removeValue(forKey: job); port.removeFromSuperview() }
            return await reader.read(url, topic: input["topic"] as? String ?? "")
        case "cancel":
            if let job = input["job"] as? Int { readers[job]?.cancel() }
            return true
        case "export":
            guard let code = input["program"] as? String, let cues = input["cues"] as? [[Any]],
                  code.count < 16_000 else {
                throw HostError("Не удалось подготовить экспортёр.")
            }
            let source = String(decoding: try JSONSerialization.data(withJSONObject: cues), as: UTF8.self)
            return try await Task.detached {
                guard let context = JSContext() else { throw HostError("Экспортёр недоступен.") }
                context.setObject(source, forKeyedSubscript: "encoded" as NSString)
                context.evaluateScript(code)
                guard context.exception == nil,
                      let result = context.evaluateScript("render(JSON.parse(encoded))"), !result.isUndefined,
                      let text = result.toString(), context.exception == nil else {
                    throw HostError("Экспортёр не прошёл запуск.")
                }
                return text
            }.value
        case "share":
            guard let name = input["name"] as? String,
                  name.range(of: #"^scene-[0-9]+\.srt$"#, options: .regularExpression) != nil,
                  let body = input["body"] as? String else { throw HostError("Файл не найден.") }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("core-exports", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try Data(body.utf8).write(to: url, options: .atomic)
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = view
            sheet.popoverPresentationController?.sourceRect = view.bounds
            present(sheet, animated: true)
            return true
        case "smoke", "capture":
            guard smoke, let value = input["value"] as? String else { throw HostError("Команда недоступна.") }
            try await files.artifact(operation == "smoke" ? "core-smoke.json" : "core-capture.txt", value)
            return true
        default:
            throw HostError("Команда не найдена.")
        }
    }
}

@MainActor
private final class PageReader: NSObject, WKNavigationDelegate {
    let view: WKWebView
    private var problem: String?
    private var loaded = false

    override init() {
        let options = WKWebViewConfiguration()
        options.websiteDataStore = .nonPersistent()
        options.defaultWebpagePreferences.allowsContentJavaScript = true
        view = WKWebView(frame: .zero, configuration: options)
        super.init()
        view.navigationDelegate = self
    }

    static func valid(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") && url.host != nil &&
            url.user == nil && url.password == nil
    }

    func cancel() {
        problem = "Запрос отменён."
        view.stopLoading()
    }

    func read(_ url: URL, topic: String) async -> [String: Any] {
        view.load(URLRequest(url: url, timeoutInterval: 14))
        let deadline = Date().addingTimeInterval(16)
        var content: [String: Any] = [:]
        var contentStart: Date?
        let subject = Set(topic.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        while Date() < deadline {
            if let problem {
                content["status"] = problem
                break
            }
            if loaded {
                if contentStart == nil { contentStart = Date() }
                content = ((try? await view.evaluateJavaScript(Self.snapshot)) as? [String: Any]) ?? content
                let words = (content["paragraphs"] as? [String] ?? [])
                let visible = words.joined(separator: " ").lowercased()
                let found = subject.contains { term in
                    visible.contains(term) || (term.count >= 4 && visible.contains(String(term.prefix(4))))
                }
                if content["status"] is String || (topic.isEmpty && !words.isEmpty) || found { break }
                if let start = contentStart, Date().timeIntervalSince(start) >= 5 { break }
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        if !loaded && content["status"] == nil { content["status"] = "Страница не успела загрузиться." }
        content["paragraphs"] = content["paragraphs"] ?? []
        content["title"] = content["title"] ?? view.title ?? ""
        content["url"] = view.url?.absoluteString ?? url.absoluteString
        view.stopLoading()
        return content
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded = true }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { setError(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        setError(error)
    }

    private func setError(_ error: Error) {
        if problem == nil { problem = "Не удалось открыть страницу. " + error.localizedDescription }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame,
           let response = navigationResponse.response as? HTTPURLResponse, response.statusCode >= 400 {
            let code = response.statusCode
            problem = code == 401 ? "HTTP 401. Страница требует входа." : "Сайт вернул HTTP \(code)."
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, Self.valid(url),
              ["GET", "HEAD"].contains(action.request.httpMethod ?? "GET"), action.targetFrame != nil else {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    private static let snapshot = #"""
    (() => {
      const shown = element => !!element.getClientRects().length && getComputedStyle(element).visibility === 'visible' &&
        getComputedStyle(element).opacity !== '0' && !element.closest('[aria-hidden="true"],[hidden]');
      const title = [...document.querySelectorAll('h1')].find(shown)?.innerText || document.title || location.hostname;
      const body = document.body?.innerText || "";
      let status;
      if (/captcha|verify (?:that )?you are human|just a moment|капча|проверка браузера/i.test(title) ||
          (body.length < 1500 && /complete the captcha|verify you are human|подтвердите, что вы человек/i.test(body))) {
        status = "Страница показывает капчу или проверку посетителя.";
      } else if ([...document.querySelectorAll('input[type=password]')].some(shown) ||
          /^(log in|sign in|login|вход|авторизация)(?: |$)/i.test(title)) {
        status = "Страница показывает форму входа.";
      }
      const scope = [...document.querySelectorAll('main, article, [role=main]')].find(shown) || document;
      const paragraphs = [...scope.querySelectorAll('p,li,h2,h3,td,dd,pre,blockquote,section,div')]
        .filter(e => shown(e) && !e.querySelector('p,li,h2,h3,td,dd,pre,blockquote,section,div'))
        .map(e => e.innerText.trim()).filter(Boolean).slice(0, 2500);
      return {title, paragraphs: paragraphs.length ? paragraphs : body.trim().split(/\n+/).filter(Boolean), ...(status ? {status} : {})};
    })()
    """#
}
