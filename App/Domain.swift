import Foundation

enum ModelID: String, CaseIterable, Codable, Identifiable, Sendable {
    case compact, general, code, semantic, vision, visionProjector
    var id: Self { self }

    var name: String {
        switch self {
        case .compact: "Qwen2.5-0.5B-Instruct"
        case .general: "Qwen2.5-1.5B-Instruct"
        case .code: "Qwen2.5-Coder-1.5B-Instruct"
        case .semantic: "multilingual-e5-small"
        case .vision: "SmolVLM-500M-Instruct"
        case .visionProjector: "Проектор SmolVLM"
        }
    }

    var size: Int64 {
        switch self {
        case .compact: 491_400_032
        case .general: 1_117_320_736
        case .code: 1_117_320_768
        case .semantic: 132_439_008
        case .vision: 436_806_912
        case .visionProjector: 108_783_360
        }
    }

    var checksum: String {
        switch self {
        case .compact: "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db"
        case .general: "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e"
        case .code: "cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046"
        case .semantic: "e011debc1208e31bf7b6aebee2d9fc8bd2ca11694a77ed66ac9d0c9d0a877c93"
        case .vision: "9d4612de6a42214499e301494a3ecc2be0abdd9de44e663bda63f1152fad1bf4"
        case .visionProjector: "d1eb8b6b23979205fdf63703ed10f788131a3f812c7b1f72e0119d5d81295150"
        }
    }

    var revision: String {
        switch self {
        case .compact: "9217f5db79a29953eb74d5343926648285ec7e67"
        case .general: "91cad51170dc346986eccefdc2dd33a9da36ead9"
        case .code: "f86cb2c1fa58255f8052cc32aeede1b7482d4361"
        case .semantic: "b6cac9615d4ecce28d7f22539b7322d695fc2886"
        case .vision, .visionProjector: "72e986006ef53e37cdd3f6d4241c90b0f01df376"
        }
    }

    var isChat: Bool { [Self.compact, .general, .code].contains(self) }
    var quantization: String { isChat ? "Q4_K_M" : "Q8_0" }
    var license: String { self == .semantic ? "MIT" : "Apache 2.0" }
    var filename: String {
        if self == .vision { return "SmolVLM-500M-Instruct-Q8_0.gguf" }
        if self == .visionProjector { return "mmproj-SmolVLM-500M-Instruct-Q8_0.gguf" }
        return name.lowercased() + "-" + quantization.lowercased() + ".gguf"
    }
    var repository: URL {
        if self == .semantic {
            return URL(string: "https://huggingface.co/TwinSunsLLC/multilingual-e5-small-gguf")!
        }
        if self == .vision || self == .visionProjector {
            return URL(string: "https://huggingface.co/ggml-org/SmolVLM-500M-Instruct-GGUF")!
        }
        return URL(string: "https://huggingface.co/Qwen/\(name)-GGUF")!
    }
    var url: URL {
        repository.appendingPathComponent("resolve/\(revision)/\(filename)")
    }

    var minimumRAM: UInt64 {
        switch self {
        case .compact, .semantic: 2_750_000_000
        case .vision, .visionProjector: 3_700_000_000
        case .general, .code: 5_500_000_000
        }
    }
}

enum ModelFile {
    static let header = Data([0x47, 0x47, 0x55, 0x46, 3, 0, 0, 0])

    enum Problem: LocalizedError {
        case missing(String)
        case notRegular(String)
        case size(actual: Int64, expected: Int64)
        case format
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case let .missing(name): "В папке моделей нет файла \(name)."
            case let .notRegular(name): "\(name) не является обычным файлом."
            case let .size(actual, expected): "Размер GGUF — \(actual) байт. Ожидается \(expected) байт."
            case .format: "Файл не содержит заголовок GGUF v3."
            case let .unreadable(reason): "Файл GGUF недоступен для чтения. \(reason)"
            }
        }
    }

    @discardableResult
    static func check(_ file: URL, model: ModelID) throws -> URL {
        // Construct a fresh URL so Foundation cannot reuse cached file attributes.
        let local = URL(fileURLWithPath: file.path, isDirectory: false)
        do {
            let values = try local.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw Problem.notRegular(local.lastPathComponent)
            }
            let bytes = values.fileSize.map(Int64.init) ?? -1
            guard bytes == model.size else { throw Problem.size(actual: bytes, expected: model.size) }
            let reader = try FileHandle(forReadingFrom: local)
            defer { try? reader.close() }
            guard try reader.read(upToCount: header.count) == header else { throw Problem.format }
            return local
        } catch let issue as Problem {
            throw issue
        } catch {
            let ns = error as NSError
            if ns.domain == NSCocoaErrorDomain,
               [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(ns.code) {
                throw Problem.missing(local.lastPathComponent)
            }
            throw Problem.unreadable(error.localizedDescription)
        }
    }
}

enum Profile: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto = "Auto", flick = "Flick", moss = "Moss", flint = "Flint", iris = "Iris", zenith = "Zenith"
    var id: Self { self }

    var preferredModel: ModelID {
        switch self {
        case .auto, .moss, .iris, .zenith: .general
        case .flick: .compact
        case .flint: .code
        }
    }

    var description: String {
        switch self {
        case .auto: "Подбирает профиль по задаче"
        case .flick: "Короткий ответ или перевод"
        case .moss: "Диалог, документы и обучение"
        case .flint: "Код и технические задачи"
        case .iris: "Дизайн, сценарии и раскадровки"
        case .zenith: "План и один проход проверки"
        }
    }

    var instruction: String {
        switch self {
        case .auto, .moss: "Use a clear structure and ground claims in the available evidence."
        case .flick: "Answer concisely and directly."
        case .flint: "Provide readable code and distinguish suggested checks from checks actually run."
        case .iris: "Describe visual composition, pacing and practical production choices."
        case .zenith: "Address each requirement and discuss relevant uncertainty."
        }
    }
}

struct Message: Codable, Identifiable, Sendable {
    enum Role: String, Codable, Sendable { case user, assistant }
    var id = UUID()
    var role: Role
    var text: String
    var date = Date()
    var profile: Profile?
    var model: ModelID?
    var sources: [String] = []
}

struct Knowledge: Codable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case document = "Материал", verified = "Проверенный факт", preference = "Предпочтение"
        case method = "Удачный метод", mistake = "Ошибка", test = "Тестовый пример"
    }
    var id = UUID()
    var source: String
    var text: String
    var kind: Kind
    var date = Date()
    var filename: String?
}

struct ProjectTask: Codable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var completed = false
    var created = Date()
}

struct Project: Codable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var goal: String
    var instructions = ""
    var criteria = ""
    var archived = false
    var updated = Date()
    var profile: Profile = .auto
    var messages: [Message] = []
    var knowledge: [Knowledge] = []
    var tasks: [ProjectTask]?
    var skills: [InstalledSkill]?
}

struct Workspace: Codable, Sendable {
    var personal = Project(name: "Личный чат", goal: "")
    var projects: [Project] = []
}

struct Retrieved: Sendable {
    let source: String
    let text: String
}

enum Retrieval {
    static func terms(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .filter { $0.count >= 3 }.map(String.init)
    }

    static func search(_ query: String, in knowledge: [Knowledge], limit: Int = 4) -> [Retrieved] {
        let queryTerms = Set(terms(query).filter {
            !["the", "and", "for", "what", "this", "как", "что", "для", "или", "мне", "это"].contains($0)
        })
        guard !queryTerms.isEmpty else { return [] }
        var records: [(source: String, text: String, words: [String: Int], length: Int)] = []
        for item in knowledge {
            let characters = Array(item.text.prefix(120_000))
            let title = Set(terms(item.source))
            for start in stride(from: 0, to: characters.count, by: 600) {
                let end = min(start + 760, characters.count)
                let text = String(characters[start..<end])
                let words = terms(text)
                var matches: [String: Int] = [:]
                for word in words where queryTerms.contains(word) { matches[word, default: 0] += 1 }
                for word in title.intersection(queryTerms) { matches[word, default: 0] += 1 }
                let source = "\(item.source) · \(item.kind.rawValue) · \(item.date.formatted(date: .numeric, time: .omitted))"
                records.append((source, text, matches, words.count))
                if end == characters.count { break }
            }
        }
        guard !records.isEmpty else { return [] }
        var frequencies: [String: Int] = [:]
        for record in records {
            for term in record.words.keys { frequencies[term, default: 0] += 1 }
        }
        let avg = Double(records.reduce(0) { $0 + $1.length }) / Double(records.count)
        let ranked = records.enumerated().compactMap { index, record -> (Int, Double)? in
            guard !record.words.isEmpty else { return nil }
            let score = record.words.sorted { $0.key < $1.key }.reduce(0.0) { sum, pair in
                let df = Double(frequencies[pair.key, default: 0])
                let idf = log(1 + (Double(records.count) - df + 0.5) / (df + 0.5))
                let normalization = 1.2 * (0.25 + 0.75 * Double(record.length) / max(1, avg))
                let count = Double(pair.value)
                return sum + idf * 2.2 * count / (count + normalization)
            }
            return (index, score)
        }.sorted { a, b in a.1 == b.1 ? a.0 < b.0 : a.1 > b.1 }
        return ranked.prefix(limit).map {
            let match = records[$0.0]
            return Retrieved(source: match.source, text: match.text)
        }
    }
}

enum ChatPrompt {
    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "<|", with: "‹|")
            .replacingOccurrences(of: "\0", with: " ")
    }

    static func render(system: String, turns: [Message], input: String) -> String {
        var result = "<|im_start|>system\n\(escape(system))<|im_end|>\n"
        for turn in turns {
            result += "<|im_start|>\(turn.role.rawValue)\n\(escape(turn.text))<|im_end|>\n"
        }
        result += "<|im_start|>user\n\(escape(input))<|im_end|>\n<|im_start|>assistant\n"
        return result
    }

    static func history(_ turns: [Message], compact: Bool) -> (summary: String, recent: [Message]) {
        var recent = Array(turns.suffix(compact ? 2 : 6))
        while recent.first?.role == .assistant { recent.removeFirst() }
        let older = turns.dropLast(recent.count).suffix(8)
        let summary = older.map { "\($0.role.rawValue): \($0.text.prefix(110))" }.joined(separator: "\n")
        for index in recent.indices {
            recent[index].text = String(recent[index].text.prefix(compact ? 280 : 620))
        }
        return (String(summary.prefix(compact ? 240 : 740)), recent)
    }
}

struct Execution: Sendable {
    let profile: Profile
    let model: ModelID

    static func select(request: String, preference: Profile, available: Set<ModelID>,
                       selectedModel: ModelID? = nil) -> Self? {
        let profile = preference == .auto ? classify(request) : preference
        if let selectedModel {
            guard selectedModel.isChat, available.contains(selectedModel) else { return nil }
            return Self(profile: profile, model: selectedModel)
        }
        let model = ([profile.preferredModel, .general, .compact, .code]).first { available.contains($0) }
        return model.map { Self(profile: profile, model: $0) }
    }

    static func classify(_ request: String) -> Profile {
        let text = request.lowercased()
        if ["исследу", "сопостав", "пошагов", "research", "compare in depth", "проверь обоснован"].contains(where: text.contains) {
            return .zenith
        }
        if ["swift", "python", "код", "компили", "debug", "typescript", "ошибк"].contains(where: text.contains) {
            return .flint
        }
        if ["сценари", "раскадров", "логотип", "анимац", "иллюстрац", "storyboard", "design a"].contains(where: text.contains) {
            return .iris
        }
        if ["переведи", "translate", "коротко", "кратко"].contains(where: text.contains) {
            return .flick
        }
        return .moss
    }

    var tokens: Int32 {
        switch profile {
        case .flick: 220
        case .moss, .auto: 480
        case .flint, .iris, .zenith: 700
        }
    }
}
