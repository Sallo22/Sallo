import Foundation

public struct PizzaRequest: Codable, Equatable, Sendable {
    public enum Priority: String, Codable, Sendable { case balanced, cheaper, faster }
    public var address: String
    public var courierNote: String?
    public var maximumTotal: Int?
    public var maximumMinutes: Int?
    public var sizeCM: Int?
    public var dough: String?
    public var name: String?
    public var priority: Priority = .balanced

    public init(address: String) { self.address = address }
}

public struct PizzaSearch: Codable, Equatable, Sendable {
    public let address: String
    public let maximumTotal: Int?
    public let maximumMinutes: Int?
    public let sizeCM: Int?
    public let dough: String?
    public let name: String?

    public init(_ request: PizzaRequest) {
        address = request.address
        maximumTotal = request.maximumTotal
        maximumMinutes = request.maximumMinutes
        sizeCM = request.sizeCM
        dough = request.dough
        name = request.name
    }
}

public struct PizzaOffer: Codable, Equatable, Sendable {
    public let id: String
    public let restaurant: String
    public let name: String
    public let sizeCM: Int
    public let dough: String
    public let food: Int
    public let delivery: Int
    public let fees: Int
    public let total: Int
    public let currency: String
    public let minimumMinutes: Int
    public let maximumMinutes: Int
    public let expires: Date
    public let review: Review?
    public let source: URL?

    public struct Review: Codable, Equatable, Sendable {
        public let rating: Double
        public let excerpt: String
        public let date: Date
        public let source: URL

        public init(rating: Double, excerpt: String, date: Date, source: URL) {
            self.rating = rating; self.excerpt = excerpt; self.date = date; self.source = source
        }
    }

    public init(id: String, restaurant: String, name: String, sizeCM: Int, dough: String, food: Int,
                delivery: Int, fees: Int, total: Int, minimumMinutes: Int, maximumMinutes: Int,
                expires: Date, currency: String = "RUB", review: Review? = nil, source: URL? = nil) {
        self.id = id; self.restaurant = restaurant; self.name = name; self.sizeCM = sizeCM
        self.dough = dough; self.food = food; self.delivery = delivery; self.fees = fees; self.total = total
        self.minimumMinutes = minimumMinutes; self.maximumMinutes = maximumMinutes
        self.expires = expires; self.currency = currency; self.review = review; self.source = source
    }

    public var amount: String { Self.rubles(total) }
    public var estimate: String { "\(minimumMinutes)–\(maximumMinutes) мин" }
    public static func rubles(_ minor: Int) -> String {
        let whole = minor / 100
        let remainder = minor % 100
        return remainder == 0 ? "\(whole) ₽" : "\(whole),\(String(format: "%02d", remainder)) ₽"
    }

    func valid(at now: Date) -> Bool {
        [food, delivery, fees, total].allSatisfy { (0...10_000_000).contains($0) } &&
            total == food + delivery + fees && total > 0 && currency == "RUB" &&
            sizeCM > 0 && minimumMinutes > 0 && maximumMinutes >= minimumMinutes &&
            expires > now && !id.isEmpty && !name.isEmpty && !restaurant.isEmpty
    }

    public func freshReview(at now: Date = Date()) -> Review? {
        guard let review, (1...5).contains(review.rating), review.date <= now,
              now.timeIntervalSince(review.date) <= 30 * 86_400,
              review.source.scheme == "https", review.source.host != nil, review.source.user == nil else { return nil }
        return review
    }
}

public struct PizzaCart: Codable, Equatable, Sendable {
    public let id: String
    public let version: String
    public let address: String
    public let offer: PizzaOffer
    public init(id: String, version: String, address: String, offer: PizzaOffer) {
        self.id = id; self.version = version; self.address = address; self.offer = offer
    }

    func sameContents(as other: PizzaCart) -> Bool {
        id == other.id && version == other.version && address == other.address &&
            offer.id == other.offer.id && offer.restaurant == other.offer.restaurant &&
            offer.name == other.offer.name && offer.sizeCM == other.offer.sizeCM && offer.dough == other.offer.dough &&
            offer.total == other.offer.total && offer.food == other.offer.food && offer.delivery == other.offer.delivery &&
            offer.fees == other.offer.fees && offer.currency == other.offer.currency &&
            offer.minimumMinutes == other.offer.minimumMinutes && offer.maximumMinutes == other.offer.maximumMinutes
    }
}

public struct PizzaReviewCard: Identifiable, Sendable {
    public let id = UUID()
    public let cart: PizzaCart
    public let isTest: Bool
}

public struct DeliveryAuthorization: Codable, Sendable {
    public enum Step: String, Codable, Sendable { case signIn, registration }
    public let step: Step
    public let site: URL
    public let fields: [String]
    public init(step: Step, site: URL, fields: [String]) {
        self.step = step; self.site = site; self.fields = fields
    }
}

public struct DeliveryAuthorizationCard: Identifiable, Sendable {
    public let id = UUID()
    public let authorization: DeliveryAuthorization
    public let prefilled: [String]
}

public struct PaymentCard: Identifiable, Sendable {
    public let id = UUID()
    public let url: URL?
    public let testID: UUID?
}

public struct OrderReceipt: Codable, Equatable, Sendable {
    public let id: String
    public let status: String
    public let promisedTime: String?
    public let url: URL?
    public init(id: String, status: String, promisedTime: String?, url: URL? = nil) {
        self.id = id; self.status = status; self.promisedTime = promisedTime; self.url = url
    }
}

public enum CheckoutResult: Sendable {
    case changed(PizzaCart)
    case authorization(DeliveryAuthorization)
    case payment(URL)
    case testPayment
    case pending
}

public enum OrderLookup: Sendable {
    case pending, payment(URL), testPayment, cancelled, confirmed(OrderReceipt)
}

@MainActor public protocol PizzaService: AnyObject {
    var identity: String { get }
    var testMode: Bool { get }
    func offers(_ search: PizzaSearch) async throws -> [PizzaOffer]
    func cart(offer: PizzaOffer, address: String, courierNote: String?) async throws -> PizzaCart
    func refresh(cart: PizzaCart) async throws -> PizzaCart
    func checkout(cart: PizzaCart, idempotencyKey: UUID) async throws -> CheckoutResult
    func authorize(_ step: DeliveryAuthorization, fields: [String: String]) async throws -> URL
    func order(idempotencyKey: UUID) async throws -> OrderLookup
    func authorizeTestPayment(idempotencyKey: UUID) async throws
}

public struct Meeting: Identifiable, Sendable {
    public let id = UUID()
    public let title: String
    public let start: Date
    public let end: Date
    public let source: String
    public init(title: String, start: Date, end: Date, source: String) {
        self.title = title; self.start = start; self.end = end; self.source = source
    }
}

@MainActor public protocol PersonalTaskTools: AnyObject {
    func meetingCandidates() async throws -> [InboxItem]
    func addMeeting(_ meeting: Meeting) async throws -> String
    func saveBotVideo(project: String, from chat: Recipient?) async throws -> URL
    func projectFiles(_ project: String) throws -> [URL]
    func openWorkshops(_ query: String, near: Point) async throws -> [Place]
}
