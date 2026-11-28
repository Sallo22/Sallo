import Foundation

public struct Point: Codable, Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public init(_ latitude: Double, _ longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct Place: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let name: String
    public let address: String
    public let point: Point
    public let website: URL?
    public init(name: String, address: String, point: Point, website: URL? = nil) {
        self.name = name
        self.address = address
        self.point = point
        self.website = website
    }
}

public struct WalkingRoute: Sendable {
    public let start: Point
    public let destination: Place
    public let seconds: Double
    public let meters: Double
    public let path: [Point]
    public init(start: Point, destination: Place, seconds: Double, meters: Double, path: [Point]) {
        self.start = start
        self.destination = destination
        self.seconds = seconds
        self.meters = meters
        self.path = path
    }
}

public struct Source: Identifiable, Sendable {
    public let id = UUID()
    public let title: String
    public let url: URL
    public let summary: String
    public init(title: String, url: URL, summary: String) {
        self.title = title
        self.url = url
        self.summary = summary
    }
}

public struct Recipient: Equatable, Sendable {
    public let id: Int64
    public let name: String
    public let detail: String
    public init(id: Int64, name: String, detail: String = "") {
        self.id = id
        self.name = name
        self.detail = detail
    }
    public var label: String { detail.isEmpty ? name : "\(name) · \(detail)" }
}

public struct InboxItem: Sendable {
    public let recipient: Recipient
    public let messageID: Int64
    public let unread: Int
    public let preview: String
    public let author: String?
    public let date: Date?
    public init(recipient: Recipient, messageID: Int64, unread: Int, preview: String, author: String? = nil, date: Date? = nil) {
        self.recipient = recipient
        self.messageID = messageID
        self.unread = unread
        self.preview = preview
        self.author = author
        self.date = date
    }
}

public struct Draft: Identifiable, Sendable {
    public let id: UUID
    public let recipient: Recipient
    public let body: String?
    public let file: URL?
    public let replyID: Int64?
    public init(id: UUID = UUID(), recipient: Recipient, body: String? = nil, file: URL? = nil, replyID: Int64? = nil) {
        self.id = id
        self.recipient = recipient
        self.body = body
        self.file = file
        self.replyID = replyID
    }
    public var preview: String { body ?? file?.lastPathComponent ?? "" }
}

public enum Delivery: Equatable, Sendable {
    case confirmed(Int64)
    case pending
    case failed(String)
}

public enum AssetStatus: Sendable {
    case ready(URL)
    case processing(String)
    case manual(URL)
}

public struct AssistantIssue: LocalizedError, Sendable {
    public let errorDescription: String?
    public init(_ text: String) { errorDescription = text }
}

public enum LocationIssue: Error { case unavailable }
public enum DownloadIssue: Error { case needsBrowser(URL) }

@MainActor public protocol AssistantTools: AnyObject {
    func currentLocation() async throws -> Point
    func places(_ query: String, near: Point?) async throws -> [Place]
    func walk(from: Point, to: Place) async throws -> WalkingRoute
    func search(_ query: String) async throws -> [Source]
    func unread() async throws -> [InboxItem]
    func read(_ item: InboxItem) async throws -> String
    func recipients(_ query: String) async throws -> [Recipient]
    func savedMessages() async throws -> Recipient
    func deliver(_ draft: Draft) async throws -> Delivery
    func checkDelivery() async throws -> (Draft, Delivery)?
    func asset(_ query: String?) async throws -> AssetStatus
    func download(_ url: URL, useSiteSession: Bool) async throws -> URL
}

public enum Action: String, Codable, Sendable {
    case places, web, walk, unread, read, reply, download, downloadAndSend, sendFile, browser, status, calendar, pizzaOrder, unknown
}

public struct Intent: Codable, Equatable, Sendable {
    public let action: Action
    public let query: String?
    public let index: Int?
    public let body: String?
    public init(_ action: Action, query: String? = nil, index: Int? = nil, body: String? = nil) {
        self.action = action
        self.query = query
        self.index = index
        self.body = body
    }
}

public struct ConversationContext: Sendable {
    public let placeCount: Int
    public let inboxCount: Int
    public let hasRecipient: Bool
    public let hasFile: Bool
    public let recentActions: [Action]
}

@MainActor public protocol IntentModel: AnyObject {
    func parse(_ text: String, context: ConversationContext) async throws -> Intent?
}

public enum Card: Sendable {
    case places([Place])
    case sources([Source])
    case route(WalkingRoute)
    case inbox([InboxItem])
    case choices([String])
    case draft(Draft)
    case file(URL)
    case browser(URL)
    case delivery(UUID, Int64, Int64)
    case pizza(PizzaReviewCard)
    case deliveryAuthorization(DeliveryAuthorizationCard)
    case deliveryWebsite(URL)
    case pizzaPayment(PaymentCard)
    case pizzaReceipt(OrderReceipt)
    case meeting(Meeting)
    case project([URL])
}
