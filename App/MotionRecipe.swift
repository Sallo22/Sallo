import Foundation

struct MotionRecipe: Codable, Sendable {
    var schema: Int
    var width: Int
    var height: Int
    var fps: Int
    var duration: Double
    var background: String
    var layers: [Layer]

    struct Layer: Codable, Sendable {
        enum Element: String, Codable, Sendable { case text, rectangle, ellipse, image, particles, line }
        var type: Element
        var contents: String?
        var color: String
        var secondColor: String?
        var width: Double
        var height: Double
        var corner: Double?
        var keyframes: [Keyframe]
    }

    struct Keyframe: Codable, Sendable {
        enum Ease: String, Codable, Sendable { case linear, smooth, easeOut, easeIn }
        var time: Double
        var x: Double
        var y: Double
        var scale: Double
        var rotation: Double
        var opacity: Double
        var ease: Ease?

        static func mix(_ a: Keyframe, _ b: Keyframe, time: Double) -> Keyframe {
            let raw = min(1, max(0, (time - a.time) / max(0.0001, b.time - a.time)))
            let phase: Double
            switch b.ease ?? .smooth {
            case .linear: phase = raw
            case .smooth: phase = raw * raw * (3 - 2 * raw)
            case .easeIn: phase = raw * raw * raw
            case .easeOut: phase = 1 - pow(1 - raw, 3)
            }
            func lerp(_ first: Double, _ last: Double) -> Double { first + (last - first) * phase }
            return Keyframe(time: time, x: lerp(a.x, b.x), y: lerp(a.y, b.y), scale: lerp(a.scale, b.scale),
                            rotation: lerp(a.rotation, b.rotation), opacity: lerp(a.opacity, b.opacity))
        }
    }

    static func read(_ data: Data) throws -> Self {
        guard data.count <= 196_608 else { throw Failure.recipe }
        let recipe = try JSONDecoder().decode(Self.self, from: data)
        try recipe.validate()
        return recipe
    }

    func validate() throws {
        guard schema == 1, [720, 1080, 1280, 1920].contains(width),
              [720, 1080, 1280, 1920].contains(height),
              width * height <= 2_073_600, [24, 30].contains(fps),
              (1...24).contains(duration), Self.hex(background) != nil,
              (1...36).contains(layers.count) else { throw Failure.recipe }
        for layer in layers {
            guard Self.hex(layer.color) != nil,
                  layer.secondColor.map({ Self.hex($0) != nil }) ?? true,
                  (0.001...3).contains(layer.width), (0.001...3).contains(layer.height),
                  layer.corner.map({ (0...0.5).contains($0) }) ?? true,
                  (layer.contents?.count ?? 0) <= 260,
                  (1...64).contains(layer.keyframes.count) else { throw Failure.recipe }
            var previous = -1.0
            for key in layer.keyframes {
                guard (0...duration).contains(key.time), key.time > previous,
                      (-2...3).contains(key.x), (-2...3).contains(key.y),
                      (0.001...8).contains(key.scale), (-10_800...10_800).contains(key.rotation),
                      (0...1).contains(key.opacity) else { throw Failure.recipe }
                previous = key.time
            }
        }
    }

    static func hex(_ text: String) -> UInt32? {
        let number = text.hasPrefix("#") ? text.dropFirst() : text[...]
        return number.count == 6 ? UInt32(number, radix: 16) : nil
    }

    enum Failure: LocalizedError {
        case recipe, image, audio
        var errorDescription: String? {
            switch self {
            case .recipe: "Сцена не соответствует формату SALLO Motion v1. Проверьте размеры, слои и ключевые кадры."
            case .image: "В сцене есть слой image. Выберите изображение для этого слоя."
            case .audio: "В выбранном файле нет доступной аудиодорожки."
            }
        }
    }
}

extension MotionRecipe.Layer {
    func frame(at time: Double) -> MotionRecipe.Keyframe {
        let first = keyframes[0]
        guard time > first.time else { return first }
        guard let index = keyframes.firstIndex(where: { $0.time >= time }) else { return keyframes[keyframes.count - 1] }
        return .mix(keyframes[index - 1], keyframes[index], time: time)
    }
}
