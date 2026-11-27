import Foundation

enum ComputeMode: String, CaseIterable, Identifiable, Sendable {
    case metal = "Metal", cpu = "CPU"
    var id: Self { self }
}

struct InferenceRequest: Sendable {
    var model: ModelID
    var weights: URL
    var prompt: String
    var context: Int32 = 3072
    var tokens: Int32
    var mode: ComputeMode
    var report: (@Sendable (String) -> Void)? = nil
}

protocol ModelProvider: Sendable {
    func stream(_ request: InferenceRequest) -> AsyncThrowingStream<String, Error>
    func unload()
}

struct RemoteModelProvider: ModelProvider {
    func stream(_ request: InferenceRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish(throwing: ModelFailure.remote) }
    }
    func unload() {}
}

final class Cancellation: @unchecked Sendable {
    let pointer: OpaquePointer
    init?() {
        guard let pointer = sallo_cancellation_new() else { return nil }
        self.pointer = pointer
    }
    func stop() { sallo_cancel(pointer) }
    var isCancelled: Bool { sallo_is_cancelled(pointer) != 0 }
    deinit { sallo_cancellation_free(pointer) }
}

private final class TokenBuffer {
    private let sink: AsyncThrowingStream<String, Error>.Continuation
    private var utf8 = Data()
    private(set) var received = false
    init(_ sink: AsyncThrowingStream<String, Error>.Continuation) { self.sink = sink }

    func accept(_ bytes: UnsafePointer<UInt8>, count: Int) {
        received = true
        utf8.append(bytes, count: count)
        if let text = String(data: utf8, encoding: .utf8) {
            sink.yield(text)
            utf8.removeAll(keepingCapacity: true)
        } else if utf8.count > 32 {
            flush()
        }
    }

    func flush() {
        if !utf8.isEmpty { sink.yield(String(decoding: utf8, as: UTF8.self)) }
        utf8.removeAll(keepingCapacity: true)
    }
}

final class LocalModelProvider: ModelProvider, @unchecked Sendable {
    private let queue = DispatchQueue(label: "SALLO.Inference", qos: .userInitiated)
    // The queue is the sole owner of llama model state.
    private var cached: (URL, ComputeMode, OpaquePointer)?
    private var eviction: DispatchWorkItem?
    private var cpuFallbackFor: URL?

    static func requireMemory(_ model: ModelID, mode: ComputeMode, available: UInt64 = DeviceCapacity.available) throws {
        // CPU maps weights from disk. Metal can need working space for the full offload.
        let weights = UInt64(model.size)
        let required = mode == .metal ? weights + 180_000_000 : weights / 2 + 170_000_000
        guard available >= required else {
            throw InferenceFailure.memory(model, phase: "загрузка на \(mode.rawValue)", available: available, required: required)
        }
    }

    func stream(_ request: InferenceRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            guard let cancellation = Cancellation() else {
                continuation.finish(throwing: ModelFailure.memory)
                return
            }
            continuation.onTermination = { _ in cancellation.stop() }
            queue.async {
                self.eviction?.cancel()
                let buffer = TokenBuffer(continuation)
                do {
                    try ModelFile.check(request.weights, model: request.model)
                    try DeviceCapacity.guardInference(request.model)
                    let initialMode: ComputeMode = self.cpuFallbackFor == request.weights ? .cpu : request.mode
                    do {
                        try self.generate(request, mode: initialMode, cancellation: cancellation, buffer: buffer)
                    } catch let problem as InferenceFailure where initialMode == .metal && !buffer.received {
                        self.clear()
                        request.report?("\(request.model.name) · переход на CPU. \(problem.localizedDescription)")
                        do {
                            try self.generate(request, mode: .cpu, cancellation: cancellation, buffer: buffer)
                            self.cpuFallbackFor = request.weights
                        } catch let cpu as InferenceFailure {
                            throw InferenceFailure.fallback(metal: problem.localizedDescription, cpu: cpu.localizedDescription)
                        }
                    }
                    self.scheduleEviction()
                    buffer.flush()
                    continuation.finish()
                } catch {
                    self.clear()
                    if let issue = error as? ModelFile.Problem {
                        continuation.finish(throwing: InferenceFailure.file(request.model, issue.localizedDescription))
                    } else {
                        continuation.finish(throwing: error)
                    }
                }
            }
        }
    }

    private func generate(_ request: InferenceRequest, mode: ComputeMode, cancellation: Cancellation,
                          buffer: TokenBuffer) throws {
        if cancellation.isCancelled { throw CancellationError() }
        let model = try load(request, mode: mode, cancellation: cancellation)
        let user = Unmanaged.passUnretained(buffer).toOpaque()
        let threadLimit = ProcessInfo.processInfo.isLowPowerModeEnabled ? 2 : 4
        let threads = Int32(max(1, min(threadLimit, ProcessInfo.processInfo.activeProcessorCount - 1)))
        request.report?("\(request.model.name) · \(mode.rawValue) · контекст \(request.context) токенов")
        var detail = [CChar](repeating: 0, count: 768)
        let capacity = detail.count
        let code = request.prompt.withCString { text in
            sallo_run_diagnostic(model, text, request.context, request.tokens, threads, cancellation.pointer, { bytes, count, context in
                guard let bytes, let context else { return }
                Unmanaged<TokenBuffer>.fromOpaque(context).takeUnretainedValue().accept(bytes, count: Int(count))
            }, user, &detail, capacity)
        }
        withExtendedLifetime(buffer) {}
        switch code {
        case SALLO_OK: return
        case SALLO_CANCELLED: throw CancellationError()
        case SALLO_CONTEXT_LIMIT: throw ModelFailure.context
        case SALLO_CONTEXT_SETUP:
            throw failure(request, mode: mode, phase: "инициализация контекста", detail: detail)
        case SALLO_ALLOCATION_ERROR:
            throw InferenceFailure.memory(request.model, phase: "выделение буфера \(mode.rawValue)",
                                          available: DeviceCapacity.available, required: nil)
        default:
            throw failure(request, mode: mode, phase: "обработка запроса", detail: detail)
        }
    }

    private func load(_ request: InferenceRequest, mode: ComputeMode, cancellation: Cancellation) throws -> OpaquePointer {
        if let cached, cached.0 == request.weights, cached.1 == mode { return cached.2 }
        clear()
        try Self.requireMemory(request.model, mode: mode)
        var detail = [CChar](repeating: 0, count: 768)
        let capacity = detail.count
        let handle = request.weights.withUnsafeFileSystemRepresentation {
            sallo_open_diagnostic($0, mode == .metal ? 1 : 0, cancellation.pointer, &detail, capacity)
        }
        guard let handle else {
            if cancellation.isCancelled { throw CancellationError() }
            throw failure(request, mode: mode, phase: "чтение GGUF", detail: detail)
        }
        cached = (request.weights, mode, handle)
        return handle
    }

    private func failure(_ request: InferenceRequest, mode: ComputeMode, phase: String, detail: [CChar]) -> InferenceFailure {
        let message = detail.withUnsafeBufferPointer { buffer in
            buffer.baseAddress.map { String(cString: $0) } ?? ""
        }.replacingOccurrences(of: request.weights.path, with: request.weights.lastPathComponent)
         .trimmingCharacters(in: .whitespacesAndNewlines)
        if ["out of memory", "failed to allocate", "allocation failed", "not enough memory", "cannot allocate"].contains(where: message.lowercased().contains) {
            return .memory(request.model, phase: "\(phase) на \(mode.rawValue)", available: DeviceCapacity.available, required: nil)
        }
        return .engine(request.model, mode: mode, phase: phase, detail: message)
    }

    private func clear() {
        eviction?.cancel()
        if let cached { sallo_close(cached.2) }
        cached = nil
        cpuFallbackFor = nil
    }

    private func scheduleEviction() {
        let action = DispatchWorkItem { [weak self] in self?.clear() }
        eviction = action
        queue.asyncAfter(deadline: .now() + 45, execute: action)
    }

    func unload() { queue.async { self.clear() } }

    func unloadAndWait() async {
        await withCheckedContinuation { done in
            queue.async {
                self.clear()
                done.resume()
            }
        }
    }

    deinit {
        if let cached { sallo_close(cached.2) }
    }
}

enum InferenceFailure: LocalizedError {
    case file(ModelID, String)
    case memory(ModelID, phase: String, available: UInt64, required: UInt64?)
    case engine(ModelID, mode: ComputeMode, phase: String, detail: String)
    case fallback(metal: String, cpu: String)

    var errorDescription: String? {
        switch self {
        case let .file(model, detail):
            return "\(model.name) · файл весов. \(detail)"
        case let .memory(model, phase, available, required):
            let amount = ByteCountFormatter.string(fromByteCount: Int64(available), countStyle: .memory)
            let reserve = required.map { " Для этого режима нужен запас \(ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .memory))." } ?? ""
            return "\(model.name) · \(phase). Не хватило памяти. Процессу доступно \(amount).\(reserve) В центре моделей можно выбрать Qwen 0.5B."
        case let .engine(model, mode, phase, detail):
            let message = detail.isEmpty ? "llama.cpp вернул ошибку без дополнительного текста." : detail
            return "\(model.name) · \(mode.rawValue) · \(phase). \(message)"
        case let .fallback(metal, cpu):
            return "Metal: \(metal)\n\nCPU: \(cpu)"
        }
    }
}
