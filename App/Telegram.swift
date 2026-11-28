import Foundation
import Combine
import Security
import TDLibFramework
import AssistantCore

private struct TDError: Error, LocalizedError {
    let code: Int
    var errorDescription: String? {
        switch code {
        case 400: return "Telegram отклонил запрос (400). Проверь контакт, права или данные входа."
        case 401: return "Нужно войти в Telegram через «Подключения»."
        case 403: return "Telegram запретил это действие (403)."
        case 429: return "Telegram ограничил частоту запросов (429). Попробуй позже."
        default: return "Telegram вернул ошибку \(code)."
        }
    }
}

@MainActor final class Telegram: ObservableObject {
    private typealias JSON = [String: Any]
    private struct Entry: Codable {
        let id: UUID
        let account: Int64
        let chat: Int64
        let title: String
        var temporaryID: Int64?
        var serverID: Int64?
        var failure: String?
        var dismissed = false
        var needsReview = true
    }

    @Published private(set) var state = "unconfigured"
    @Published private(set) var issue = ""
    @Published private(set) var qrLink: URL?
    private var client: Int32?
    private var replies: [String: (CheckedContinuation<JSON, Error>, Task<Void, Never>)] = [:]
    private var entries: [Entry] = []
    private var journalURL: URL?
    private var journalIssue = false
    private var configured = false
    private var sendRequests: [String: UUID] = [:]

    init() {
        do {
            let url = try PrivateFiles.directory("Telegram").appendingPathComponent("outbox.json")
            journalURL = url
            if FileManager.default.fileExists(atPath: url.path) {
                entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
            }
        } catch {
            journalIssue = true
        }
    }

    func start() {
        guard client == nil else {
            if state == "authorizationStateWaitTdlibParameters", !configured {
                Task { await setParameters() }
            }
            return
        }
        guard let apiID = Int32(Vault.get("telegram.id")), apiID > 0, !Vault.get("telegram.hash").isEmpty else { return }
        issue = ""
        state = "starting"
        _ = td_execute("{\"@type\":\"setLogVerbosityLevel\",\"new_verbosity_level\":0}")
        let id = td_create_client_id()
        client = id
        td_send(id, "{\"@type\":\"getOption\",\"name\":\"version\"}")
        DispatchQueue(label: "app.ladno.tdlib.receive", qos: .utility).async { [weak self] in
            while self != nil {
                guard let pointer = td_receive(2) else { continue }
                let bytes = Data(String(cString: pointer).utf8)
                DispatchQueue.main.async { [weak self] in self?.receive(bytes) }
            }
        }
    }

    private func setParameters() async {
        guard !configured else { return }
        configured = true
        do {
            guard let apiID = Int32(Vault.get("telegram.id")), apiID > 0,
                  !Vault.get("telegram.hash").isEmpty else { throw AssistantIssue("Укажи Telegram API ID и API Hash.") }
            let directory = try PrivateFiles.directory("Telegram")
            var key = Vault.get("telegram.db")
            if key.isEmpty {
                var bytes = [UInt8](repeating: 0, count: 32)
                guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
                    throw AssistantIssue("Не удалось создать ключ базы Telegram.")
                }
                key = Data(bytes).base64EncodedString()
                try Vault.save("telegram.db", key)
            }
            _ = try await call("setTdlibParameters", [
                "api_id": apiID, "api_hash": Vault.get("telegram.hash"), "database_encryption_key": key,
                "database_directory": directory.appendingPathComponent("DB").path, "use_message_database": true,
                "use_chat_info_database": true, "use_file_database": true, "use_secret_chats": false,
                "files_directory": directory.appendingPathComponent("Files").path, "system_language_code": "ru",
                "device_model": "iPhone", "system_version": ProcessInfo.processInfo.operatingSystemVersionString,
                "application_version": "1.0"
            ])
        } catch {
            configured = false
            issue = error.localizedDescription
        }
    }

    func authenticate(_ input: String) async {
        issue = ""
        do {
            switch state {
            case "authorizationStateWaitPhoneNumber": _ = try await call("setAuthenticationPhoneNumber", ["phone_number": input])
            case "authorizationStateWaitCode": _ = try await call("checkAuthenticationCode", ["code": input])
            case "authorizationStateWaitPassword": _ = try await call("checkAuthenticationPassword", ["password": input])
            case "authorizationStateWaitEmailAddress": _ = try await call("setAuthenticationEmailAddress", ["email_address": input])
            case "authorizationStateWaitEmailCode":
                _ = try await call("checkAuthenticationEmailCode", ["code": ["@type": "emailAddressAuthenticationCode", "code": input]])
            default: issue = "Этот этап входа нужно завершить в официальном приложении Telegram."
            }
        } catch { issue = error.localizedDescription }
    }

    private func call(_ type: String, _ arguments: JSON = [:], timeout: Double = 18, allowCancellation: Bool = true, draftID: UUID? = nil) async throws -> JSON {
        guard let client else { throw AssistantIssue("Подключи Telegram через меню «Подключения».") }
        if allowCancellation { try Task.checkCancellation() }
        let extra = UUID().uuidString
        if let draftID { sendRequests[extra] = draftID }
        var request = arguments
        request["@type"] = type
        request["@extra"] = extra
        let data = try JSONSerialization.data(withJSONObject: request)
        let query = String(decoding: data, as: UTF8.self)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let watchdog = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(timeout)) } catch { return }
                    self?.finish(extra, .failure(AssistantIssue("Telegram не ответил. Проверь сеть и повтори проверку.")))
                }
                replies[extra] = (continuation, watchdog)
                td_send(client, query)
            }
        } onCancel: {
            if allowCancellation {
                Task { @MainActor in self.finish(extra, .failure(CancellationError())) }
            }
        }
    }

    private func finish(_ extra: String, _ result: Result<JSON, Error>) {
        guard let (continuation, timeout) = replies.removeValue(forKey: extra) else { return }
        timeout.cancel()
        continuation.resume(with: result)
    }

    private func receive(_ data: Data) {
        guard let packet = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return }
        if let extra = packet["@extra"] as? String {
            if let id = sendRequests.removeValue(forKey: extra) { recordSendResponse(packet, for: id) }
            if packet["@type"] as? String == "error" {
                finish(extra, .failure(TDError(code: packet["code"] as? Int ?? 0)))
            } else {
                finish(extra, .success(packet))
            }
            return
        }
        switch packet["@type"] as? String {
        case "updateAuthorizationState":
            guard let value = packet["authorization_state"] as? JSON, let state = value["@type"] as? String else { return }
            self.state = state
            qrLink = (value["link"] as? String).flatMap(URL.init(string:))
            if state == "authorizationStateWaitTdlibParameters" { Task { await setParameters() } }
        case "updateMessageSendSucceeded", "updateMessageSendFailed":
            settle(packet)
        default: break
        }
    }

    private func ready() throws {
        guard state == "authorizationStateReady" else { throw AssistantIssue("Открой «Подключения» и заверши вход в Telegram.") }
    }

    private func chat(_ id: Int64) async throws -> JSON {
        try await call("getChat", ["chat_id": id])
    }

    private func identity(_ chat: JSON) async throws -> Recipient {
        let id = (chat["id"] as? Int64) ?? 0
        guard id != 0 else { throw AssistantIssue("Telegram не вернул ID чата.") }
        let name = chat["title"] as? String ?? "Чат"
        let type = chat["type"] as? JSON
        if type?["@type"] as? String == "chatTypePrivate", let userID = type?["user_id"] as? Int64 {
            let user = try await call("getUser", ["user_id": userID])
            let usernames = user["usernames"] as? JSON
            if let handle = (usernames?["active_usernames"] as? [String])?.first {
                return Recipient(id: id, name: name, detail: "@\(handle)")
            }
        }
        return Recipient(id: id, name: name, detail: "ID \(id)")
    }

    private func content(_ message: JSON) -> String {
        guard let content = message["content"] as? JSON else { return "Содержимое недоступно." }
        if let text = (content["text"] as? JSON)?["text"] as? String, !text.isEmpty { return privateText(text) }
        if let caption = (content["caption"] as? JSON)?["text"] as? String, !caption.isEmpty { return privateText(caption) }
        switch content["@type"] as? String {
        case "messagePhoto": return "Фото без подписи."
        case "messageVideo": return "Видео без подписи."
        case "messageVoiceNote": return "Голосовое сообщение."
        case "messageDocument": return "Файл без подписи."
        default: return "Сообщение без доступного текста."
        }
    }

    private func privateText(_ text: String) -> String {
        Commands.sensitiveEntry(text) ? "Сообщение содержит данные входа. Открой его в Telegram." : text
    }

    func unread() async throws -> [InboxItem] {
        try ready()
        var result: [InboxItem] = []
        var seen = Set<Int64>()
        for list in ["chatListMain", "chatListArchive"] {
            let filter = ["@type": list]
            do { _ = try await call("loadChats", ["chat_list": filter, "limit": 50]) }
            catch let error as TDError where error.code == 404 {}
            let data = try await call("getChats", ["chat_list": filter, "limit": 50])
            for id in (data["chat_ids"] as? [Int64]) ?? [] {
                guard id != 777000, seen.insert(id).inserted else { continue }
                let value = try await chat(id)
                let count = value["unread_count"] as? Int ?? 0
                let lastRead = value["last_read_inbox_message_id"] as? Int64 ?? 0
                guard count > 0, let last = value["last_message"] as? JSON else { continue }
                var newest = last
                if last["is_outgoing"] as? Bool == true {
                    let history = try await call("getChatHistory", ["chat_id": id, "from_message_id": 0, "offset": 0, "limit": 30])
                    guard let incoming = (history["messages"] as? [JSON])?.first(where: {
                        $0["is_outgoing"] as? Bool == false && ($0["id"] as? Int64 ?? 0) > lastRead
                    }) else { continue }
                    newest = incoming
                }
                guard let messageID = newest["id"] as? Int64 else { continue }
                let recipient = try await identity(value)
                var author: String?
                if (value["type"] as? JSON)?["@type"] as? String != "chatTypePrivate",
                   let senderID = (newest["sender_id"] as? JSON)?["user_id"] as? Int64,
                   let user = try? await call("getUser", ["user_id": senderID]) {
                    let name = [user["first_name"] as? String, user["last_name"] as? String]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    if !name.isEmpty { author = name }
                }
                result.append(InboxItem(recipient: recipient, messageID: messageID, unread: count,
                                        preview: String(content(newest).prefix(140)), author: author, date: messageDate(newest)))
                if result.count == 8 { return result }
            }
        }
        return result
    }

    private func messageDate(_ message: JSON) -> Date? {
        (message["date"] as? Int).map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    func meetingCandidates() async throws -> [InboxItem] {
        try ready()
        var candidates: [InboxItem] = []
        var seen = Set<String>()
        for query in ["встречаемся", "договорились", "встреча"] {
            let response = try await call("searchMessages", [
                "query": query, "limit": 10, "min_date": Int(Date().addingTimeInterval(-7 * 86_400).timeIntervalSince1970)
            ])
            for message in response["messages"] as? [JSON] ?? [] {
                guard let chatID = message["chat_id"] as? Int64, chatID != 777000, let id = message["id"] as? Int64,
                      seen.insert("\(chatID):\(id)").inserted else { continue }
                let value = try await chat(chatID)
                let source = try await identity(value)
                candidates.append(InboxItem(recipient: source, messageID: id, unread: 0, preview: "",
                                             date: messageDate(message)))
            }
        }
        return candidates.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    private struct BotMedia {
        let id: Int32
        let name: String
        let date: Date
    }

    func latestBotVideo(from recipient: Recipient?) async throws -> (url: URL, name: String, id: Int32) {
        try ready()
        var senderCache: [Int64: Bool] = [:]
        let video = try await recentBotMedia("searchMessagesFilterVideo", from: recipient, cache: &senderCache)
        let document = try await recentBotMedia("searchMessagesFilterDocument", from: recipient, cache: &senderCache)
        guard let best = [video, document].compactMap({ $0 }).max(by: { $0.date < $1.date }) else {
            throw AssistantIssue("В проверенных сообщениях нет видео от бота. Открой сообщение нужного бота и уточни «от этого бота».")
        }
        let file: JSON
        do {
            file = try await call("downloadFile", ["file_id": best.id, "priority": 16, "synchronous": true], timeout: 90)
        } catch is CancellationError {
            _ = try? await call("cancelDownloadFile", ["file_id": best.id, "only_if_pending": false], timeout: 4, allowCancellation: false)
            throw CancellationError()
        }
        guard let local = file["local"] as? JSON, local["is_downloading_completed"] as? Bool == true,
              let path = local["path"] as? String, !path.isEmpty else {
            throw AssistantIssue("Telegram ещё не подтвердил загрузку ролика.")
        }
        return (URL(fileURLWithPath: path), best.name, best.id)
    }

    private func recentBotMedia(_ filterType: String, from recipient: Recipient?, cache: inout [Int64: Bool]) async throws -> BotMedia? {
        var offset = ""
        let filter = ["@type": filterType]
        for _ in 0..<4 {
            let response: JSON
            if let recipient {
                response = try await call("searchChatMessages", [
                    "chat_id": recipient.id, "query": "", "limit": 40,
                    "from_message_id": Int64(offset) ?? 0, "filter": filter
                ])
            } else {
                response = try await call("searchMessages", ["query": "", "limit": 40, "offset": offset, "filter": filter])
            }
            for message in response["messages"] as? [JSON] ?? [] {
                guard message["is_outgoing"] as? Bool == false,
                      let sender = (message["sender_id"] as? JSON)?["user_id"] as? Int64,
                      let content = message["content"] as? JSON, let date = messageDate(message) else { continue }
                let media = content["video"] as? JSON ?? content["document"] as? JSON
                let file = (media?["video"] as? JSON) ?? (media?["document"] as? JSON)
                guard let media, (media["mime_type"] as? String)?.hasPrefix("video/") == true,
                      let id = file?["id"] as? Int32 else { continue }
                let isBot: Bool
                if let cached = cache[sender] { isBot = cached }
                else {
                    let user = try await call("getUser", ["user_id": sender])
                    isBot = (user["type"] as? JSON)?["@type"] as? String == "userTypeBot"
                    cache[sender] = isBot
                }
                if isBot { return BotMedia(id: id, name: media["file_name"] as? String ?? "video.mp4", date: date) }
            }
            let next = recipient != nil
                ? (response["next_from_message_id"] as? Int64).map(String.init) ?? ""
                : response["next_offset"] as? String ?? ""
            guard !next.isEmpty, next != offset, next != "0" else { break }
            offset = next
        }
        return nil
    }

    func read(_ item: InboxItem) async throws -> String {
        try ready()
        return content(try await call("getMessage", ["chat_id": item.recipient.id, "message_id": item.messageID]))
    }

    func recipients(_ query: String) async throws -> [Recipient] {
        try ready()
        let handleQuery = query.hasPrefix("@")
        let term = String(handleQuery ? query.dropFirst() : query[...])
        let arguments: JSON = ["query": term, "limit": 25]
        let contacts = try await call("searchContacts", arguments)
        let search = try await call("searchChats", arguments)
        var chatIDs = search["chat_ids"] as? [Int64] ?? []
        for userID in contacts["user_ids"] as? [Int64] ?? [] {
            let chat = try await call("createPrivateChat", ["user_id": userID, "force": false])
            if let id = chat["id"] as? Int64 { chatIDs.append(id) }
        }
        if handleQuery {
            let chat = try await call("searchPublicChat", ["username": term])
            if let id = chat["id"] as? Int64 { chatIDs.append(id) }
        }
        var people: [Recipient] = []
        var seen = Set<Int64>()
        for id in chatIDs where seen.insert(id).inserted {
            let value = try await chat(id)
            guard (value["type"] as? JSON)?["@type"] as? String == "chatTypePrivate" else { continue }
            let recipient = try await identity(value)
            if handleQuery {
                guard recipient.detail.caseInsensitiveCompare("@\(term)") == .orderedSame else { continue }
            }
            people.append(recipient)
        }
        return people
    }

    private func account() async throws -> Int64 {
        try ready()
        let me = try await call("getMe")
        guard let id = me["id"] as? Int64 else { throw AssistantIssue("Telegram не вернул ID аккаунта.") }
        return id
    }

    func savedMessages() async throws -> Recipient {
        let me = try await account()
        let value = try await call("createPrivateChat", ["user_id": me, "force": false])
        guard let id = value["id"] as? Int64 else { throw AssistantIssue("Telegram не открыл Избранное.") }
        return Recipient(id: id, name: "Избранное")
    }

    private func write(_ entry: Entry) throws {
        guard let journalURL, !journalIssue else { throw AssistantIssue("Журнал отправок недоступен.") }
        var updated = entries
        if let index = updated.firstIndex(where: { $0.id == entry.id }) { updated[index] = entry }
        else { updated.append(entry) }
        try JSONEncoder().encode(updated).write(to: journalURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        entries = updated
    }

    private func settle(_ update: JSON) {
        guard let message = update["message"] as? JSON, let id = message["id"] as? Int64,
              let previous = update["old_message_id"] as? Int64, let chat = message["chat_id"] as? Int64 else { return }
        guard var entry = entries.last(where: { $0.chat == chat && $0.temporaryID == previous && $0.serverID == nil }) else {
            // Receive-order can place the update just before the send continuation runs.
            earlyUpdates["\(chat):\(previous)"] = update
            if earlyUpdates.count > 100 { earlyUpdates.removeValue(forKey: earlyUpdates.keys.first!) }
            return
        }
        if update["@type"] as? String == "updateMessageSendSucceeded" {
            entry.serverID = id
        } else {
            let code = (update["error"] as? JSON)?["code"] as? Int ?? 0
            entry.failure = TDError(code: code).localizedDescription
        }
        do { try write(entry) } catch { issue = "Не удалось сохранить подтверждение Telegram." }
    }

    private var earlyUpdates: [String: JSON] = [:]

    func checkDelivery() async throws -> (Draft, Delivery)? {
        let me = try await account()
        guard var entry = entries.last(where: { $0.account == me && $0.needsReview && !$0.dismissed }) else { return nil }
        let state = try await reconcile(entry)
        if state != .pending {
            entry = entries.first(where: { $0.id == entry.id }) ?? entry
            entry.needsReview = false
            try write(entry)
        }
        return (Draft(id: entry.id, recipient: Recipient(id: entry.chat, name: entry.title)), state)
    }

    private func pendingDraft() async throws -> Draft? {
        let me = try await account()
        return entries.last(where: { $0.account == me && $0.serverID == nil && $0.failure == nil && !$0.dismissed }).map {
            Draft(id: $0.id, recipient: Recipient(id: $0.chat, name: $0.title))
        }
    }

    func dismissPending() async throws {
        guard let draft = try await pendingDraft(), var entry = entries.first(where: { $0.id == draft.id }) else { return }
        entry.dismissed = true
        try write(entry)
    }

    func deliver(_ draft: Draft) async throws -> Delivery {
        let me = try await account()
        if let existing = entries.first(where: { $0.id == draft.id }) {
            guard existing.account == me else { throw AssistantIssue("Для проверки нужен исходный аккаунт Telegram.") }
            return try await reconcile(existing)
        }
        guard !entries.contains(where: { $0.account == me && $0.serverID == nil && $0.failure == nil && !$0.dismissed }) else {
            throw AssistantIssue("По предыдущей отправке ещё нет ответа. Скажи «Проверь отправку».")
        }
        try Task.checkCancellation()
        let payload: JSON
        if let file = draft.file {
            guard FileManager.default.fileExists(atPath: file.path) else { return .failed("Файл отсутствует на устройстве.") }
            payload = ["@type": "inputMessageDocument", "document": [
                "@type": "inputDocument", "document": ["@type": "inputFileLocal", "path": file.path]
            ]]
        } else if let body = draft.body, !body.isEmpty {
            payload = ["@type": "inputMessageText", "text": ["@type": "formattedText", "text": body]]
        } else {
            return .failed("Черновик пуст.")
        }
        let entry = Entry(id: draft.id, account: me, chat: draft.recipient.id, title: draft.recipient.name)
        try write(entry)
        var arguments: JSON = ["chat_id": draft.recipient.id, "input_message_content": payload]
        if let messageID = draft.replyID {
            arguments["reply_to"] = ["@type": "inputMessageReplyToMessage", "message_id": messageID]
        }
        _ = try? await call("sendMessage", arguments, timeout: 8, allowCancellation: false, draftID: draft.id)
        for _ in 0..<12 {
            if var current = entries.first(where: { $0.id == entry.id }) {
                if let id = current.serverID {
                    current.needsReview = false
                    try? write(current)
                    return .confirmed(id)
                }
                if let failure = current.failure {
                    current.needsReview = false
                    try? write(current)
                    return .failed(failure)
                }
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        return .pending
    }

    private func recordSendResponse(_ message: JSON, for draftID: UUID) {
        guard var entry = entries.first(where: { $0.id == draftID }) else { return }
        if message["@type"] as? String == "error" {
            guard let code = message["code"] as? Int, [400, 401, 403, 404, 429].contains(code) else { return }
            entry.failure = TDError(code: code).localizedDescription
        } else if let id = message["id"] as? Int64 {
            let sending = message["sending_state"] as? JSON
            if sending == nil { entry.serverID = id }
            else { entry.temporaryID = id }
        }
        do {
            try write(entry)
            if let id = entry.temporaryID, let update = earlyUpdates.removeValue(forKey: "\(entry.chat):\(id)") { settle(update) }
        } catch { issue = "Не удалось сохранить состояние отправки Telegram." }
    }

    private func reconcile(_ saved: Entry) async throws -> Delivery {
        if let id = saved.serverID { return .confirmed(id) }
        if let reason = saved.failure { return .failed(reason) }
        guard let temporary = saved.temporaryID else { return .pending }
        do {
            let message = try await call("getMessage", ["chat_id": saved.chat, "message_id": temporary], timeout: 6)
            guard var latest = entries.first(where: { $0.id == saved.id }) else { return .pending }
            if let id = latest.serverID { return .confirmed(id) }
            if let reason = latest.failure { return .failed(reason) }
            if let sending = message["sending_state"] as? JSON {
                if sending["@type"] as? String == "messageSendingStateFailed" {
                    let code = (sending["error"] as? JSON)?["code"] as? Int ?? 0
                    let reason = TDError(code: code).localizedDescription
                    latest.failure = reason
                    try write(latest)
                    return .failed(reason)
                }
            } else if let id = message["id"] as? Int64, id != temporary, message["is_outgoing"] as? Bool == true {
                latest.serverID = id
                try write(latest)
                return .confirmed(id)
            }
        } catch {
            try Task.checkCancellation()
        }
        guard let latest = entries.first(where: { $0.id == saved.id }) else { return .pending }
        if let id = latest.serverID { return .confirmed(id) }
        if let reason = latest.failure { return .failed(reason) }
        return .pending
    }
}
