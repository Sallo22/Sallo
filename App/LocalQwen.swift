import Combine
import CryptoKit
import Foundation
import LocalInference
import AssistantCore

enum QwenRelease {
    static let name = "Qwen3-1.7B"
    static let filename = "Qwen3-1.7B-Q4_K_M.gguf"
    static let directory = "AssistantModels"
    static let size: Int64 = 1_282_439_264
    static let sha256 = "d2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5"
    static let url = URL(string: "https://huggingface.co/ggml-org/Qwen3-1.7B-GGUF/resolve/daeb8e2d528a760970442092f6bf1e55c3b659eb/Qwen3-1.7B-Q4_K_M.gguf?download=true")!

    static func verify(_ url: URL) throws {
        let resources = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard resources.isRegularFile == true, resources.fileSize.map(Int64.init) == size else {
            throw AssistantIssue("Размер скачанной модели отличается от ожидаемого.")
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var digest = SHA256()
        while let chunk = try file.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            digest.update(data: chunk)
        }
        let hex = digest.finalize().map { String(format: "%02x", $0) }.joined()
        guard hex == sha256 else { throw AssistantIssue("Проверка целостности модели не прошла. Попробуй скачать ещё раз.") }
    }
}

@MainActor final class LocalQwen: ObservableObject, PizzaInterpreting {
    static let savedChoice = "assistant.local-model"

    @Published private(set) var available = false
    @Published private(set) var downloading = false
    @Published private(set) var verifying = false
    @Published private(set) var issue: String?

    private let defaults: UserDefaults
    private let folder: URL?
    private let engine = QwenEngine()

    init(defaults: UserDefaults = .standard, folder: URL? = nil) {
        self.defaults = defaults
        self.folder = folder
        if selected, let url = try? path(), let value = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]) {
            available = value.isRegularFile == true && value.fileSize.map(Int64.init) == QwenRelease.size
        }
    }

    var selected: Bool { defaults.string(forKey: Self.savedChoice) == QwenRelease.filename }

    private func path() throws -> URL {
        let directory = try folder ?? PrivateFiles.directory(QwenRelease.directory)
        return directory.appendingPathComponent(QwenRelease.filename)
    }

    func download() async {
        guard !available, !downloading else { return }
        issue = nil
        downloading = true
        defer { downloading = false; verifying = false }
        do {
            let target = try path()
            if FileManager.default.fileExists(atPath: target.path) {
                verifying = true
                do {
                    try await verify(target)
                    select()
                    return
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    try FileManager.default.removeItem(at: target)
                }
                verifying = false
            }
            let resources = try target.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            if let free = resources.volumeAvailableCapacityForImportantUsage, free < QwenRelease.size + 67_108_864 {
                throw AssistantIssue("Для загрузки нужно около 1,4 ГБ свободного места.")
            }
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForResource = 3_600
            let session = URLSession(configuration: config)
            defer { session.finishTasksAndInvalidate() }
            let (temporary, response) = try await session.download(from: QwenRelease.url)
            defer { try? FileManager.default.removeItem(at: temporary) }
            try HTTP.check(response, service: "Загрузка Qwen")
            guard response.url?.safeHTTPS == true else { throw AssistantIssue("Получен недопустимый адрес модели.") }
            verifying = true
            try await verify(temporary)
            try Task.checkCancellation()
            try FileManager.default.moveItem(at: temporary, to: target)
            select()
        } catch is CancellationError {
            issue = "Загрузка остановлена. Её можно начать снова."
        } catch let problem as AssistantIssue {
            issue = problem.localizedDescription
        } catch {
            issue = "Не удалось скачать модель. Проверь подключение и свободное место."
        }
    }

    private func verify(_ file: URL) async throws {
        let job = Task.detached(priority: .utility) { try QwenRelease.verify(file) }
        try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
    }

    private func select() {
        defaults.set(QwenRelease.filename, forKey: Self.savedChoice)
        available = true
    }

    func complete(prompt: String, grammar: String, maxTokens: Int32) async throws -> String {
        guard available else { throw AssistantIssue("Открой «Подключения» и скачай Qwen3‑1.7B.") }
        return try await engine.complete(model: path(), prompt: prompt, grammar: grammar, maxTokens: maxTokens)
    }

    func pizzaEdit(_ text: String, expected: PizzaEdit.Kind) async throws -> PizzaEdit? {
        guard available else { return nil }
        let output = try await complete(prompt: PizzaLanguage.prompt(for: text, expected: expected),
                                        grammar: PizzaLanguage.grammar, maxTokens: 64)
        return PizzaLanguage.decode(output, expected: expected)
    }

    func releaseMemory() { engine.release() }

    #if DEBUG
    func selectInstalledModelForSmokeTest() async throws {
        try await verify(path())
        select()
    }
    #endif
}

/// Serializes native llama.cpp handles off the main actor.
private final class QwenEngine: @unchecked Sendable {
    private final class Cancellation: @unchecked Sendable {
        let value: OpaquePointer
        init?() {
            guard let value = ladno_cancellation_create() else { return nil }
            self.value = value
        }
        deinit { ladno_cancellation_free(value) }
        func stop() { ladno_cancellation_stop(value) }
    }

    private let queue = DispatchQueue(label: "app.ladno.qwen", qos: .userInitiated)
    private var handle: OpaquePointer?

    deinit { ladno_model_close(handle) }

    func release() {
        queue.async {
            ladno_model_close(self.handle)
            self.handle = nil
        }
    }

    func complete(model: URL, prompt: String, grammar: String, maxTokens: Int32) async throws -> String {
        guard let cancellation = Cancellation() else { throw AssistantIssue("Модели не хватило памяти.") }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    if self.handle == nil { self.handle = ladno_model_open(model.path) }
                    guard let handle = self.handle else {
                        continuation.resume(throwing: AssistantIssue("Qwen не удалось открыть на этом устройстве."))
                        return
                    }
                    let threads = Int32(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount - 1)))
                    var output = [CChar](repeating: 0, count: 4096)
                    let result = ladno_generate(handle, prompt, grammar, maxTokens, threads, cancellation.value, &output, output.count)
                    switch result {
                    case 0:
                        continuation.resume(returning: String(cString: output))
                    case 1:
                        continuation.resume(throwing: CancellationError())
                    default:
                        continuation.resume(throwing: AssistantIssue("Qwen не удалось разобрать запрос. Попробуй короче."))
                    }
                }
            }
        } onCancel: {
            cancellation.stop()
        }
    }
}
