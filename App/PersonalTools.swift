import Foundation
import EventKit
import CoreLocation
import AssistantCore

@MainActor final class PersonalTools: PersonalTaskTools {
    private let telegram: Telegram
    private let eventStore = EKEventStore()

    init(telegram: Telegram) { self.telegram = telegram }

    func meetingCandidates() async throws -> [InboxItem] { try await telegram.meetingCandidates() }

    func addMeeting(_ meeting: Meeting) async throws -> String {
        guard meeting.start >= Date() else { throw AssistantIssue("Время встречи уже прошло.") }
        let authorized: Bool
        do { authorized = try await eventStore.requestWriteOnlyAccessToEvents() }
        catch { throw AssistantIssue("Разреши добавление событий в календарь в настройках iOS.") }
        guard authorized, let calendar = eventStore.defaultCalendarForNewEvents else {
            throw AssistantIssue("Для записи встречи нужен доступ к календарю.")
        }
        try Task.checkCancellation()
        let event = EKEvent(eventStore: eventStore)
        event.calendar = calendar
        event.title = meeting.title
        event.startDate = meeting.start
        event.endDate = meeting.end
        do { try eventStore.save(event, span: .thisEvent, commit: true) }
        catch { throw AssistantIssue("Календарь не сохранил событие.") }
        return event.title
    }

    func saveBotVideo(project: String, from chat: Recipient?) async throws -> URL {
        let video = try await telegram.latestBotVideo(from: chat)
        try Task.checkCancellation()
        let root = try PrivateFiles.directory("Projects")
        let folder = root.appendingPathComponent(project, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let component = String(URL(fileURLWithPath: video.name).lastPathComponent.prefix(120))
        let name = ["", ".", "..", "/"].contains(component) ? "video.mp4" : component
        let target = folder.appendingPathComponent("\(video.id)-\(name)")
        if !FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.copyItem(at: video.url, to: target)
        }
        return target
    }

    func projectFiles(_ project: String) throws -> [URL] {
        let folder = try PrivateFiles.directory("Projects").appendingPathComponent(project, isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                                options: [.skipsHiddenFiles])
        return files.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    func openWorkshops(_ query: String, near: Point) async throws -> [Place] {
        struct Response: Decodable {
            struct Result: Decodable {
                struct Name: Decodable { let text: String }
                struct Coordinates: Decodable { let latitude: Double; let longitude: Double }
                struct Hours: Decodable { let openNow: Bool? }
                let displayName: Name?
                let formattedAddress: String?
                let location: Coordinates?
                let currentOpeningHours: Hours?
                let googleMapsUri: URL?
            }
            let places: [Result]?
        }
        let key = Vault.get("google.places.key")
        guard !key.isEmpty else {
            throw AssistantIssue("Чтобы проверить, открыта ли мастерская сейчас, добавь ключ Google Places в меню «Подключения».")
        }
        var request = URLRequest(url: URL(string: "https://places.googleapis.com/v1/places:searchText")!, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue("places.displayName,places.formattedAddress,places.location,places.currentOpeningHours.openNow,places.googleMapsUri", forHTTPHeaderField: "X-Goog-FieldMask")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "textQuery": query, "languageCode": "ru",
            "locationBias": ["circle": ["center": ["latitude": near.latitude, "longitude": near.longitude], "radius": 15_000]]
        ])
        let data = try await HTTP.data(request, service: "Google Places")
        let items = try JSONDecoder().decode(Response.self, from: data).places ?? []
        let start = CLLocation(latitude: near.latitude, longitude: near.longitude)
        return Array(items.compactMap { result -> (Place, Double)? in
            guard result.currentOpeningHours?.openNow == true, let name = result.displayName?.text,
                  let address = result.formattedAddress, let position = result.location else { return nil }
            let distance = start.distance(from: CLLocation(latitude: position.latitude, longitude: position.longitude))
            guard distance <= 15_000 else { return nil }
            return (Place(name: name, address: address, point: Point(position.latitude, position.longitude), website: result.googleMapsUri), distance)
        }.sorted { $0.1 < $1.1 }.prefix(5).map { $0.0 })
    }
}
