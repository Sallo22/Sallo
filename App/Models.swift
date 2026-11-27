import Combine
import CryptoKit
import Darwin
import Foundation
import os

enum ModelFailure: LocalizedError {
    case disk, memory, digest, response, thermal, context, inference, noOutput, remote
    var errorDescription: String? {
        switch self {
        case .disk: "Недостаточно места для загрузки и проверки файла."
        case .memory: "Сейчас недостаточно памяти для этой модели. Попробуйте Flick."
        case .digest: "Контрольная сумма скачанного файла не совпала. Загрузите файл заново."
        case .response: "Сервер не прислал файл модели."
        case .thermal: "Устройство нагрелось. Генерация приостановлена до охлаждения."
        case .context: "Запрос превышает окно контекста. Сократите его или разделите."
        case .inference: "Движок не смог загрузить модель или завершить вычисление."
        case .noOutput: "Модель не вернула текст. Попробуйте перегенерировать ответ."
        case .remote: "Удалённый провайдер ещё не настроен."
        }
    }
}

struct DeviceCapacity {
    static var ram: UInt64 { ProcessInfo.processInfo.physicalMemory }
    static var available: UInt64 {
        #if os(iOS)
        UInt64(os_proc_available_memory())
        #else
        ram
        #endif
    }
    static var recommended: ModelID { ram >= ModelID.general.minimumRAM ? .general : .compact }

    static func space(at directory: URL) -> Int64 {
        let info = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let fallback = try? FileManager.default.attributesOfFileSystem(forPath: directory.path)[.systemFreeSize]
        return info?.volumeAvailableCapacityForImportantUsage ?? (fallback as? NSNumber)?.int64Value ?? 0
    }

    static func guardTemperature() throws {
        guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            throw ModelFailure.thermal
        }
    }

    static func guardInference(_ model: ModelID) throws {
        try guardTemperature()
        let needed: UInt64 = model == .compact || model == .semantic ? 185_000_000 : 350_000_000
        guard available >= needed else {
            throw InferenceFailure.memory(model, phase: "запуск модели", available: available, required: needed)
        }
    }
}

@MainActor
final class Models: ObservableObject {
    @Published private(set) var installed: Set<ModelID> = []
    @Published private(set) var selected: ModelID?
    @Published private(set) var state: Status?
    @Published private(set) var storageIssue: String?
    @Published private(set) var fileIssues: [ModelID: String] = [:]
    @Published private(set) var lastTransfer: String?

    var hasChatModel: Bool { installed.contains(where: \.isChat) }
    let folder: URL
    private let defaults: UserDefaults
    private let source: (ModelID) -> URL
    private static let selectionKey = "sallo.chatModel"
    private var download: URLSessionDownloadTask?
    private var verification: Task<Void, Never>?
    private var needsVerification: [ModelID: Receipt] = [:]
    private var rejected: [ModelID: Rejection] = [:]

    private struct Receipt: Codable, Equatable {
        let checksum: String
        let modified: Date?
        let inode: UInt64?

        init(file: URL, model: ModelID) throws {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            checksum = model.checksum
            modified = attributes[.modificationDate] as? Date
            inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        }
    }

    private struct Rejection {
        let receipt: Receipt
        let reason: String
    }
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

    init(folder: URL, defaults: UserDefaults = .standard, source: @escaping (ModelID) -> URL = { $0.url }) {
        self.folder = folder
        self.defaults = defaults
        self.source = source
        selected = defaults.string(forKey: Self.selectionKey).flatMap(ModelID.init(rawValue:))
        if selected?.isChat == false { select(nil) }
        recover()
    }

    func path(_ model: ModelID) -> URL { folder.appendingPathComponent(model.filename, isDirectory: false) }
    private func resumePath(_ model: ModelID) -> URL { folder.appendingPathComponent("\(model.rawValue).resume") }
    private func stagingPath(_ model: ModelID) -> URL { folder.appendingPathComponent("\(model.rawValue).part") }
    private func receiptPath(_ model: ModelID) -> URL { folder.appendingPathComponent("\(model.rawValue).verification.json") }

    func refresh() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if storageIssue != nil { storageIssue = nil }
            var storage = folder
            var backup = URLResourceValues()
            backup.isExcludedFromBackup = true
            try? storage.setResourceValues(backup)
        } catch {
            storageIssue = "Не удалось открыть Library/Application Support/SALLO/Models. \(error.localizedDescription)"
            if !installed.isEmpty { installed = [] }
            needsVerification = [:]
            return
        }

        var pending: [ModelID: Receipt] = [:]
        var found: Set<ModelID> = []
        var issues: [ModelID: String] = [:]
        for model in ModelID.allCases {
            do {
                let file = try ModelFile.check(path(model), model: model)
                let snapshot = try Receipt(file: file, model: model)
                let receipt = (try? Data(contentsOf: receiptPath(model))).flatMap {
                    try? JSONDecoder().decode(Receipt.self, from: $0)
                }
                if receipt == snapshot {
                    found.insert(model)
                } else if let rejection = rejected[model], rejection.receipt == snapshot {
                    issues[model] = rejection.reason
                } else {
                    pending[model] = snapshot
                    issues[model] = "Файл найден. Требуется проверка SHA-256."
                }
            } catch ModelFile.Problem.missing {
                continue
            } catch {
                issues[model] = error.localizedDescription
            }
        }
        needsVerification = pending
        if found != installed { installed = found }
        if issues != fileIssues { fileIssues = issues }
    }

    func select(_ model: ModelID?) {
        guard model == nil || model?.isChat == true else { return }
        if let model {
            defaults.set(model.rawValue, forKey: Self.selectionKey)
        } else {
            defaults.removeObject(forKey: Self.selectionKey)
        }
        if selected != model { selected = model }
    }

    func canResume(_ model: ModelID) -> Bool {
        FileManager.default.fileExists(atPath: resumePath(model).path)
    }

    func start(_ model: ModelID) {
        guard download == nil, verification == nil else { return }
        refresh()
        guard !installed.contains(model) else { return }
        if let storageIssue { fail(model, storageIssue); return }
        if let candidate = recoveryCandidate(for: model) ?? (needsVerification[model] == nil ? nil : path(model)) {
            checkAndInstall(candidate, model: model, recovering: true)
            return
        }
        let free = DeviceCapacity.space(at: folder)
        guard free > model.size + 150_000_000 else {
            fail(model, "Хранилище. Свободно \(free) байт, файл модели занимает \(model.size) байт. Для загрузки нужно ещё 150 МБ запаса.")
            return
        }
        let previous = try? Data(contentsOf: resumePath(model))
        let next: URLSessionDownloadTask
        if let previous, !previous.isEmpty {
            next = session.downloadTask(withResumeData: previous)
        } else {
            var request = URLRequest(url: source(model))
            request.cachePolicy = .reloadIgnoringLocalCacheData
            next = session.downloadTask(with: request)
        }
        state = Status(model: model, phase: .downloading)
        download = next
        next.resume()
    }

    func recover() {
        guard download == nil, verification == nil else { return }
        refresh()
        guard storageIssue == nil else { return }
        for model in ModelID.allCases where !installed.contains(model) {
            if let candidate = recoveryCandidate(for: model) ?? (needsVerification[model] == nil ? nil : path(model)) {
                checkAndInstall(candidate, model: model, recovering: true)
                return
            }
        }
        if state == nil, let paused = ModelID.allCases.first(where: { !installed.contains($0) && canResume($0) }) {
            state = Status(model: paused, phase: .paused)
        }
    }

    private func recoveryCandidate(for model: ModelID) -> URL? {
        let canonical = stagingPath(model)
        // 1.0 used a random filename for downloaded files that had not yet been verified.
        let legacy = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return ([canonical] + legacy.filter { $0.pathExtension == "part" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil })
            .first { (try? ModelFile.check($0, model: model)) != nil }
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
                        self.fail(current.model, "Не удалось сохранить позицию загрузки. \(error.localizedDescription)")
                        try? FileManager.default.removeItem(at: self.resumePath(current.model))
                        return
                    }
                }
                self.state?.phase = .paused
                self.state?.detail = "Позиция недоступна. Следующая загрузка начнётся заново."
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
        try? FileManager.default.removeItem(at: receiptPath(model))
        rejected.removeValue(forKey: model)
        if selected == model { select(nil) }
        refresh()
    }

    func missingChatExplanation() -> String {
        if let storageIssue { return storageIssue }
        if let state, state.model.isChat, state.phase != .failed {
            let action = state.phase == .checking ? "проверяется SHA-256" :
                (state.phase == .paused ? "загрузка на паузе" : "загрузка ещё не завершена")
            return "\(state.model.name) — \(action). Откройте центр моделей."
        }
        if let state, state.model.isChat, state.phase == .failed, selected == nil || selected == state.model {
            return "\(state.model.name). \(state.detail)"
        }
        if let selected {
            return "\(selected.name): \(fileIssues[selected] ?? "в текущем контейнере iOS нет файла весов.")"
        }
        if let model = ModelID.allCases.first(where: { $0.isChat && fileIssues[$0] != nil }),
           let reason = fileIssues[model] {
            return "\(model.name). \(reason) Повторите загрузку."
        }
        if !installed.isEmpty {
            return "Скачаны вспомогательные веса. Для чата скачайте одну из моделей Qwen в разделе «Модели для чата»."
        }
        return "В папке SALLO нет GGUF для чата. Скачайте рекомендованную Qwen в центре моделей."
    }

    private func fail(_ model: ModelID, _ detail: String) {
        state = Status(model: model, phase: .failed, detail: detail)
        lastTransfer = "\(model.name) · \(detail)"
    }

    fileprivate func progress(_ id: Int, bytes: Int64) {
        guard download?.taskIdentifier == id, state?.phase == .downloading else { return }
        state?.bytes = bytes
    }

    fileprivate func completed(_ id: Int, error: Error?) {
        guard download?.taskIdentifier == id, state?.phase == .downloading, let model = state?.model else { return }
        download = nil
        if let failure = error as NSError? {
            if let data = failure.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                try? data.write(to: resumePath(model), options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: resumePath(model))
            }
            fail(model, "Загрузка. \(failure.localizedDescription) [\(failure.domain) \(failure.code)]")
        } else {
            fail(model, "Загрузка завершилась без доступного временного файла. Повторите загрузку.")
        }
    }

    fileprivate func received(_ task: URLSessionDownloadTask, temporary: URL) {
        guard download?.taskIdentifier == task.taskIdentifier, let model = state?.model else { return }
        download = nil
        do {
            guard let http = task.response as? HTTPURLResponse else { throw ModelFailure.response }
            guard [200, 206].contains(http.statusCode) else {
                try? FileManager.default.removeItem(at: resumePath(model))
                fail(model, "Сервер весов вернул HTTP \(http.statusCode).")
                return
            }
            let candidate = stagingPath(model)
            // The temporary URL is only valid until the download delegate returns.
            try Self.move(temporary, to: candidate)
            checkAndInstall(candidate, model: model, recovering: false)
        } catch {
            try? FileManager.default.removeItem(at: resumePath(model))
            fail(model, "Не удалось сохранить файл загрузки в папку моделей. \(error.localizedDescription)")
        }
    }

    private func checkAndInstall(_ candidate: URL, model: ModelID, recovering: Bool) {
        state = Status(model: model, phase: .checking, bytes: model.size,
                       detail: recovering ? "Восстанавливаю загруженный ранее файл." : "")
        verification = Task {
            let destination = path(model)
            let inPlace = candidate.standardizedFileURL == destination.standardizedFileURL
            var completed = false
            defer {
                verification = nil
                if completed { recover() }
            }
            var verified = false
            let check = Task.detached(priority: .utility) { try Self.verify(candidate, model: model) }
            do {
                try await withTaskCancellationHandler {
                    try await check.value
                } onCancel: {
                    check.cancel()
                }
                try Task.checkCancellation()
                verified = true
                if !inPlace { try Self.move(candidate, to: destination) }
                try ModelFile.check(destination, model: model)
                let receipt = try Receipt(file: destination, model: model)
                try JSONEncoder().encode(receipt).write(to: receiptPath(model), options: .atomic)
                rejected.removeValue(forKey: model)
                try? FileManager.default.removeItem(at: resumePath(model))
                refresh()
                guard installed.contains(model) else {
                    throw ModelFile.Problem.unreadable(fileIssues[model] ?? "Не удалось подтвердить сохранение модели.")
                }
                lastTransfer = "\(model.name) · сохранено \(model.size) байт · SHA-256 совпадает"
                state = nil
                completed = true
            } catch is CancellationError {
                if !inPlace { try? FileManager.default.removeItem(at: candidate) }
            } catch {
                if !verified, !inPlace { try? FileManager.default.removeItem(at: candidate) }
                if inPlace, let modelError = error as? ModelFailure, case .digest = modelError,
                   let snapshot = try? Receipt(file: destination, model: model) {
                    rejected[model] = Rejection(receipt: snapshot, reason: error.localizedDescription)
                }
                try? FileManager.default.removeItem(at: resumePath(model))
                refresh()
                let phase = verified ? "Сохранение GGUF" : "Проверка GGUF"
                fail(model, "\(phase). \(error.localizedDescription)")
            }
        }
    }

    nonisolated private static func move(_ from: URL, to: URL) throws {
        let result = from.withUnsafeFileSystemRepresentation { source in
            to.withUnsafeFileSystemRepresentation { destination in
                guard let source, let destination else { return Int32(EINVAL) }
                return Darwin.rename(source, destination) == 0 ? 0 : errno
            }
        }
        if result == EXDEV {
            // Move across volumes via a file in the destination directory. Publish it atomically.
            let copy = to.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".copy")
            defer { try? FileManager.default.removeItem(at: copy) }
            try FileManager.default.copyItem(at: from, to: copy)
            try move(copy, to: to)
        } else if result != 0 {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(result))
        }
    }

    nonisolated private static func verify(_ file: URL, model: ModelID) throws {
        try ModelFile.check(file, model: model)
        let reader = try FileHandle(forReadingFrom: file)
        defer { try? reader.close() }
        var hash = SHA256()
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
