import SceneKit
import simd

/// Осе-ориентированный коллайдер (стены, ящики, мебель). Игрок не проходит сквозь них.
struct Collider {
    var min: SIMD3<Float>
    var max: SIMD3<Float>
}

/// Стриминг ландшафта и растительности вокруг игрока.
final class WorldStreamer {
    let root = SCNNode()
    let field: TerrainField
    let seed: UInt64
    private var chunks: [SIMD2<Int32>: (TerrainChunk, Int, SCNNode?)] = [:]
    private let treeKit: TreeKit
    var radius: Int32 = 3
    var colliders: [Collider] = []

    init(seed: UInt64) {
        self.seed = seed
        field = TerrainField(seed: seed)
        treeKit = TreeKit()
        root.name = "world"
    }

    func chunkKey(_ p: SIMD3<Float>) -> SIMD2<Int32> {
        SIMD2(Int32(floor(p.x / TerrainChunk.size)), Int32(floor(p.z / TerrainChunk.size)))
    }

    /// Строит не больше `budget` кусков за вызов, чтобы не было рывков.
    func update(around p: SIMD3<Float>, budget: Int = 1) {
        let center = chunkKey(p)
        var wanted: [(SIMD2<Int32>, Int, Int32)] = []
        for dz in -radius...radius {
            for dx in -radius...radius {
                let key = SIMD2(center.x + dx, center.y + dz)
                let ring = max(abs(dx), abs(dz))
                wanted.append((key, ring <= 1 ? 1 : (ring == 2 ? 2 : 4), ring))
            }
        }
        wanted.sort { $0.2 < $1.2 }
        var built = 0
        for (key, step, ring) in wanted {
            if let existing = chunks[key], existing.1 == step { continue }
            if built >= budget { break }
            built += 1
            chunks[key]?.0.node.removeFromParentNode()
            let chunk = TerrainChunk(key: key, field: field, step: step)
            root.addChildNode(chunk.node)
            var trees = chunks[key]?.2
            if trees == nil && ring <= 2 {
                trees = makeTrees(key)
                if let t = trees { root.addChildNode(t) }
            }
            chunks[key] = (chunk, step, trees)
        }
        let keep = Set(wanted.map { $0.0 })
        for (key, value) in chunks where !keep.contains(key) {
            value.0.node.removeFromParentNode(); value.2?.removeFromParentNode()
            chunks[key] = nil
        }
    }

    var loadedChunks: Int { chunks.count }

    private func makeTrees(_ key: SIMD2<Int32>) -> SCNNode? {
        var rng = SeededRandom(seed: hash3(key.x, key.y, UInt32(truncatingIfNeeded: seed)))
        let holder = SCNNode()
        let ox = Float(key.x) * TerrainChunk.size, oz = Float(key.y) * TerrainChunk.size
        let forest = field.detail.fbm(ox * 0.004 + 3, oz * 0.004, octaves: 2)
        let count = Int(smooth(0.42, 0.68, forest) * 46) + 2
        for _ in 0..<count {
            let x = ox + rng.range(0, TerrainChunk.size), z = oz + rng.range(0, TerrainChunk.size)
            if field.riverDistance(x, z) < 18 { continue }
            if Settlements.flatten.contains(where: { simd_length(SIMD2($0.x - x, $0.z - z)) < $0.radius * 1.1 }) { continue }
            let h = field.height(x, z)
            if h > 75 || field.normal(x, z).y < 0.8 { continue }
            let tree = treeKit.make(&rng)
            tree.simdPosition = SIMD3(x, h - 0.2, z)
            tree.simdEulerAngles.y = rng.range(0, 6.28)
            holder.addChildNode(tree)
        }
        if holder.childNodes.isEmpty { return nil }
        let flat = holder.flattenedClone()
        flat.name = "trees"
        return flat
    }

    func groundHeight(_ x: Float, _ z: Float) -> Float { field.height(x, z) }
}

/// Стилизованные деревья: ели из нескольких ярусов и лиственные с объёмной кроной.
final class TreeKit {
    private let bark: SCNMaterial
    private let needles: SCNMaterial
    private let leaves: SCNMaterial

    init() {
        bark = Mat.pbr(UIColor(hex: 0x4A3A2C), roughness: 0.95)
        needles = Mat.pbr(UIColor(hex: 0x23402A), roughness: 0.9)
        leaves = Mat.pbr(UIColor(hex: 0x4E6B2C), roughness: 0.85)
    }

    func make(_ rng: inout SeededRandom) -> SCNNode {
        let node = SCNNode()
        let scale = rng.range(0.75, 1.35)
        if rng.chance(0.62) {
            let trunk = SCNCylinder(radius: 0.22 * CGFloat(scale), height: CGFloat(3 * scale))
            trunk.radialSegmentCount = 7; trunk.materials = [bark]
            let t = SCNNode(geometry: trunk); t.simdPosition.y = 1.5 * scale; node.addChildNode(t)
            for i in 0..<4 {
                let f = Float(i)
                let cone = SCNCone(topRadius: 0, bottomRadius: CGFloat((2.4 - f * 0.45) * scale), height: CGFloat(3.2 * scale))
                cone.radialSegmentCount = 9; cone.materials = [needles]
                let c = SCNNode(geometry: cone)
                c.simdPosition.y = (2.4 + f * 1.55) * scale
                node.addChildNode(c)
            }
        } else {
            let trunk = SCNCylinder(radius: 0.26 * CGFloat(scale), height: CGFloat(3.6 * scale))
            trunk.radialSegmentCount = 7; trunk.materials = [bark]
            let t = SCNNode(geometry: trunk); t.simdPosition.y = 1.8 * scale; node.addChildNode(t)
            for _ in 0..<4 {
                let s = SCNSphere(radius: CGFloat(rng.range(1.4, 2.1) * scale))
                s.segmentCount = 10; s.materials = [leaves]
                let c = SCNNode(geometry: s)
                c.simdPosition = SIMD3(rng.range(-1, 1), rng.range(4.0, 5.4), rng.range(-1, 1)) * scale
                node.addChildNode(c)
            }
        }
        return node
    }
}

enum Mat {
    static func pbr(_ color: UIColor, roughness: CGFloat = 0.8, metal: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = metal
        return m
    }
}
