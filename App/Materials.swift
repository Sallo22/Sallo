import AVFoundation
import Combine
import Foundation
import PDFKit
import Speech
import UniformTypeIdentifiers
import UIKit
import Vision

enum MaterialFailure: LocalizedError {
    case size, unsupported, empty, speech, permission, duration, videoLength
    var errorDescription: String? {
        switch self {
        case .size: "Лимит видео — 180 МБ. Для остальных форматов — 25 МБ."
        case .unsupported: "Этот формат материала пока не поддерживается."
        case .empty: "В файле не удалось найти доступный текст."
        case .speech: "Для выбранного языка недоступно локальное распознавание речи."
        case .permission: "Разрешите доступ к распознаванию речи и микрофону в настройках iOS."
        case .duration: "Распознавание звука поддерживает записи до одной минуты."
        case .videoLength: "Для анализа выберите видео длиной до 15 минут."
        }
    }
}

enum Materials {
    static func add(_ source: URL, directory: URL, vision: VisionWeights? = nil) async throws -> Knowledge {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let info = try source.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey, .isRegularFileKey])
        let type = info.contentType ?? UTType(filenameExtension: source.pathExtension)
        let limit = type?.conforms(to: .movie) == true ? 180_000_000 : 25_000_000
        guard info.isRegularFile == true, let size = info.fileSize, size <= limit else {
            throw MaterialFailure.size
        }
        let original = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(source.pathExtension)
        try FileManager.default.copyItem(at: source, to: original)
        do {
            let text: String
            if type?.conforms(to: .pdf) == true {
                text = try extractPDF(original)
            } else if type?.conforms(to: .image) == true {
                let image = try VisualAnalysis.thumbnail(original)
                let details = try VisualAnalysis.describe(image)
                text = try await withVision(vision) { model in
                    guard let model else { return details }
                    let summary = try caption(image, using: model)
                    return details + "\n" + summary
                }
            } else if type?.conforms(to: .movie) == true {
                text = try await withVision(vision) { model in
                    try await extractVideo(original, model: model)
                }
            } else if type?.conforms(to: .audio) == true {
                text = try await LocalSpeech.transcribe(original)
            } else if type?.conforms(to: .text) == true ||
                        ["swift", "py", "js", "ts", "cpp", "h", "md", "json", "csv", "log"].contains(source.pathExtension.lowercased()) {
                let file = try FileHandle(forReadingFrom: original)
                defer { try? file.close() }
                let data = try file.read(upToCount: 500_000) ?? Data()
                text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? ""
            } else {
                throw MaterialFailure.unsupported
            }
            try Task.checkCancellation()
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MaterialFailure.empty }
            return Knowledge(source: source.lastPathComponent, text: String(text.prefix(120_000)),
                             kind: .document, filename: original.lastPathComponent)
        } catch {
            try? FileManager.default.removeItem(at: original)
            throw error
        }
    }

    private static func extractPDF(_ url: URL) throws -> String {
        guard let pdf = PDFDocument(url: url) else { throw MaterialFailure.unsupported }
        var text = ""
        for index in 0..<min(pdf.pageCount, 180) {
            try Task.checkCancellation()
            guard let page = pdf.page(at: index) else { continue }
            var value = page.string ?? ""
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, index < 12 {
                let preview = page.thumbnail(of: CGSize(width: 1280, height: 1280), for: .mediaBox)
                if let cgImage = preview.cgImage {
                    value = (try? ocr(VNImageRequestHandler(cgImage: cgImage))) ?? ""
                }
            }
            text += "[Страница \(index + 1)]\n\(value)\n"
            if text.count >= 120_000 { break }
        }
        guard text.rangeOfCharacter(from: .letters) != nil else { throw MaterialFailure.empty }
        let content = text.split(separator: "\n").contains { !$0.hasPrefix("[Страница ") }
        return content ? text : ""
    }

    private static func ocr(_ handler: VNImageRequestHandler) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    private static func withVision<T>(_ weights: VisionWeights?, perform: (LocalVision?) async throws -> T) async throws -> T {
        guard let weights, let stop = Cancellation() else { return try await perform(nil) }
        return try await withTaskCancellationHandler {
            let model = try? LocalVision(weights: weights, stop: stop)
            try Task.checkCancellation()
            return try await perform(model)
        } onCancel: {
            stop.stop()
        }
    }

    private static func caption(_ image: CGImage, using model: LocalVision) throws -> String {
        do {
            return "Описание SmolVLM: " + (try model.caption(image))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return "SmolVLM не завершила анализ кадра. Доступны результаты Vision."
        }
    }

    private static func extractVideo(_ url: URL, model: LocalVision?) async throws -> String {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw MaterialFailure.empty }
        guard duration <= 900 else { throw MaterialFailure.videoLength }
        let frames = AVAssetImageGenerator(asset: asset)
        frames.appliesPreferredTrackTransform = true
        frames.maximumSize = CGSize(width: 1280, height: 1280)
        frames.requestedTimeToleranceBefore = CMTime(seconds: 0.4, preferredTimescale: 600)
        frames.requestedTimeToleranceAfter = CMTime(seconds: 0.4, preferredTimescale: 600)
        var segments = ["[Видео: \(Int(duration.rounded())) с] Результаты выборочного анализа кадров."]
        let count = min(12, max(3, Int(duration / 6) + 2))
        var lastTimestamp: Int64?
        for index in 0..<count {
            try Task.checkCancellation()
            let target = duration * (Double(index) + 0.5) / Double(count)
            let time = CMTime(seconds: target, preferredTimescale: 600)
            let (frame, actualTime) = try await frames.image(at: time)
            let timestamp = CMTimeConvertScale(actualTime, timescale: 100, method: .default).value
            if lastTimestamp == timestamp { continue }
            lastTimestamp = timestamp
            var latest = try VisualAnalysis.describe(frame)
            if let model, [0, count / 2, count - 1].contains(index) {
                latest += "\n" + (try caption(frame, using: model))
            }
            segments.append("[Кадр \(String(format: "%.2f", Double(timestamp) / 100)) с]\n\(latest)")
        }
        if duration <= 60, let spoken = try? await LocalSpeech.transcribe(url), !spoken.isEmpty {
            segments.append("[Расшифровка]\n\(spoken)")
        }
        guard segments.count > 1 else { throw MaterialFailure.empty }
        return segments.joined(separator: "\n\n")
    }
}

enum LocalSpeech {
    static func authorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    static func transcribe(_ url: URL) async throws -> String {
        let seconds = try await AVURLAsset(url: url).load(.duration).seconds
        guard seconds.isFinite, seconds > 0, seconds <= 60 else { throw MaterialFailure.duration }
        guard await authorization() else { throw MaterialFailure.permission }
        guard let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition else {
            throw MaterialFailure.speech
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        let task = RecognitionTask()
        let results = AsyncThrowingStream<String, Error> { continuation in
            continuation.onTermination = { _ in task.cancel() }
            task.set(recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    continuation.yield(result.bestTranscription.formattedString)
                    continuation.finish()
                } else if let error {
                    continuation.finish(throwing: error)
                }
            })
        }
        return try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                for try await result in results { return result }
                throw CancellationError()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(45))
                throw URLError(.timedOut)
            }
            defer { group.cancelAll(); task.cancel() }
            guard let text = try await group.next() else { throw MaterialFailure.empty }
            return text
        }
    }

    private final class RecognitionTask: @unchecked Sendable {
        private let lock = NSLock()
        private var task: SFSpeechRecognitionTask?
        private var cancelled = false

        func set(_ value: SFSpeechRecognitionTask) {
            lock.lock()
            let stop = cancelled
            if !stop { task = value }
            lock.unlock()
            if stop { value.cancel() }
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let current = task
            task = nil
            lock.unlock()
            current?.cancel()
        }
    }
}

@MainActor
final class VoiceInput: ObservableObject {
    @Published private(set) var recording = false
    private let audio = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var timeout: Task<Void, Never>?
    private var startID: UUID?
    private var hasTap = false
    private var usingSession = false

    func start(update: @escaping (String) -> Void, failed: @escaping (Error) -> Void) async {
        guard startID == nil else { return }
        let id = UUID()
        startID = id
        do {
            let speechAllowed = await LocalSpeech.authorization()
            guard startID == id else { return }
            guard speechAllowed, await AVAudioApplication.requestRecordPermission() else {
                throw MaterialFailure.permission
            }
            guard startID == id else { return }
            guard let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition else {
                throw MaterialFailure.speech
            }
            self.recognizer = recognizer
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            usingSession = true
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal ?? false
                Task { @MainActor in
                    guard self?.startID == id else { return }
                    if let text { update(text) }
                    if final || error != nil {
                        self?.stop()
                        if let error, !final { failed(error) }
                    }
                }
            }
            let node = audio.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else { throw MaterialFailure.speech }
            node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            hasTap = true
            audio.prepare()
            try audio.start()
            recording = true
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(55))
                if !Task.isCancelled { self?.stop() }
            }
        } catch {
            if startID == id { stop(); failed(error) }
        }
    }

    func stop() {
        startID = nil
        timeout?.cancel()
        timeout = nil
        if audio.isRunning { audio.stop() }
        if hasTap { audio.inputNode.removeTap(onBus: 0); hasTap = false }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        recognizer = nil
        recording = false
        if usingSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            usingSession = false
        }
    }
}
