import SceneKit
import UIKit
import simd

@MainActor
final class SignalEffects {
    enum Outcome {
        case missed, mark, pane, reaction

        var status: String {
            switch self {
            case .missed: "Сигнальный заряд"
            case .mark: "Отметка на поверхности"
            case .pane: "Стекло разбилось"
            case .reaction: "Персонаж упал"
            }
        }

        var complaint: Bool { self == .pane || self == .reaction }
    }

    private let parent: SCNNode
    private let red = railMaterial(0xBE4D38, rough: 0.79, light: 0x692C1F)
    private let frost = railMaterial(0xA8CFD8, rough: 0.21, light: 0x406575)
    private var marks: [SCNNode] = []
    private var broken: [SCNNode] = []
    private var reactions: [SCNNode] = []

    init(parent: SCNNode) { self.parent = parent }

    func reset() {
        for mark in marks { mark.removeFromParentNode() }
        marks.removeAll()
        for pane in broken { pane.isHidden = false }
        broken.removeAll()
        for person in reactions {
            person.removeAction(forKey: "signal-reaction")
            person.eulerAngles.z = 0
            person.userData?.removeObject(forKey: "signalDown")
        }
        reactions.removeAll()
    }

    func trigger(in viewport: SCNView, eye: SCNNode) -> Outcome {
        let center = CGPoint(x: viewport.bounds.midX, y: viewport.bounds.midY)
        let hits = viewport.hitTest(center, options: [
            .searchMode: SCNHitTestSearchMode.all.rawValue,
            .ignoreHiddenNodes: true,
        ])
        guard let hit = hits.first(where: { hit in
            var ancestor: SCNNode? = hit.node
            while let node = ancestor {
                if node === eye { return false }
                ancestor = node.parent
            }
            return true
        }), simd_distance(eye.simdWorldPosition, SIMD3(hit.worldCoordinates.x, hit.worldCoordinates.y, hit.worldCoordinates.z)) < 22
        else { return .missed }
        if hit.node.name == "breakable-pane" {
            shatter(hit.node, at: hit.worldCoordinates)
            return .pane
        }
        mark(hit: hit)
        var ancestor: SCNNode? = hit.node
        while let node = ancestor {
            if node.name == "rail-person" {
                let flag = node.userData?.object(forKey: "signalDown") as? NSNumber
                if flag?.boolValue != true {
                    if node.userData == nil { node.userData = NSMutableDictionary() }
                    node.userData?.setObject(NSNumber(value: true), forKey: "signalDown" as NSString)
                    node.runAction(.rotateBy(x: 0, y: 0, z: 1.48, duration: 0.38), forKey: "signal-reaction")
                    reactions.append(node)
                }
                return .reaction
            }
            ancestor = node.parent
        }
        return .mark
    }

    private func mark(hit: SCNHitTestResult) {
        let dot = SCNPlane(width: 0.082, height: 0.082)
        dot.cornerRadius = 0.041
        dot.materials = [red]
        let normal = SIMD3(hit.localNormal.x, hit.localNormal.y, hit.localNormal.z)
        guard simd_length_squared(normal) > 0 else { return }
        let node = SCNNode(geometry: dot)
        node.simdPosition = SIMD3(hit.localCoordinates.x, hit.localCoordinates.y, hit.localCoordinates.z) + normal * 0.005
        node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 0, 1), to: simd_normalize(normal))
        hit.node.addChildNode(node)
        marks.append(node)
        if marks.count > 30 { marks.removeFirst().removeFromParentNode() }
    }

    private func shatter(_ pane: SCNNode, at center: SCNVector3) {
        pane.isHidden = true
        broken.append(pane)
        let footprint = railBox(parent, center, SCNVector3(0.06, 0.06, 0.06), red, bevel: 0.02)
        footprint.runAction(.sequence([.wait(duration: 0.62), .fadeOut(duration: 0.22), .removeFromParentNode()]))
        for index in 0..<12 {
            let sliver = railBox(parent, center, SCNVector3(0.018, 0.053, 0.032), frost, bevel: 0.008)
            let phase = Float(index) * 2.393
            let drift = SCNVector3(sin(phase) * 0.51, -0.75 - Float(index % 4) * 0.11, cos(phase) * 0.46)
            sliver.eulerAngles.y = phase
            sliver.runAction(.sequence([
                .group([.move(by: drift, duration: 0.62), .rotateBy(x: 1.6, y: 2, z: 0.45, duration: 0.62), .fadeOut(duration: 0.62)]),
                .removeFromParentNode(),
            ]))
        }
    }
}
