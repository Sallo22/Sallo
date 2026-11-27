import CoreML
import CryptoKit
import ImageIO
import StableDiffusion
import SwiftUI
import UniformTypeIdentifiers
import UIKit
import ZIPFoundation

private enum DiffusionWeights {
    static let filename = "coreml-stable-diffusion-v1-5-palettized_split_einsum_v2_compiled.zip"
    static let revision = "04a6a0bdd66fb8da470c14e56d762343ef579d88"
    static let size: Int64 = 1_565_721_769
    static let sha256 = "49a6ac1f62e12a2b3e426730d686fa466e30cba11c03b85305775714fb9814ec"
    static let repository = URL(string: "https://huggingface.co/apple/coreml-stable-diffusion-v1-5-palettized")!
    static let supported: Bool = DeviceCapacity.ram >= 5_500_000_000

    enum Failure: LocalizedError {
        case archive, inference, filtered
        var errorDescription: String? {
            switch self {
            case .archive: "Пакет модели неполный или не прошёл проверку."
            case .inference: "Core ML не завершил генерацию изображения."
            case .filtered: "Результат скрыт встроенной проверкой изображений. Измените запрос."
            }
        }
    }

    static func ready(_ folder: URL) -> Bool {
        ["TextEncoder.mlmodelc", "Unet.mlmodelc", "VAEDecoder.mlmodelc", "SafetyChecker.mlmodelc", "merges.txt", "vocab.json"]
            .allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    static func install(to folder: URL, update: @escaping @Sendable (Double?, String) async -> Void) async throws {
        guard supported else { throw ModelFailure.memory }
        let parent = folder.deletingLastPathComponent()
        let fm = FileManager.default
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        guard DeviceCapacity.space(at: parent) > 3_950_000_000 else { throw ModelFailure.disk }
        let staging = parent.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        let request = URLRequest(url: repository.appendingPathComponent("resolve/\(revision)/\(filename)"), timeoutInterval: 90)
        let delegate = DiffusionDownloadProgress(update: update)
        let (temp, response) = try await URLSession.shared.download(for: request, delegate: delegate)
        defer { try? fm.removeItem(at: temp) }
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ModelFailure.response }
        let archive = staging.appendingPathComponent("weights.zip")
        try fm.moveItem(at: temp, to: archive)
        await update(nil, "Проверяю SHA‑256")
        try validate(archive)

        let unzipped = staging.appendingPathComponent("expanded", isDirectory: true)
        try fm.createDirectory(at: unzipped, withIntermediateDirectories: true)
        await update(nil, "Распаковываю Core ML")
        let progress = Progress(totalUnitCount: 0)
        try await withTaskCancellationHandler {
            try fm.unzipItem(at: archive, to: unzipped, progress: progress)
        } onCancel: {
            progress.cancel()
        }
        try Task.checkCancellation()
        let content = unzipped.appendingPathComponent(String(filename.dropLast(4)), isDirectory: true)
        guard ready(content) else { throw Failure.archive }
        if fm.fileExists(atPath: folder.path) {
            _ = try fm.replaceItemAt(folder, withItemAt: content)
        } else {
            try fm.moveItem(at: content, to: folder)
        }
    }

    private static func validate(_ archive: URL) throws {
        let bytes = try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard bytes.map(Int64.init) == size else { throw Failure.archive }
        let reader = try FileHandle(forReadingFrom: archive)
        defer { try? reader.close() }
        var hash = SHA256()
        while let chunk = try reader.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        let checksum = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard checksum == sha256 else { throw Failure.archive }
    }

    static func generate(prompt: String, seed: UInt32, steps: Int, folder: URL,
                         update: @escaping @Sendable (Int) -> Void) async throws -> URL {
        guard supported, DeviceCapacity.available > 1_450_000_000 else { throw ModelFailure.memory }
        guard ready(folder) else { throw Failure.archive }
        let hardware = ProcessInfo.processInfo
        let thermalLimit = ProcessInfo.ThermalState.serious.rawValue
        guard hardware.thermalState.rawValue < thermalLimit else { throw ModelFailure.thermal }
        try Task.checkCancellation()
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine
        let pipeline = try StableDiffusionPipeline(resourcesAt: folder, controlNet: [], configuration: config, reduceMemory: true)
        defer { pipeline.unloadResources() }
        guard pipeline.canSafetyCheck else { throw Failure.archive }
        var generation = StableDiffusionPipeline.Configuration(prompt: prompt)
        generation.stepCount = steps
        generation.seed = seed
        generation.schedulerType = .dpmSolverMultistepScheduler
        let images = try pipeline.generateImages(configuration: generation) { state in
            update(state.step + 1)
            return !Task.isCancelled && hardware.thermalState.rawValue < thermalLimit
        }
        try Task.checkCancellation()
        guard hardware.thermalState.rawValue < thermalLimit else { throw ModelFailure.thermal }
        guard let result = images.first else { throw Failure.inference }
        guard let image = result else { throw Failure.filtered }

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("SALLO-\(seed)-\(UUID().uuidString).png")
        guard let output = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw Failure.inference
        }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw Failure.inference }
        return file
    }
}

private final class DiffusionDownloadProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let update: @Sendable (Double?, String) async -> Void
    private let lock = NSLock()
    private var lastReport: Int64 = 0

    init(update: @escaping @Sendable (Double?, String) async -> Void) { self.update = update }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        lock.lock()
        let due = totalBytesWritten - lastReport >= 8_000_000
        if due { lastReport = totalBytesWritten }
        lock.unlock()
        if due {
            let fraction = min(1, Double(totalBytesWritten) / Double(DiffusionWeights.size))
            Task { await update(fraction, "Загрузка Core ML") }
        }
    }
}

struct ImageStudio: View {
    var initialPrompt = ""
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var prompt = ""
    @State private var seedText = ""
    @State private var steps = 20
    @State private var installed = false
    @State private var work: Task<Void, Never>?
    @State private var progress: Double?
    @State private var phase = ""
    @State private var result: URL?
    @State private var seed: UInt32?
    @State private var resultPrompt = ""
    @State private var savedResult = false
    @State private var error: String?
    @State private var deleteWeights = false
    @State private var job: UUID?

    private var folder: URL {
        session.models.folder.appendingPathComponent("Diffusion-1.5", isDirectory: true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Stable Diffusion 1.5 · Core ML") {
                    Text("512 × 512 · 6-битные веса · загрузка 1,57 ГБ")
                    Link("Модель и лицензия CreativeML Open RAIL-M", destination: DiffusionWeights.repository)
                    if installed {
                        LabeledContent("Веса", value: "Установлены")
                        Button("Удалить веса", role: .destructive) { deleteWeights = true }.disabled(work != nil)
                    } else {
                        Button("Загрузить модель", systemImage: "arrow.down.circle", action: install)
                            .disabled(work != nil || !DiffusionWeights.supported)
                    }
                    if !DiffusionWeights.supported {
                        Text("Для этой модели требуется iPhone с 6 ГБ памяти или больше.")
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Изображение") {
                    TextField("Описание сцены, лучше на английском", text: $prompt, axis: .vertical)
                        .lineLimit(2...6)
                    TextField("Seed (необязательно)", text: $seedText).keyboardType(.numberPad)
                    Stepper("Шаги: \(steps)", value: $steps, in: 12...32, step: 4)
                    Button("Сгенерировать PNG", systemImage: "wand.and.stars", action: generate)
                        .disabled(!installed || work != nil || session.isComputing ||
                                  prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if work != nil {
                    Section {
                        if let progress { ProgressView(phase, value: progress) }
                        else { ProgressView(phase) }
                        Button("Отменить", role: .cancel) { work?.cancel() }
                    }
                }
                if let result, let image = UIImage(contentsOfFile: result.path) {
                    Section("Результат") {
                        Image(uiImage: image).resizable().scaledToFit()
                            .accessibilityLabel("Изображение, созданное локально")
                        if let seed { LabeledContent("Seed", value: String(seed)) }
                        ShareLink(item: result) { Label("Поделиться PNG", systemImage: "square.and.arrow.up") }
                        Button(savedResult ? "Сохранено в материалах" : "Сохранить в материалах", systemImage: "folder.badge.plus") {
                            do {
                                try session.saveResult(result, text: "Stable Diffusion 1.5 · seed \(seed ?? 0)\n\(resultPrompt)")
                                savedResult = true
                            } catch { self.error = error.localizedDescription }
                        }
                        .disabled(savedResult || session.project.archived)
                    }
                }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .navigationTitle("Генерация изображений")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .onAppear {
                installed = DiffusionWeights.ready(folder)
                if prompt.isEmpty { prompt = String(initialPrompt.prefix(400)) }
            }
            .onDisappear { work?.cancel() }
            .onChange(of: scenePhase) { _, value in if value == .background { work?.cancel() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                if work != nil && installed {
                    error = "Генерация остановлена для освобождения памяти."
                    work?.cancel()
                }
            }
            .confirmationDialog("Удалить скачанную модель?", isPresented: $deleteWeights, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    do { try FileManager.default.removeItem(at: folder); installed = false }
                    catch { self.error = error.localizedDescription }
                }
            }
        }
    }

    private func begin(_ title: String) -> UUID {
        let id = UUID()
        job = id
        error = nil
        progress = nil
        phase = title
        return id
    }

    private func finish() {
        job = nil
        work = nil
        progress = nil
    }

    private func install() {
        let directory = folder
        let id = begin("Загрузка Core ML")
        work = Task {
            defer { finish() }
            do {
                try await DiffusionWeights.install(to: directory) { progress, value in
                    await MainActor.run {
                        guard job == id, phase == "Загрузка Core ML" || value != "Загрузка Core ML" else { return }
                        self.progress = progress
                        phase = value
                    }
                }
                installed = true
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    private func generate() {
        let input = String(prompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard seedText.isEmpty || UInt32(seedText) != nil else {
            error = "Seed должен быть целым числом от 0 до 4 294 967 295."
            return
        }
        let value = UInt32(seedText) ?? UInt32.random(in: UInt32.min...UInt32.max)
        let stepCount = steps
        let directory = folder
        let id = begin("Подготовка модели")
        work = Task {
            defer { finish() }
            guard await session.beginMediaCompute() else {
                error = "Дождитесь завершения другой задачи SALLO."
                return
            }
            defer { session.endMediaCompute() }
            do {
                let output = try await DiffusionWeights.generate(prompt: input, seed: value, steps: stepCount,
                                                                  folder: directory) { completed in
                    Task { @MainActor in
                        guard job == id else { return }
                        progress = Double(completed) / Double(stepCount)
                        phase = completed < stepCount ? "Шаг \(completed) из \(stepCount)" : "Декодирую изображение"
                    }
                }
                result = output
                resultPrompt = input
                savedResult = false
                seed = value
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
