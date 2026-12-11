import SceneKit
import UIKit

struct FrameSample {
    let fps: Double
    let slowFrames: Int
}

final class SceneFrameMonitor: NSObject, SCNSceneRendererDelegate {
    private let lock = NSLock()
    private var firstFrame: (() -> Void)?
    private var previous: CFTimeInterval?
    private var intervals = 0
    private var elapsed: CFTimeInterval = 0
    private var slow = 0

    init(firstFrame: @escaping () -> Void) { self.firstFrame = firstFrame }

    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        let now = CACurrentMediaTime()
        lock.lock()
        let reveal = firstFrame
        firstFrame = nil
        if let previous {
            let delta = now - previous
            if delta < 3 {
                elapsed += delta
                intervals += 1
                if delta > 0.135 { slow += 3 }
                else if delta > 0.044 { slow += 1 }
            }
        }
        previous = now
        lock.unlock()
        reveal?()
    }

    func sample() -> FrameSample? {
        lock.lock()
        defer { lock.unlock() }
        guard elapsed >= 1.4 else { return nil }
        let reading = FrameSample(fps: Double(intervals) / elapsed, slowFrames: slow)
        elapsed = 0
        intervals = 0
        slow = 0
        return reading
    }
}

enum SceneQuality: String, CaseIterable {
    case automatic, fast, detailed

    var title: String {
        switch self {
        case .automatic: "Авто"
        case .fast: "Быстрее"
        case .detailed: "Детализация"
        }
    }

    var initialScale: CGFloat {
        switch self {
        case .automatic: 1.00
        case .fast: 0.90
        case .detailed: 1.68
        }
    }
}

@MainActor
enum RailSurface: String, CaseIterable {
    case boards, concrete, steel, snow, ballast, fabric, needles, ice, sky, saltSteel

    private static let normalMaps: [RailSurface: UIImage] = Dictionary(uniqueKeysWithValues: allCases.compactMap { surface in
        guard let path = Bundle.main.path(forResource: surface.rawValue + "-normal", ofType: "png", inDirectory: "Materials"),
              let picture = UIImage(contentsOfFile: path) else { return nil }
        return (surface, picture)
    })

    private static let maps: [RailSurface: UIImage] = Dictionary(uniqueKeysWithValues: allCases.compactMap { surface in
        guard let path = Bundle.main.path(forResource: surface.rawValue, ofType: "jpg", inDirectory: "Materials"),
              let picture = UIImage(contentsOfFile: path) else { return nil }
        return (surface, picture)
    })

    var image: UIImage? { Self.maps[self] }

    func material(tint: Int, repeatU: Float = 1, repeatV: Float = 1, shiny: Bool = false,
                  relief: Bool = false) -> SCNMaterial {
        let material = railMaterial(tint)
        if let image = Self.maps[self] {
            material.diffuse.contents = image
            material.diffuse.wrapS = .mirror
            material.diffuse.wrapT = .mirror
            material.diffuse.contentsTransform = SCNMatrix4MakeScale(repeatU, repeatV, 1)
            material.diffuse.mipFilter = .linear
            material.diffuse.maxAnisotropy = 3
            material.multiply.contents = railColor(tint)
        }
        if relief, let normal = Self.normalMaps[self] {
            material.normal.contents = normal
            material.normal.wrapS = .mirror
            material.normal.wrapT = .mirror
            material.normal.contentsTransform = SCNMatrix4MakeScale(repeatU, repeatV, 1)
            material.normal.mipFilter = .linear
            material.normal.intensity = 0.63
            material.lightingModel = .blinn
        }
        if shiny {
            material.lightingModel = .blinn
            material.specular.contents = railColor(0x415159)
            material.shininess = 28
        }
        return material
    }
}
