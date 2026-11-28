import Foundation

enum MeetingParser {
    static func events(in text: String, received: Date?, source: String, now: Date = Date(),
                       calendar: Calendar = .current) -> [Meeting] {
        let command = Commands.normalized(text)
        let anchor = received ?? now
        let numeric = #"\b([0-3]?[0-9])[./]([01]?[0-9])(?:[./](20[0-9]{2}))?\s*(?:в\s*)?([0-2]?[0-9]):([0-5][0-9])\b"#
        let candidates: [Date]
        let absolute = all(numeric, in: command)
        if !absolute.isEmpty {
            candidates = absolute.compactMap { match in
                guard let day = Int(match[0]), let month = Int(match[1]),
                      let hour = Int(match[3]), let minute = Int(match[4]), hour <= 23 else { return nil }
                let year = Int(match[2]) ?? calendar.component(.year, from: anchor)
                let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
                guard let date = calendar.date(from: parts), calendar.component(.day, from: date) == day,
                      calendar.component(.month, from: date) == month else { return nil }
                return date
            }
        } else if let received, let day = relativeDay(command, anchor: received, calendar: calendar) {
            candidates = all(#"\b([0-2]?[0-9]):([0-5][0-9])\b"#, in: command).compactMap { time in
                guard let hour = Int(time[0]), let minute = Int(time[1]), hour <= 23 else { return nil }
                return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
            }
        } else { candidates = [] }
        return Set(candidates).filter { $0 >= now }.sorted().map { date in
            Meeting(title: "Встреча · \(source)", start: date, end: date.addingTimeInterval(3600), source: source)
        }
    }

    private static func relativeDay(_ command: String, anchor: Date, calendar: Calendar) -> Date? {
        let words = all(#"\b(послезавтра|завтра|сегодня)\b"#, in: command).map { $0[0] }
        let unique = Set(words)
        if unique.count == 1, let word = unique.first {
            let offset = ["сегодня": 0, "завтра": 1, "послезавтра": 2][word]!
            return calendar.date(byAdding: .day, value: offset, to: anchor)
        }
        return nil
    }

    private static func all(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
            }
        }
    }
}
