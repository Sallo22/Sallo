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
    deinit { sallo_cancellation_free(pointer) }
}

private final class TokenBuffer {
    private let sink: AsyncThrowingStream<String, Error>.Continuation
    private var utf8 = Data()
    init(_ sink: AsyncThrowingStream<String, Error>.Continuation) { self.sink = sink }

    func accept(_ bytes: UnsafePointer<UInt8>, count: Int) {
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

    func stream(_ request: InferenceRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            guard let cancellation = Cancellation() else {
                continuation.finish(throwing: ModelFailure.memory)
                return
            }
            continuation.onTermination = { _ in cancellation.stop() }
            queue.async {
                do {
                    self.eviction?.cancel()
                    try DeviceCapacity.guardInference(request.model)
                    let model = try self.load(request, cancellation: cancellation.pointer)
                    defer { self.scheduleEviction() }
                    let buffer = TokenBuffer(continuation)
                    let user = Unmanaged.passUnretained(buffer).toOpaque()
                    let threadLimit = ProcessInfo.processInfo.isLowPowerModeEnabled ? 2 : 4
                    let threads = Int32(max(1, min(threadLimit, ProcessInfo.processInfo.activeProcessorCount - 1)))
                    let code = request.prompt.withCString { text in
                        sallo_run(model, text, request.context, request.tokens, threads, cancellation.pointer, { bytes, count, context in
                            guard let bytes, let context else { return }
                            Unmanaged<TokenBuffer>.fromOpaque(context).takeUnretainedValue()
                                .accept(bytes, count: Int(count))
                        }, user)
                    }
                    withExtendedLifetime(buffer) {}
                    switch code {
                    case SALLO_OK: buffer.flush(); continuation.finish()
                    case SALLO_CANCELLED: continuation.finish(throwing: CancellationError())
                    case SALLO_CONTEXT_LIMIT: continuation.finish(throwing: ModelFailure.context)
                    default: continuation.finish(throwing: ModelFailure.inference)
                    }
                } catch {
                    self.clear()
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func load(_ request: InferenceRequest, cancellation: OpaquePointer) throws -> OpaquePointer {
        if let cached, cached.0 == request.weights, cached.1 == request.mode { return cached.2 }
        clear()
        guard DeviceCapacity.available > UInt64(request.model.size) + 180_000_000 else {
            throw ModelFailure.memory
        }
        let handle = request.weights.withUnsafeFileSystemRepresentation {
            sallo_open($0, request.mode == .metal ? 1 : 0, cancellation)
        }
        guard let handle else { throw ModelFailure.inference }
        cached = (request.weights, request.mode, handle)
        return handle
    }

    private func clear() {
        eviction?.cancel()
        if let cached { sallo_close(cached.2) }
        cached = nil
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
