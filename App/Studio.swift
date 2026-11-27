import AVFoundation
import SwiftUI
import UIKit

private enum StudioLook: String, CaseIterable, Identifiable, Sendable {
    case forest = "Лес", ember = "Янтарь", slate = "Сланец"
    var id: Self { self }

    var colors: (UIColor, UIColor, UIColor) {
        switch self {
        case .forest: (UIColor(red: 0.04, green: 0.12, blue: 0.09, alpha: 1),
                       UIColor(red: 0.22, green: 0.32, blue: 0.21, alpha: 1),
                       UIColor(red: 0.72, green: 0.79, blue: 0.62, alpha: 1))
        case .ember: (UIColor(red: 0.15, green: 0.075, blue: 0.06, alpha: 1),
                      UIColor(red: 0.44, green: 0.24, blue: 0.13, alpha: 1),
                      UIColor(red: 1, green: 0.75, blue: 0.54, alpha: 1))
        case .slate: (UIColor(red: 0.075, green: 0.105, blue: 0.15, alpha: 1),
                      UIColor(red: 0.23, green: 0.29, blue: 0.38, alpha: 1),
                      UIColor(red: 0.72, green: 0.81, blue: 0.94, alpha: 1))
        }
    }
}

private struct TitleComposition: Sendable {
    var title: String
    var subtitle: String
    var look: StudioLook
    var duration: Int
    var animation: Bool

    func draw(in context: CGContext, size: CGSize, progress: CGFloat) {
        let (bg, glow, accent) = look.colors
        let width = size.width
        let height = size.height
        let colors = [glow.cgColor, bg.cgColor] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])
        context.setFillColor(bg.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        if let gradient {
            context.drawRadialGradient(gradient,
                startCenter: CGPoint(x: width * 0.86, y: height * 0.23), startRadius: 0,
                endCenter: CGPoint(x: width * 0.68, y: height * 0.37), endRadius: height * 0.73,
                options: .drawsAfterEndLocation)
        }

        context.setStrokeColor(accent.withAlphaComponent(0.22).cgColor)
        context.setLineWidth(width * 0.002)
        let inset = width * 0.085
        context.stroke(CGRect(x: inset, y: inset, width: width - 2 * inset, height: height - 2 * inset))

        let visibility = animation ? min(1, progress * 5) : 1
        let offset = (1 - visibility) * height * 0.045
        let left = width * 0.142
        let anchor = height * 0.40 + offset
        context.setAlpha(visibility)
        context.setFillColor(accent.cgColor)
        context.fill(CGRect(x: left, y: anchor - height * 0.028, width: width * 0.16, height: height * 0.002))
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        let serif = UIFont.systemFont(ofSize: width * 0.087, weight: .semibold)
        let titleFont = serif.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: width * 0.087) } ?? serif
        (title as NSString).draw(with: CGRect(x: left, y: anchor, width: width * 0.716, height: height * 0.23),
                                 options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                 attributes: [.font: titleFont, .foregroundColor: UIColor(white: 0.97, alpha: 1)], context: nil)
        (subtitle as NSString).draw(with: CGRect(x: left, y: height * 0.70 + offset, width: width * 0.716, height: height * 0.15),
                                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                    attributes: [.font: UIFont.systemFont(ofSize: width * 0.044), .foregroundColor: accent], context: nil)
    }

    @MainActor
    func image(size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            draw(in: renderer.cgContext, size: size, progress: 1)
        }
    }
}

enum StudioExport {
    enum Failure: LocalizedError {
        case output
        var errorDescription: String? { "Не удалось записать медиафайл." }
    }

    fileprivate static func video(_ composition: TitleComposition, to output: URL) async throws {
        try await video(width: 720, height: 1280, fps: 24, duration: Double(composition.duration),
                        output: output, update: { _ in }) { context, size, fraction in
            composition.draw(in: context, size: size, progress: fraction)
        }
    }

    static func video(width: Int, height: Int, fps: Int, duration: Double, output: URL,
                      update: @Sendable (Double) -> Void,
                      draw: @escaping (CGContext, CGSize, CGFloat) throws -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: width * height * 5,
                                              AVVideoExpectedSourceFrameRateKey: fps]
        ])
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attributes)
        guard writer.canAdd(input) else { throw Failure.output }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.output }
        writer.startSession(atSourceTime: .zero)
        do {
            let frames = max(2, Int((duration * Double(fps)).rounded()))
            for index in 0..<frames {
                try Task.checkCancellation()
                let until = DispatchTime.now().uptimeNanoseconds + 5_000_000_000
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing, DispatchTime.now().uptimeNanoseconds < until else {
                        throw writer.error ?? Failure.output
                    }
                    try await Task.sleep(for: .milliseconds(10))
                }
                let fraction = CGFloat(index) / CGFloat(frames - 1)
                guard let pool = adaptor.pixelBufferPool else { throw Failure.output }
                let buffer = try autoreleasepool {
                    try drawFrame(pool: pool, width: width, height: height, fraction: fraction, draw: draw)
                }
                guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: Int32(fps))) else {
                    throw writer.error ?? Failure.output
                }
                if index % max(1, fps / 6) == 0 { update(Double(index + 1) / Double(frames)) }
            }
            writer.endSession(atSourceTime: CMTime(value: Int64(frames), timescale: Int32(fps)))
            input.markAsFinished()
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? Failure.output }
            update(1)
        } catch {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: output)
            throw error
        }
    }

    private static func drawFrame(pool: CVPixelBufferPool, width: Int, height: Int, fraction: CGFloat,
                                  draw: (CGContext, CGSize, CGFloat) throws -> Void) throws -> CVPixelBuffer {
        var frame: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &frame) == kCVReturnSuccess,
              let frame else { throw Failure.output }
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(frame), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(frame),
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info) else { throw Failure.output }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        try draw(context, CGSize(width: width, height: height), fraction)
        return frame
    }
}

struct Studio: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var title = ""
    @State private var subtitle = ""
    @State private var look: StudioLook = .forest
    @State private var seconds = 4
    @State private var output: URL?
    @State private var work: Task<Void, Never>?
    @State private var error: String?

    private var empty: Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var composition: TitleComposition {
        TitleComposition(title: String(title.prefix(75)), subtitle: String(subtitle.prefix(110)),
                         look: look, duration: seconds, animation: !reduceMotion)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !empty {
                    Image(uiImage: composition.image(size: CGSize(width: 288, height: 512)))
                        .resizable().aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 270).frame(maxWidth: .infinity)
                        .accessibilityLabel("Предпросмотр титра")
                        .listRowBackground(Color.clear)
                }
                Section("Титр") {
                    TextField("Заголовок", text: $title, axis: .vertical)
                    TextField("Подзаголовок", text: $subtitle, axis: .vertical)
                    Picker("Палитра", selection: $look) {
                        ForEach(StudioLook.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Stepper("Длительность видео: \(seconds) с", value: $seconds, in: 2...8)
                }
                Section("Экспорт") {
                    if let output {
                        ShareLink(item: output) { Label("Поделиться \(output.pathExtension.uppercased())", systemImage: "square.and.arrow.up") }
                    }
                    if work != nil {
                        ProgressView("Записываю видео…")
                        Button("Отменить запись") { work?.cancel() }
                    } else {
                        Button("Создать PNG", systemImage: "photo") { renderImage() }.disabled(empty)
                        Button("Создать MP4 · 720 × 1280", systemImage: "film") { renderVideo() }.disabled(empty)
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Студия титров")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .onDisappear { work?.cancel() }
        }
    }

    private func destination(_ suffix: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SALLO-\(UUID().uuidString).\(suffix)")
    }

    private func renderImage() {
        error = nil
        do {
            let file = destination("png")
            let image = composition.image(size: CGSize(width: 1080, height: 1920))
            guard let data = image.pngData() else { throw StudioExport.Failure.output }
            try data.write(to: file, options: .atomic)
            output = file
        } catch { self.error = error.localizedDescription }
    }

    private func renderVideo() {
        error = nil
        let recipe = composition
        let file = destination("mp4")
        work = Task {
            defer { work = nil }
            do {
                try await StudioExport.video(recipe, to: file)
                try Task.checkCancellation()
                output = file
            } catch is CancellationError {
                try? FileManager.default.removeItem(at: file)
            } catch { self.error = error.localizedDescription }
        }
    }
}
