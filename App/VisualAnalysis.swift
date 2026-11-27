import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

enum VisualAnalysis {
    static func thumbnail(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { throw MaterialFailure.unsupported }
        return image
    }

    static func describe(_ image: CGImage) throws -> String {
        try Task.checkCancellation()
        let handler = VNImageRequestHandler(cgImage: image)
        let classes = VNClassifyImageRequest()
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.automaticallyDetectsLanguage = true
        let people = VNDetectHumanRectanglesRequest()
        people.upperBodyOnly = false
        try handler.perform([classes, text, people])

        var findings = ["Размер кадра: \(image.width) × \(image.height)."]
        let labels = (classes.results ?? []).filter { $0.confidence >= 0.18 }.prefix(5)
        if !labels.isEmpty {
            let observations = labels.map { "\($0.identifier) (\(Int($0.confidence * 100))%)" }
            findings.append("Классификация Vision: " + observations.joined(separator: ", ") + ".")
        }
        let figures = (people.results ?? []).filter { $0.confidence > 0.6 }
        if !figures.isEmpty {
            findings.append("Распознано силуэтов людей: \(figures.count).")
        }
        let lines = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        if !lines.isEmpty {
            findings.append("Текст в кадре:\n" + String(lines.joined(separator: "\n").prefix(4000)))
        }
        if findings.count == 1 { findings.append("Vision не выделила классы, текст или силуэты выше порога уверенности.") }
        return findings.joined(separator: "\n")
    }
}

struct VisionWeights: Sendable {
    let model: URL
    let projector: URL
    let compute: ComputeMode
}

final class LocalVision {
    private let model: OpaquePointer
    private let stop: Cancellation

    init(weights: VisionWeights, stop: Cancellation) throws {
        try DeviceCapacity.guardInference(.vision)
        guard DeviceCapacity.available > 800_000_000 else { throw ModelFailure.memory }
        let handle = weights.model.withUnsafeFileSystemRepresentation { path in
            weights.projector.withUnsafeFileSystemRepresentation {
                sallo_vision_open(path, $0, weights.compute == .metal ? 1 : 0, stop.pointer)
            }
        }
        guard let handle else { throw ModelFailure.inference }
        model = handle
        self.stop = stop
    }

    deinit { sallo_vision_close(model) }

    func caption(_ image: CGImage) throws -> String {
        try Task.checkCancellation()
        let factor = min(1, 500 / Double(max(image.width, image.height)))
        let width = max(1, Int(Double(image.width) * factor))
        let height = max(1, Int(Double(image.height) * factor))
        guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw MaterialFailure.unsupported }
        canvas.interpolationQuality = .high
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raster = canvas.makeImage() else { throw MaterialFailure.unsupported }
        let buffer = NSMutableData()
        guard let jpeg = CGImageDestinationCreateWithData(buffer as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw MaterialFailure.unsupported }
        CGImageDestinationAddImage(jpeg, raster, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(jpeg) else { throw MaterialFailure.unsupported }
        let output = NSMutableData()
        let target = Unmanaged.passUnretained(output).toOpaque()
        let status = sallo_vision_caption(model, buffer.bytes.assumingMemoryBound(to: UInt8.self), buffer.length,
                                          stop.pointer, { bytes, count, context in
            guard let bytes, let context else { return }
            Unmanaged<NSMutableData>.fromOpaque(context).takeUnretainedValue().append(bytes, length: Int(count))
        }, target)
        if status == SALLO_CANCELLED { throw CancellationError() }
        guard status == SALLO_OK else { throw ModelFailure.inference }
        let caption = String(decoding: output as Data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !caption.isEmpty else { throw ModelFailure.noOutput }
        if let end = caption.lastIndex(where: { ".!?".contains($0) }), caption.distance(from: caption.startIndex, to: end) >= 24 {
            return String(caption[...end])
        }
        return caption
    }
}
