import Combine
import CryptoKit
import Foundation
import os

enum ModelFailure: LocalizedError {
    case disk, memory, size, format, digest, response, thermal, context, inference, noOutput, remote
    var errorDescription: String? {
        switch self {
        case .disk: "Недостаточно места для загрузки и проверки файла."
        case .memory: "Сейчас недостаточно памяти для этой модели. Попробуйте Flick."
        case .size: "Размер скачанного файла отличается от каталога."
        case .format: "Скачанный файл не распознан как GGUF v3."
        case .digest: "Контрольная сумма скачанного файла не совпала."
        case .response: "Сервер не прислал файл модели."
        case .thermal: "iPhone нагрелся. Генерация приостановлена до охлаждения."
        case .context: "Запрос превышает окно контекста. Сократите его или разделите."
        case .inference: "Движок не смог загрузить модель или завершить вычисление."
        case .noOutput: "Модель не вернула текст. Попробуйте перегенерировать ответ."
        case .remote: "Удалённый провайдер ещё не настроен."
        }
    }
}

struct DeviceCapacity {
    static var ram: UInt64 { ProcessInfo.processInfo.physicalMemory }
    static var available: UInt64 { UInt64(os_proc_available_memory()) }
    static var recommended: ModelID { ram >= ModelID.general.minimumRAM ? .general : .compact }

    static func space(at directory: URL) -> Int64 {
        let info = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return info?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    static func guardInference(_ model: ModelID) throws {
        guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            throw ModelFailure.thermal
        }
        guard ram >= model.minimumRAM, available > (model == .compact || model == .semantic ? 185_000_000 : 350_000_000) else {
            throw ModelFailure.memory
        }
    }
}

@MainActor
final class Models: ObservableObject {
    @Published private(set) var installed: Set<ModelID> = []
    @Published private(set) var state: Status?
    var hasChatModel: Bool { installed.contains(where: \.isChat) }
    let folder: URL
    private var download: URLSessionDownloadTask?
    private var verification: Task<Void, Never>?
    private lazy var session: URLSession = {
        let delegate = DownloadDelegate(owner: self)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 40
        config.timeoutIntervalForResource = 3600
        return URLSession(configuration: config, delegate: delegate, delegateQueue: .main)
    }()

    struct Status {
        enum Phase { case downloading, pausing, paused, checking, failed }
        let model: ModelID
        var phase: Phase
        var bytes: Int64 = 0
        var detail = ""
    }

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var backup = URLResourceValues()
        backup.isExcludedFromBackup = true
        var storage = folder
        try? storage.setResourceValues(backup)
        installed = Set(ModelID.allCases.filter {
            let path = folder.appendingPathComponent($0.filename)
            let size = try? path.resourceValues(forKeys: [.fileSizeKey]).fileSize
            return size.map(Int64.init) == $0.size
        })
        if let paused = ModelID.allCases.first(where: { !installed.contains($0) && canResume($0) }) {
            state = Status(model: paused, phase: .paused)
        }
        if let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            for old in files where old.pathExtension == "part" { try? FileManager.default.removeItem(at: old) }
        }
    }

    func path(_ model: ModelID) -> URL { folder.appendingPathComponent(model.filename) }
    private func resumePath(_ model: ModelID) -> URL { folder.appendingPathComponent("\(model.rawValue).resume") }

    func canResume(_ model: ModelID) -> Bool {
        FileManager.default.fileExists(atPath: resumePath(model).path)
    }

    func start(_ model: ModelID) {
        guard download == nil, verification == nil, !installed.contains(model) else { return }
        guard DeviceCapacity.ram >= model.minimumRAM else {
            state = Status(model: model, phase: .failed, detail: ModelFailure.memory.localizedDescription)
            return
        }
        guard DeviceCapacity.space(at: folder) > model.size + 150_000_000 else {
            state = Status(model: model, phase: .failed, detail: ModelFailure.disk.localizedDescription)
            return
        }
        let previous = try? Data(contentsOf: resumePath(model))
        let next: URLSessionDownloadTask
        if let previous, !previous.isEmpty {
            next = session.downloadTask(withResumeData: previous)
        } else {
            var request = URLRequest(url: model.url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            next = session.downloadTask(with: request)
        }
        state = Status(model: model, phase: .downloading)
        download = next
        next.resume()
    }

    func pause() {
        guard let task = download, let current = state, current.phase == .downloading else { return }
        state?.phase = .pausing
        task.cancel { [weak self] data in
            DispatchQueue.main.async {
                guard let self, self.download?.taskIdentifier == task.taskIdentifier else { return }
                self.download = nil
                if let data, !data.isEmpty {
                    do {
                        try data.write(to: self.resumePath(current.model), options: .atomic)
                        self.state?.phase = .paused
                        return
                    } catch {
                        self.state?.detail = error.localizedDescription
                    }
                }
                self.state?.phase = .paused
                self.state?.detail = "Сервер не сохранил позицию. Загрузка начнётся заново."
                try? FileManager.default.removeItem(at: self.resumePath(current.model))
            }
        }
    }

    func cancel() {
        guard let model = state?.model else { return }
        download?.cancel()
        download = nil
        verification?.cancel()
        try? FileManager.default.removeItem(at: resumePath(model))
        state = nil
    }

    func remove(_ model: ModelID) throws {
        try FileManager.default.removeItem(at: path(model))
        installed.remove(model)
    }

    fileprivate func progress(_ id: Int, bytes: Int64) {
        guard download?.taskIdentifier == id, state?.phase == .downloading else { return }
        state?.bytes = bytes
    }

    fileprivate func completed(_ id: Int, error: Error?) {
        guard download?.taskIdentifier == id, state?.phase == .downloading, let error, let model = state?.model else { return }
        download = nil
        let failure = error as NSError
        if let data = failure.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            try? data.write(to: resumePath(model), options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: resumePath(model))
        }
        state?.phase = .failed
        state?.detail = error.localizedDescription
    }

    fileprivate func received(_ task: URLSessionDownloadTask, temporary: URL) {
        guard download?.taskIdentifier == task.taskIdentifier, let model = state?.model else { return }
        do {
            guard let http = task.response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw ModelFailure.response
            }
            let candidate = folder.appendingPathComponent("\(UUID().uuidString).part")
            try FileManager.default.moveItem(at: temporary, to: candidate)
            download = nil
            state?.phase = .checking
            let destination = path(model)
            verification = Task {
                defer {
                    verification = nil
                    try? FileManager.default.removeItem(at: candidate)
                }
                let check = Task.detached(priority: .utility) { try Self.verify(candidate, model: model) }
                do {
                    try await withTaskCancellationHandler {
                        try await check.value
                    } onCancel: {
                        check.cancel()
                    }
                    try Task.checkCancellation()
                    try FileManager.default.moveItem(at: candidate, to: destination)
                    installed.insert(model)
                    try? FileManager.default.removeItem(at: resumePath(model))
                    state = nil
                } catch is CancellationError {
                    // The caller already cleared the transfer status.
                } catch {
                    try? FileManager.default.removeItem(at: resumePath(model))
                    state?.phase = .failed
                    state?.detail = error.localizedDescription
                }
            }
        } catch {
            download = nil
            try? FileManager.default.removeItem(at: resumePath(model))
            state?.phase = .failed
            state?.detail = error.localizedDescription
        }
    }

    nonisolated private static func verify(_ file: URL, model: ModelID) throws {
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard size.map(Int64.init) == model.size else { throw ModelFailure.size }
        let reader = try FileHandle(forReadingFrom: file)
        defer { try? reader.close() }
        let header = try reader.read(upToCount: 8) ?? Data()
        guard header == Data([0x47, 0x47, 0x55, 0x46, 3, 0, 0, 0]) else { throw ModelFailure.format }
        var hash = SHA256()
        hash.update(data: header)
        while let block = try reader.read(upToCount: 1_048_576), !block.isEmpty {
            try Task.checkCancellation()
            hash.update(data: block)
        }
        let checksum = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard checksum == model.checksum else { throw ModelFailure.digest }
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    weak var owner: Models?
    init(owner: Models) { self.owner = owner }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        MainActor.assumeIsolated { owner?.received(downloadTask, temporary: location) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        MainActor.assumeIsolated { owner?.progress(downloadTask.taskIdentifier, bytes: totalBytesWritten) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        MainActor.assumeIsolated { owner?.completed(task.taskIdentifier, error: error) }
    }
}
