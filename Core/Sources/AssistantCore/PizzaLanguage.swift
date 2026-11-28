import Foundation

public struct PizzaEdit: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case search, refine }

    public enum Dough: String, Codable, Sendable {
        case thin, thick

        var searchValue: String { self == .thin ? "тонкое" : "пышное" }
    }

    public let kind: Kind
    public let maxRub: Int?
    public let dough: Dough?

    public init(kind: Kind, maxRub: Int?, dough: Dough?) {
        self.kind = kind
        self.maxRub = maxRub
        self.dough = dough
    }
}

@MainActor public protocol PizzaInterpreting: AnyObject {
    func pizzaEdit(_ text: String, expected: PizzaEdit.Kind) async throws -> PizzaEdit?
}

public enum PizzaLanguage {
    public static let grammar = #"""
    root ::= "{" "\"kind\":" ("\"search\"" | "\"refine\"") ",\"maxRub\":" ("null" | [1-9] [0-9]{0,5}) ",\"dough\":" ("null" | "\"thin\"" | "\"thick\"") "}"
    """#

    public static func prompt(for text: String, expected: PizzaEdit.Kind) -> String {
        let instruction = """
        You extract explicit constraints for pizza delivery from the last Russian message. Output only JSON.
        Use kind "search" for a new request and "refine" for a follow-up. This turn is \(expected.rawValue).
        maxRub is a stated upper limit in rubles, otherwise null. dough is "thin" or "thick" only when explicitly requested, otherwise null.
        Do not invent prices or times. Do not copy conditions from earlier turns.
        Подбери пиццу не дороже 850 ₽ => {"kind":"search","maxRub":850,"dough":null}
        Давай на пышном тесте => {"kind":"refine","maxRub":null,"dough":"thick"}
        """
        return QwenPrompt.chat(system: instruction, user: text)
    }

    public static func decode(_ output: String, expected: PizzaEdit.Kind) -> PizzaEdit? {
        guard let edit = try? JSONDecoder().decode(PizzaEdit.self, from: Data(output.utf8)), edit.kind == expected,
              edit.maxRub.map({ (1...100_000).contains($0) }) ?? true else { return nil }
        return edit
    }
}

public enum QwenPrompt {
    public static func chat(system: String, user: String) -> String {
        // Keep user text from inserting Qwen control tokens into the conversation template.
        let input = String(user.prefix(800)).replacingOccurrences(of: "<|", with: "< |")
        return "<|im_start|>system\n\(system)<|im_end|>\n<|im_start|>user\n\(input)<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
    }
}
