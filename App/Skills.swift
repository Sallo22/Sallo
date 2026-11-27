import Foundation

struct SkillManifest: Codable, Identifiable, Sendable {
    let schema: Int
    let id: String
    let name: String
    let version: String
    let instructions: String
    let triggers: [String]

    enum Failure: LocalizedError {
        case invalid, capacity
        var errorDescription: String? {
            switch self {
            case .invalid: "Файл навыка должен содержать корректный манифест SALLO версии 1."
            case .capacity: "В проекте помещается до 12 установленных навыков."
            }
        }
    }

    static func read(_ data: Data) throws -> SkillManifest {
        guard data.count <= 32_768, let entry = try? JSONDecoder().decode(Self.self, from: data),
              entry.schema == 1, (3...80).contains(entry.id.count), !entry.name.trimmingCharacters(in: .whitespaces).isEmpty,
              entry.name.count <= 70, (1...20).contains(entry.version.count),
              (1...1000).contains(entry.instructions.trimmingCharacters(in: .whitespacesAndNewlines).count),
              entry.triggers.count <= 10, entry.triggers.allSatisfy({ (2...50).contains($0.count) }),
              entry.id.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "." || $0 == "-") })
        else { throw Failure.invalid }
        return entry
    }

    func matches(_ text: String) -> Bool {
        let input = Set(Retrieval.terms(text))
        return triggers.isEmpty || triggers.contains { phrase in
            text.range(of: phrase, options: [.caseInsensitive, .diacriticInsensitive]) != nil ||
            (!Retrieval.terms(phrase).isEmpty && Retrieval.terms(phrase).allSatisfy(input.contains))
        }
    }
}

struct InstalledSkill: Codable, Identifiable, Sendable {
    let manifest: SkillManifest
    var enabled: Bool
    var id: String { manifest.id }
}

extension Project {
    func skillInstructions(for input: String) -> String {
        (skills ?? []).filter { $0.enabled && $0.manifest.matches(input) }.prefix(3)
            .map { "\($0.manifest.name): \($0.manifest.instructions.prefix(400))" }
            .joined(separator: "\n")
    }
}
