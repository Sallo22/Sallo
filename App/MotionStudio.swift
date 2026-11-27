import AVFoundation
import AVKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import UIKit

private struct MotionRenderer: @unchecked Sendable {
    let recipe: MotionRecipe
    let image: UIImage?

    func render(_ context: CGContext, size: CGSize, fraction: CGFloat) throws {
        let time = Double(fraction) * recipe.duration
        context.setFillColor(Self.color(recipe.background).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        for layer in recipe.layers {
            let key = layer.frame(at: time)
            guard key.opacity > 0.001 else { continue }
            let width = CGFloat(layer.width) * size.width
            let height = CGFloat(layer.height) * size.height
            let bounds = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
            context.saveGState()
            context.setAlpha(CGFloat(key.opacity))
            context.translateBy(x: CGFloat(key.x) * size.width, y: CGFloat(key.y) * size.height)
            context.rotate(by: CGFloat(key.rotation) * .pi / 180)
            context.scaleBy(x: CGFloat(key.scale), y: CGFloat(key.scale))
            draw(layer, bounds: bounds, time: time, in: context)
            context.restoreGState()
        }
    }

    private func draw(_ layer: MotionRecipe.Layer, bounds: CGRect, time: Double, in context: CGContext) {
        let color = Self.color(layer.color)
        switch layer.type {
        case .rectangle, .ellipse, .line:
            let shape: CGPath
            if layer.type == .ellipse {
                shape = CGPath(ellipseIn: bounds, transform: nil)
            } else {
                let corner = min(bounds.width, bounds.height) * CGFloat(layer.corner ?? 0)
                shape = CGPath(roundedRect: bounds, cornerWidth: corner, cornerHeight: corner, transform: nil)
            }
            if let second = layer.secondColor,
               let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [color.cgColor, Self.color(second).cgColor] as CFArray, locations: [0, 1]) {
                context.addPath(shape)
                context.clip()
                context.drawLinearGradient(gradient, start: bounds.origin,
                                           end: CGPoint(x: bounds.maxX, y: bounds.maxY), options: [])
            } else {
                context.setFillColor(color.cgColor)
                context.addPath(shape)
                context.fillPath()
            }
        case .image:
            guard let image, image.size.width > 0, image.size.height > 0 else { return }
            context.clip(to: bounds)
            let factor = max(bounds.width / image.size.width, bounds.height / image.size.height)
            let rect = CGRect(x: -image.size.width * factor / 2, y: -image.size.height * factor / 2,
                              width: image.size.width * factor, height: image.size.height * factor)
            UIGraphicsPushContext(context)
            image.draw(in: rect)
            UIGraphicsPopContext()
        case .text:
            let text = (layer.contents ?? "") as NSString
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail
            let base = UIFont.systemFont(ofSize: bounds.height * 0.78, weight: .semibold)
            let font = layer.contents?.uppercased() == "SALLO"
                ? (base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: base.pointSize) } ?? base)
                : base
            UIGraphicsPushContext(context)
            text.draw(with: bounds, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                      attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph], context: nil)
            UIGraphicsPopContext()
        case .particles:
            for seed in 1...72 {
                let horizontal = Double((seed * 7919) % 997) / 997
                let initial = Double((seed * 2017) % 991) / 991
                let vertical = (initial + time * (0.019 + Double(seed % 5) * 0.005))
                    .truncatingRemainder(dividingBy: 1)
                let drift = sin(time * 0.4 + Double(seed)) * 0.028
                let dot = max(1, bounds.width * CGFloat(0.001 + Double(seed % 7) * 0.00055))
                let x = bounds.minX + CGFloat(horizontal + drift) * bounds.width
                let y = bounds.maxY - CGFloat(vertical) * bounds.height
                context.setFillColor(color.withAlphaComponent(CGFloat(0.10 + Double(seed % 5) * 0.16)).cgColor)
                context.fillEllipse(in: CGRect(x: x, y: y, width: dot, height: dot))
            }
        }
    }

    private static func color(_ value: String) -> UIColor {
        let hex = MotionRecipe.hex(value) ?? 0
        return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                       blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    func still() -> UIImage {
        let size = CGSize(width: 270, height: 270 * CGFloat(recipe.height) / CGFloat(recipe.width))
        return UIGraphicsImageRenderer(size: size).image { frame in
            try? render(frame.cgContext, size: size, fraction: 0.48)
        }
    }
}

private enum MotionAudio {
    static func mux(video: URL, audio: URL, to output: URL) async throws {
        let picture = AVURLAsset(url: video)
        let sound = AVURLAsset(url: audio)
        let length = try await picture.load(.duration)
        let audioLength = try await sound.load(.duration)
        guard let sourceVideo = try await picture.loadTracks(withMediaType: .video).first,
              let sourceAudio = try await sound.loadTracks(withMediaType: .audio).first,
              audioLength.seconds.isFinite, audioLength.seconds > 0 else { throw MotionRecipe.Failure.audio }
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw StudioExport.Failure.output }
        try videoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: sourceVideo, at: .zero)
        let playTime = CMTimeMinimum(length, audioLength)
        try audioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: playTime), of: sourceAudio, at: .zero)
        let parameters = AVMutableAudioMixInputParameters(track: audioTrack)
        let fade = CMTimeMinimum(CMTime(value: 1, timescale: 4), CMTimeMultiplyByFloat64(playTime, multiplier: 0.3))
        parameters.setVolumeRamp(fromStartVolume: 0, toEndVolume: 0.8,
                                 timeRange: CMTimeRange(start: .zero, duration: fade))
        parameters.setVolumeRamp(fromStartVolume: 0.8, toEndVolume: 0,
                                 timeRange: CMTimeRange(start: playTime - fade, duration: fade))
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw StudioExport.Failure.output
        }
        export.audioMix = mix
        export.outputURL = output
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                export.exportAsynchronously { done.resume() }
            }
        } onCancel: {
            export.cancelExport()
        }
        try Task.checkCancellation()
        guard export.status == .completed else { throw export.error ?? StudioExport.Failure.output }
    }
}

struct MotionStudio: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var recipe: MotionRecipe?
    @State private var name = ""
    @State private var poster: UIImage?
    @State private var image: UIImage?
    @State private var imageName: String?
    @State private var soundtrack: URL?
    @State private var soundtrackName: String?
    @State private var format: ImportKind = .recipe
    @State private var importing = false
    @State private var output: URL?
    @State private var player: AVPlayer?
    @State private var work: Task<Void, Never>?
    @State private var progress: Double = 0
    @State private var error: String?
    @State private var showTitles = false
    @State private var savedResult = false

    private enum ImportKind {
        case recipe, image, audio
        var types: [UTType] {
            switch self {
            case .recipe: [.json]
            case .image: [.image]
            case .audio: [.audio, .movie]
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let player {
                    VideoPlayer(player: player).frame(minHeight: 230)
                        .accessibilityLabel("Воспроизвести готовый ролик")
                } else if let poster {
                    Image(uiImage: poster).resizable().scaledToFit().frame(maxHeight: 240)
                        .frame(maxWidth: .infinity).accessibilityLabel("Кадр из сцены")
                }
                Section("Сцена") {
                    if let recipe {
                        LabeledContent(name, value: "\(recipe.width) × \(recipe.height) · \(recipe.fps) fps")
                        Text("\(recipe.layers.count) слоёв · \(recipe.duration, specifier: "%.1f") с")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Открыть сцену JSON", systemImage: "doc.badge.plus") { pick(.recipe) }
                    Button("Открыть пример SALLO", systemImage: "sparkles", action: example)
                    if let url = Bundle.main.url(forResource: "ForestMotion.sallo-motion", withExtension: "json") {
                        ShareLink(item: url) { Label("Поделиться кодом примера", systemImage: "square.and.arrow.up") }
                    }
                }.disabled(work != nil)
                Section("Материалы") {
                    Button(imageName ?? "Выбрать изображение для слоёв", systemImage: "photo") { pick(.image) }
                    Button(soundtrackName ?? "Добавить аудиодорожку", systemImage: "music.note") { pick(.audio) }
                    if soundtrack != nil {
                        Button("Убрать аудиодорожку", role: .destructive, action: clearAudio)
                    }
                }.disabled(work != nil)
                Section("Экспорт") {
                    if work != nil {
                        ProgressView("Запись кадров", value: progress)
                        Button("Остановить запись", role: .cancel) { work?.cancel() }
                    } else {
                        Button("Создать MP4", systemImage: "film", action: generate).disabled(recipe == nil || session.isComputing)
                    }
                    if let output {
                        ShareLink(item: output) { Label("Сохранить или поделиться MP4", systemImage: "square.and.arrow.up") }
                        Button(savedResult ? "Сохранено в материалах" : "Сохранить в материалах", systemImage: "folder.badge.plus") {
                            do {
                                try session.saveResult(output, text: "Видеосцена: \(name). SALLO Motion v1.")
                                savedResult = true
                            } catch { self.error = error.localizedDescription }
                        }
                        .disabled(savedResult || session.project.archived)
                    }
                    Button("Быстрые титры", systemImage: "textformat") { showTitles = true }.disabled(work != nil)
                }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .navigationTitle("Видеостудия")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .onAppear { if recipe == nil { example() } }
            .onDisappear { player?.pause() }
            .onChange(of: scenePhase) { _, next in if next == .background { work?.cancel() } }
            .sheet(isPresented: $showTitles) { Studio() }
            .fileImporter(isPresented: $importing, allowedContentTypes: format.types) { result in
                do { try load(result.get(), as: format) }
                catch { self.error = error.localizedDescription }
            }
        }
    }

    private func pick(_ kind: ImportKind) {
        format = kind
        importing = true
    }

    private func example() {
        guard let url = Bundle.main.url(forResource: "ForestMotion.sallo-motion", withExtension: "json") else {
            error = MotionRecipe.Failure.recipe.localizedDescription
            return
        }
        do {
            image = UIImage(named: "Forest")
            imageName = "Лес SALLO"
            try load(url, as: .recipe)
            name = "Свет сквозь туман"
        } catch { self.error = error.localizedDescription }
    }

    private func load(_ url: URL, as kind: ImportKind) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        error = nil
        switch kind {
        case .recipe:
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            recipe = try MotionRecipe.read(try handle.read(upToCount: 196_609) ?? Data())
            name = url.deletingPathExtension().deletingPathExtension().lastPathComponent
            resetPreview()
        case .image:
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2048
                  ] as CFDictionary) else { throw MotionRecipe.Failure.image }
            image = UIImage(cgImage: thumbnail)
            imageName = url.lastPathComponent
            resetPreview()
        case .audio:
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard (1...70_000_000).contains(size) else { throw MotionRecipe.Failure.audio }
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(url.pathExtension)
            try FileManager.default.copyItem(at: url, to: copy)
            clearAudio()
            soundtrack = copy
            soundtrackName = url.lastPathComponent
        }
    }

    private func resetPreview() {
        player?.pause()
        player = nil
        output = nil
        poster = recipe.map { MotionRenderer(recipe: $0, image: image).still() }
    }

    private func clearAudio() {
        if let soundtrack { try? FileManager.default.removeItem(at: soundtrack) }
        soundtrack = nil
        soundtrackName = nil
    }

    private func generate() {
        guard let recipe else { return }
        if recipe.layers.contains(where: { $0.type == .image }) && image == nil {
            error = MotionRecipe.Failure.image.localizedDescription
            return
        }
        let renderer = MotionRenderer(recipe: recipe, image: image)
        let audio = soundtrack
        let temp = FileManager.default.temporaryDirectory
        let video = temp.appendingPathComponent("SALLO-\(UUID().uuidString).mp4")
        let intermediate = audio == nil ? video : temp.appendingPathComponent("SALLO-\(UUID().uuidString).mp4")
        error = nil
        progress = 0
        work = Task {
            defer { work = nil }
            guard await session.beginMediaCompute() else {
                error = "Дождитесь завершения другой задачи SALLO."
                return
            }
            defer { session.endMediaCompute() }
            do {
                try await StudioExport.video(width: recipe.width, height: recipe.height, fps: recipe.fps,
                                             duration: recipe.duration, output: intermediate, update: { value in
                    Task { @MainActor in if work != nil { progress = audio == nil ? value : value * 0.92 } }
                }, draw: renderer.render)
                if let audio {
                    defer { try? FileManager.default.removeItem(at: intermediate) }
                    try await MotionAudio.mux(video: intermediate, audio: audio, to: video)
                }
                try Task.checkCancellation()
                output = video
                savedResult = false
                player?.pause()
                player = AVPlayer(url: video)
            } catch {
                try? FileManager.default.removeItem(at: intermediate)
                try? FileManager.default.removeItem(at: video)
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
