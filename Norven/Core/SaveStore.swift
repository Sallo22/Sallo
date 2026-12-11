import Foundation
import CryptoKit

/// Слоты сохранений: autosave + 3 ручных. Файл = JSON + SHA256 для проверки целостности.
enum SaveStore {
    static let slots = ["autosave", "slot1", "slot2", "slot3"]

    private struct Envelope: Codable { let checksum: String; let payload: Data }

    static var directory: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Saves", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func url(_ slot: String) -> URL { directory.appendingPathComponent(slot + ".nvs") }

    static func checksum(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    @discardableResult
    static func save(_ state: CampaignState, slot: String) -> Bool {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        guard let payload = try? encoder.encode(state),
              let data = try? JSONEncoder().encode(Envelope(checksum: checksum(payload), payload: payload)) else { return false }
        do { try data.write(to: url(slot), options: .atomic); return true } catch { return false }
    }

    enum LoadError: Error { case missing, corrupted, version }

    static func load(slot: String) -> Result<CampaignState, LoadError> {
        guard let data = try? Data(contentsOf: url(slot)) else { return .failure(.missing) }
        guard let env = try? JSONDecoder().decode(Envelope.self, from: data), checksum(env.payload) == env.checksum else { return .failure(.corrupted) }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let state = try? decoder.decode(CampaignState.self, from: env.payload) else { return .failure(.corrupted) }
        guard state.version <= CampaignState.formatVersion else { return .failure(.version) }
        return .success(state)
    }

    static func latest() -> (String, CampaignState)? {
        slots.compactMap { slot -> (String, CampaignState)? in
            if case .success(let s) = load(slot: slot) { return (slot, s) }
            return nil
        }.max { a, b in modified(a.0) < modified(b.0) }
    }

    static func modified(_ slot: String) -> Date {
        ((try? FileManager.default.attributesOfItem(atPath: url(slot).path))?[.modificationDate] as? Date) ?? .distantPast
    }
}

struct Settings: Codable {
    var lookSensitivity: Float = 1.0
    var quality: Int = 1          // 0 низкое, 1 среднее, 2 высокое
    var fps60 = false
    var invertY = false

    static var current: Settings = {
        guard let d = UserDefaults.standard.data(forKey: "norven.settings"),
              let s = try? JSONDecoder().decode(Settings.self, from: d) else { return Settings() }
        return s
    }() {
        didSet { if let d = try? JSONEncoder().encode(current) { UserDefaults.standard.set(d, forKey: "norven.settings") } }
    }
}
