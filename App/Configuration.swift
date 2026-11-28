import Foundation
import Combine
import Security
import AssistantCore

enum Vault {
    private static let service = "app.ladno.assistant"
    static func readData(_ key: String) -> Data? { Data(base64Encoded: get(key)).flatMap { $0.isEmpty ? nil : $0 } }
    static func writeData(_ key: String, _ value: Data) throws { try save(key, value.base64EncodedString()) }

    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: name]
    }
    static func get(_ name: String) -> String {
        var request = query(name)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ name: String, _ value: String) throws {
        let request = query(name)
        if value.isEmpty {
            let status = SecItemDelete(request as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw AssistantIssue("Не удалось очистить связку ключей.") }
            return
        }
        let data = Data(value.utf8)
        var status = SecItemUpdate(request as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var record = request
            record[kSecValueData as String] = data
            record[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(record as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw AssistantIssue("Не удалось сохранить данные в связке ключей.") }
    }
}

@MainActor final class Configuration: ObservableObject {
    @Published var modelName = Vault.get("model").isEmpty ? "gpt-4.1-mini" : Vault.get("model")
    @Published var modelKey = Vault.get("model.key")
    @Published var searchKey = Vault.get("brave.key")
    @Published var telegramID = Vault.get("telegram.id")
    @Published var telegramHash = Vault.get("telegram.hash")
    @Published var sitePage = Vault.get("site.page")
    @Published var statusEndpoint = Vault.get("site.status")
    @Published var gmailToken = Vault.get("gmail.token")
    @Published var mailSender = Vault.get("site.mail.sender")
    @Published var otpField = Vault.get("site.otp.field")
    @Published var pizzaMode = Vault.get("pizza.mode").isEmpty ? "disabled" : Vault.get("pizza.mode")
    @Published var pizzaGateway = Vault.get("pizza.gateway")
    @Published var pizzaToken = Vault.get("pizza.token")
    @Published var pizzaPaymentOrigin = Vault.get("pizza.payment.origin")
    @Published var pizzaPriceChange = Vault.get("pizza.test.price") == "yes"
    @Published var pizzaDisconnect = Vault.get("pizza.test.disconnect") == "yes"
    @Published var placesKey = Vault.get("google.places.key")
    @Published var error = ""

    func save() -> Bool {
        do {
            for (key, value) in [
                ("model", modelName), ("model.key", modelKey), ("brave.key", searchKey),
                ("telegram.id", telegramID), ("telegram.hash", telegramHash), ("site.page", sitePage),
                ("site.status", statusEndpoint), ("gmail.token", gmailToken),
                ("site.mail.sender", mailSender), ("site.otp.field", otpField),
                ("pizza.mode", pizzaMode), ("pizza.gateway", pizzaGateway), ("pizza.token", pizzaToken),
                ("pizza.payment.origin", pizzaPaymentOrigin), ("pizza.test.price", pizzaPriceChange ? "yes" : "no"),
                ("pizza.test.disconnect", pizzaDisconnect ? "yes" : "no"), ("google.places.key", placesKey)
            ] {
                try Vault.save(key, value.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            error = ""
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

enum PrivateFiles {
    static func directory(_ name: String) throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        var directory = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    static func destination(_ filename: String) throws -> URL {
        let directory = try self.directory("Downloads").appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let component = String(URL(fileURLWithPath: filename).lastPathComponent.prefix(160))
        return directory.appendingPathComponent(["", ".", "..", "/"].contains(component) ? "download" : component)
    }
}

extension URL {
    var safeHTTPS: Bool { scheme == "https" && host != nil && user == nil && password == nil }
    func sameOrigin(as other: URL) -> Bool {
        safeHTTPS && other.safeHTTPS && host?.lowercased() == other.host?.lowercased() && (port ?? 443) == (other.port ?? 443)
    }
}
