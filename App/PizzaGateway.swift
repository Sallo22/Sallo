import Foundation
import AssistantCore

@MainActor final class PizzaGateway: PizzaService {
    private struct Payload: Decodable {
        let state: String
        let cart: PizzaCart?
        let authorization: DeliveryAuthorization?
        let url: URL?
        let receipt: OrderReceipt?
    }

    private struct Recheck: Encodable {
        let cartID: String
        let version: String
        let expectedTotal: Int
        let currency: String
        let idempotencyKey: UUID?
        init(_ cart: PizzaCart, key: UUID? = nil) {
            cartID = cart.id
            version = cart.version
            expectedTotal = cart.offer.total
            currency = cart.offer.currency
            idempotencyKey = key
        }
    }

    private let sandbox = PizzaSandbox(load: { Vault.readData("pizza.sandbox.orders") },
                                      save: { try Vault.writeData("pizza.sandbox.orders", $0) })

    private var base: URL? { URL(string: Vault.get("pizza.gateway")).flatMap { $0.safeHTTPS ? $0 : nil } }
    private var mode: String { Vault.get("pizza.mode") }

    var testMode: Bool { mode == "test" }
    var identity: String {
        if testMode { return sandbox.identity }
        guard mode == "partner" else { return "" }
        return base?.absoluteString ?? ""
    }

    func offers(address: String) async throws -> [PizzaOffer] {
        if testMode { return try await sandbox.offers(address: address) }
        return try await post("offers", body: ["address": address])
    }

    func cart(offer: PizzaOffer, address: String, courierNote: String?) async throws -> PizzaCart {
        if testMode { return try await sandbox.cart(offer: offer, address: address, courierNote: courierNote) }
        var body = ["offerId": offer.id, "address": address]
        body["courierNote"] = courierNote
        return try await post("cart", body: body)
    }

    func refresh(cart: PizzaCart) async throws -> PizzaCart {
        if testMode {
            sandbox.changePrice = Vault.get("pizza.test.price") == "yes"
            return try await sandbox.refresh(cart: cart)
        }
        return try await post("refresh", body: Recheck(cart))
    }

    func checkout(cart: PizzaCart, idempotencyKey: UUID) async throws -> CheckoutResult {
        if testMode { return try await sandbox.checkout(cart: cart, idempotencyKey: idempotencyKey) }
        let response: Payload = try await post("checkout", body: Recheck(cart, key: idempotencyKey))
        switch response.state {
        case "changed":
            if let cart = response.cart { return .changed(cart) }
        case "authorization":
            if let authorization = response.authorization, let base, authorization.site.sameOrigin(as: base),
               authorization.fields.count <= 12, authorization.fields.allSatisfy({ !$0.isEmpty && $0.count <= 80 }) {
                return .authorization(authorization)
            }
        case "payment":
            if let url = response.url, trustedPayment(url) { return .payment(url) }
        case "pending": return .pending
        default: break
        }
        throw AssistantIssue("Сервис доставки вернул неизвестный ответ об оплате.")
    }

    func authorize(_ step: DeliveryAuthorization, fields: [String: String]) async throws -> URL {
        guard !testMode, let base, step.site.sameOrigin(as: base) else { throw AssistantIssue("Домен входа не совпадает с сервисом доставки.") }
        struct AuthorizationRequest: Encodable {
            let step: String
            let fields: [String: String]
        }
        let response: Payload = try await post("authorize", body: AuthorizationRequest(step: step.step.rawValue, fields: fields))
        guard let url = response.url, url.sameOrigin(as: base) else { throw AssistantIssue("Сервис не вернул страницу для входа.") }
        return url
    }

    func order(idempotencyKey: UUID) async throws -> OrderLookup {
        if testMode { return try await sandbox.order(idempotencyKey: idempotencyKey) }
        let response: Payload = try await post("history", body: ["idempotencyKey": idempotencyKey.uuidString])
        switch response.state {
        case "pending": return .pending
        case "cancelled": return .cancelled
        case "payment":
            if let url = response.url, trustedPayment(url) { return .payment(url) }
        case "confirmed":
            if let receipt = response.receipt {
                let url = response.receipt?.url.flatMap { url in base.flatMap { url.sameOrigin(as: $0) ? url : nil } }
                return .confirmed(OrderReceipt(id: receipt.id, status: receipt.status, promisedTime: receipt.promisedTime, url: url))
            }
        default: break
        }
        throw AssistantIssue("Сервис доставки вернул неизвестный статус. Проверь историю позже.")
    }

    func authorizeTestPayment(idempotencyKey: UUID) async throws {
        guard testMode else { throw AssistantIssue("Тестовая оплата доступна в тестовом режиме.") }
        sandbox.loseConnection = Vault.get("pizza.test.disconnect") == "yes"
        try await sandbox.authorizeTestPayment(idempotencyKey: idempotencyKey)
    }

    private func trustedPayment(_ url: URL) -> Bool {
        if let base, url.sameOrigin(as: base) { return true }
        guard let payment = URL(string: Vault.get("pizza.payment.origin")) else { return false }
        return url.sameOrigin(as: payment)
    }

    private func post<Body: Encodable, Response: Decodable>(_ path: String, body: Body) async throws -> Response {
        guard mode == "partner", let base else { throw AssistantIssue("Укажи адрес API партнёра в меню «Подключения».") }
        let url = base.appendingPathComponent(path)
        var request = await HTTP.request(url, site: base)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let token = Vault.get("pizza.token")
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONEncoder().encode(body)
        let data = try await HTTP.data(request, service: "Сервис доставки")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode(Response.self, from: data) }
        catch { throw AssistantIssue("Сервис доставки вернул ответ в неожиданном формате.") }
    }
}
