import Foundation
import AssistantCore

@MainActor final class LiveTools: AssistantTools {
    let maps = Maps()
    let telegram = Telegram()
    let remote = RemoteServices()

    func currentLocation() async throws -> Point { try await maps.current() }
    func places(_ query: String, near: Point?) async throws -> [Place] { try await maps.find(query, near: near) }
    func walk(from: Point, to: Place) async throws -> WalkingRoute { try await maps.walk(from, to) }
    func search(_ query: String) async throws -> [Source] { try await remote.search(query) }
    func unread() async throws -> [InboxItem] { try await telegram.unread() }
    func read(_ item: InboxItem) async throws -> String { try await telegram.read(item) }
    func recipients(_ query: String) async throws -> [Recipient] { try await telegram.recipients(query) }
    func savedMessages() async throws -> Recipient { try await telegram.savedMessages() }
    func deliver(_ draft: Draft) async throws -> Delivery { try await telegram.deliver(draft) }
    func checkDelivery() async throws -> (Draft, Delivery)? { try await telegram.checkDelivery() }
    func asset(_ query: String?) async throws -> AssetStatus { try await remote.asset(query) }
    func download(_ url: URL, useSiteSession: Bool) async throws -> URL {
        try await remote.download(url, useSiteSession: useSiteSession)
    }
}
