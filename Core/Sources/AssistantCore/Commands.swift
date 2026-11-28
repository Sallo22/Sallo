import Foundation

public enum Commands {
    public static func captures(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }

    public static func normalized(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }

    public static func ordinal(_ text: String) -> Int? {
        guard let word = captures(#"(?:^|\s)([1-9][0-9]?|перв\p{L}*|втор\p{L}*|трет\p{L}*|четв[её]рт\p{L}*|пят\p{L}*)(?=$|[\s.,!?])"#, in: text)?.first else { return nil }
        if let index = Int(word) { return index }
        if word.hasPrefix("перв") { return 1 }
        if word.hasPrefix("втор") { return 2 }
        if word.hasPrefix("трет") { return 3 }
        if word.hasPrefix("четв") { return 4 }
        return 5
    }

    public static func httpsURL(_ text: String) -> URL? {
        guard let value = captures(#"(https://[^\s<>"]+)"#, in: text)?.first,
              let url = URL(string: value.trimmingCharacters(in: CharacterSet(charactersIn: ".,)]»"))),
              url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else { return nil }
        return url
    }

    public static func sensitiveEntry(_ text: String) -> Bool {
        let lower = normalized(text)
        let pattern = #"^[0-9\s-]{4,12}$|(?:пароль|password|passcode|otp|код(?: подтверждения| входа)?)\s*[:=]|(?:мой пароль|мой код|код входа|код подтверждения|секретный ключ)\s+\S|\bкод(?: из смс)?\s+[0-9]{4,8}\b|(?<![0-9])(?:[0-9][ -]?){12,18}[0-9](?![0-9])|\b(?:cvv2?|cvc2?|pin|пин(?:-код)?|код карты)\s*(?:[:=—-]\s*)?[0-9]{3,8}\b|(?:срок действия карты|действует до)\s*[:=]?\s*(?:0[1-9]|1[0-2])[/.-](?:20)?[0-9]{2}\b"#
        return lower.range(of: pattern, options: .regularExpression) != nil
    }

    public static func isConfirmation(_ text: String) -> Bool {
        ["да", "да отправляй", "да, отправляй", "отправляй", "подтверждаю"].contains(normalized(text))
    }

    public static func local(_ text: String) -> Intent? {
        let command = normalized(text)
        let index = ordinal(command)
        let lastURL = httpsURL(text)?.absoluteString
        let downloadTopic = captures(#"(?:ролик|файл)\s+[«"]([^»"]+)[»"]"#, in: text)?.first
        let url = lastURL
        let hasFileAction = command.contains("скачай") || command.contains("забери") || command.contains("скачать")
        if hasFileAction {
            return Intent(command.contains("избранн") ? .downloadAndSend : .download, query: url ?? downloadTopic)
        }
        if command.contains("статус") && (command.contains("ролик") || command.contains("файл")) { return Intent(.status) }
        if command.hasPrefix("открой"), let url { return Intent(.browser, query: url) }
        if command.contains("избранн"), command.contains("пришли") || command.contains("отправь") {
            return Intent(.sendFile)
        }
        if command.contains("маршрут") || command.contains("дойти") || command.contains("пешком") {
            let query = captures(#"\bдо\s+(.+?)(?:\s+пешком)?[?!\.]?$"#, in: text)?.first
            let bareOrdinal: Int?
            if let query {
                let words = normalized(query).split(separator: " ")
                bareOrdinal = words.count == 1 ? ordinal(normalized(query)) : nil
            } else {
                bareOrdinal = index
            }
            return Intent(.walk, query: bareOrdinal == nil ? query : nil, index: bareOrdinal)
        }
        if command.contains("непрочитан") || command.contains("кто написал") ||
            command.contains("что мне написали") || command.contains("что написали") ||
            command.contains("что в telegram") || command.contains("что в телеграм") { return Intent(.unread) }
        if command.hasPrefix("прочитай") || command.hasPrefix("покажи сообщение") {
            let query = captures(#"^(?:прочитай|покажи сообщение)\s+(?:сообщение\s+)?(?:от\s+)?(.+?)[?!]?$"#, in: text)?.first
            return Intent(.read, query: index == nil ? query : nil, index: index)
        }
        if let parts = captures(#"^(?:ответь|напиши)\s+([^:\n,]+?)(?:\s+текстом)?(?:\s*[:,]\s*([\s\S]+))?$"#, in: text) {
            return Intent(.reply, query: parts[0], body: parts[1].isEmpty ? nil : parts[1])
        }
        if command.hasPrefix("найди") || command.hasPrefix("поищи") {
            let nearby = command.contains("рядом") || command.contains("поблизости")
            let place = nearby || command.contains("мастерск") || command.contains("где починить")
            if place && command.contains("самокат") { return Intent(.places, query: "Ремонт самокатов") }
            let query = captures(#"^(?:найди|поищи)\s+(.+)$"#, in: text)?.first ?? text
            return Intent(place ? .places : .web, query: query)
        }
        return nil
    }
}
