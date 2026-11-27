import Foundation

enum SemanticIndex {
    private static let dimensions = 384

    private struct Segment {
        let key: String
        let passage: Retrieved
    }

    static func search(_ query: String, in knowledge: [Knowledge], weights: URL, cache: URL) async throws -> [Retrieved] {
        guard !knowledge.isEmpty, !query.isEmpty else { return [] }
        guard let stop = Cancellation() else { throw ModelFailure.memory }
        let worker = Task.detached(priority: .userInitiated) {
            try perform(query, knowledge: knowledge, weights: weights, cache: cache, stop: stop)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            stop.stop()
            worker.cancel()
        }
    }

    private static func perform(_ query: String, knowledge: [Knowledge], weights: URL,
                                cache: URL, stop: Cancellation) throws -> [Retrieved] {
        try DeviceCapacity.guardInference(.semantic)
        let segments = split(knowledge)
        guard !segments.isEmpty else { return [] }
        try Task.checkCancellation()
        guard let model = weights.withUnsafeFileSystemRepresentation({ sallo_open($0, 0, stop.pointer) }) else {
            try Task.checkCancellation()
            throw ModelFailure.inference
        }
        defer { sallo_close(model) }
        guard sallo_embedding_size(model) == dimensions else { throw ModelFailure.inference }
        let search = try vector("query: \(query.prefix(650))", model: model, stop: stop)

        let loaded: [String: [Float]] = (try? Data(contentsOf: cache))
            .flatMap { try? PropertyListDecoder().decode([String: [Float]].self, from: $0) } ?? [:]
        var next: [String: [Float]] = [:]
        var ranked: [(Retrieved, Float)] = []
        var extractions = 0
        for segment in segments {
            try Task.checkCancellation()
            let weights: [Float]
            if let cached = loaded[segment.key], cached.count == dimensions {
                weights = cached
            } else {
                guard extractions < 36 else { continue }
                do {
                    weights = try vector("passage: \(segment.passage.text)", model: model, stop: stop)
                } catch ModelFailure.context {
                    continue
                }
                extractions += 1
            }
            next[segment.key] = weights
            let score = zip(search, weights).reduce(Float.zero) { $0 + $1.0 * $1.1 }
            if score.isFinite && score >= 0.68 { ranked.append((segment.passage, score)) }
        }
        if extractions > 0 || next.count != loaded.count {
            try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            if let data = try? encoder.encode(next) { try? data.write(to: cache, options: .atomic) }
        }
        return ranked.sorted { $0.1 > $1.1 }.prefix(4).map(\.0)
    }

    private static func vector(_ text: String, model: OpaquePointer, stop: Cancellation) throws -> [Float] {
        var features = [Float](repeating: 0, count: dimensions)
        let clean = text.replacingOccurrences(of: "\0", with: " ")
        let status = clean.withCString { sallo_embed(model, $0, &features, Int32(dimensions), stop.pointer) }
        switch status {
        case SALLO_OK: return features
        case SALLO_CANCELLED: throw CancellationError()
        case SALLO_CONTEXT_LIMIT: throw ModelFailure.context
        default: throw ModelFailure.inference
        }
    }

    private static func split(_ knowledge: [Knowledge]) -> [Segment] {
        var results: [Segment] = []
        for item in knowledge.sorted(by: { $0.date > $1.date }) {
            let text = Array(item.text.prefix(90_000))
            for offset in stride(from: 0, to: text.count, by: 600) {
                let end = min(offset + 760, text.count)
                let description = "\(item.source) · \(item.kind.rawValue) · \(item.date.formatted(date: .numeric, time: .omitted))"
                let passage = Retrieved(source: description, text: String(text[offset..<end]))
                results.append(Segment(key: "\(item.id)-\(offset)", passage: passage))
                if results.count >= 360 { return results }
                if end == text.count { break }
            }
        }
        return results
    }
}
