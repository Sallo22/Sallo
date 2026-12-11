import SceneKit
import simd

/// Высотная карта всего мира. Любая точка вычисляется из seed, поэтому мир можно стримить кусками.
struct TerrainField {
    let noise: Noise
    let detail: Noise
    let riverNoise: Noise
    static let worldHalf: Float = 2400   // мир 4.8 x 4.8 км

    init(seed: UInt64) {
        noise = Noise(seed: UInt32(truncatingIfNeeded: seed))
        detail = Noise(seed: UInt32(truncatingIfNeeded: seed >> 21) ^ 0xA53)
        riverNoise = Noise(seed: UInt32(truncatingIfNeeded: seed >> 40) ^ 0x51F)
    }

    /// Расстояние до русла реки (0 = центр русла).
    func riverDistance(_ x: Float, _ z: Float) -> Float {
        let center = (riverNoise.fbm(z * 0.0009, 3.7, octaves: 3) - 0.5) * 900
        return abs(x - center)
    }

    func height(_ x: Float, _ z: Float) -> Float {
        let hills = noise.fbm(x * 0.0016, z * 0.0016, octaves: 5)
        let ridges = 1 - abs(noise.fbm(x * 0.0007 + 40, z * 0.0007 - 12, octaves: 3) * 2 - 1)
        var h = (hills - 0.45) * 46 + ridges * ridges * 30 + (detail.fbm(x * 0.03, z * 0.03, octaves: 2) - 0.5) * 1.2
        // Русло реки и пологие берега.
        let r = riverDistance(x, z)
        h = lerpf(-3.2, h, smooth(10, 60, r))
        // Края мира поднимаются в горы — естественная граница.
        let edge = max(abs(x), abs(z))
        h += smooth(TerrainField.worldHalf - 300, TerrainField.worldHalf, edge) * 90
        // Выровненные площадки поселений.
        for site in Settlements.flatten where site.radius > 0 {
            let d = simd_length(SIMD2(x - site.x, z - site.z))
            h = lerpf(site.height, h, smooth(site.radius * 0.7, site.radius * 1.25, d))
        }
        return h
    }

    func normal(_ x: Float, _ z: Float) -> SIMD3<Float> {
        let e: Float = 0.75
        let dx = height(x + e, z) - height(x - e, z)
        let dz = height(x, z + e) - height(x, z - e)
        return simd_normalize(SIMD3(-dx, 2 * e, -dz))
    }

    func color(_ x: Float, _ z: Float, _ h: Float, _ n: SIMD3<Float>) -> SIMD3<Float> {
        let grassA = SIMD3<Float>(0.29, 0.38, 0.17), grassB = SIMD3<Float>(0.40, 0.42, 0.20)
        let dirt = SIMD3<Float>(0.40, 0.33, 0.24), rock = SIMD3<Float>(0.42, 0.41, 0.39)
        let sand = SIMD3<Float>(0.55, 0.50, 0.38), snow = SIMD3<Float>(0.86, 0.88, 0.90)
        var c = mix3(grassA, grassB, detail.fbm(x * 0.012, z * 0.012, octaves: 3))
        c = mix3(c, dirt, smooth(0.55, 0.75, detail.fbm(x * 0.05 + 9, z * 0.05, octaves: 2)) * 0.6)
        c = mix3(c, sand, 1 - smooth(4, 22, riverDistance(x, z)))
        c = mix3(c, rock, smooth(0.86, 0.72, n.y))
        c = mix3(c, snow, smooth(70, 95, h))
        return c
    }
}

/// Узнаваемые места мира. Позиции фиксированы относительно seed-а через смещения.
struct SiteFlat { let x: Float; let z: Float; let radius: Float; let height: Float }

enum Settlements {
    static var flatten: [SiteFlat] = []
}

final class TerrainChunk {
    static let size: Float = 96
    static let resolution = 33
    let key: SIMD2<Int32>
    let node: SCNNode

    init(key: SIMD2<Int32>, field: TerrainField, step: Int) {
        self.key = key
        let n = (TerrainChunk.resolution - 1) / step + 1
        let ox = Float(key.x) * TerrainChunk.size, oz = Float(key.y) * TerrainChunk.size
        let cell = TerrainChunk.size / Float(n - 1)
        var positions = [SIMD3<Float>](), normals = [SIMD3<Float>](), colors = [SIMD4<Float>]()
        positions.reserveCapacity(n * n)
        for j in 0..<n {
            for i in 0..<n {
                let x = ox + Float(i) * cell, z = oz + Float(j) * cell
                let h = field.height(x, z)
                let nm = field.normal(x, z)
                positions.append(SIMD3(x, h, z)); normals.append(nm)
                let c = field.color(x, z, h, nm)
                colors.append(SIMD4(c.x, c.y, c.z, 1))
            }
        }
        var indices = [UInt16]()
        indices.reserveCapacity((n - 1) * (n - 1) * 6)
        for j in 0..<(n - 1) {
            for i in 0..<(n - 1) {
                let a = UInt16(j * n + i), b = a + 1, c = UInt16((j + 1) * n + i), d = c + 1
                indices += [a, c, b, b, c, d]
            }
        }
        let geometry = SCNGeometry(sources: [
            Geo.source(positions, .vertex), Geo.source(normals, .normal), Geo.source4(colors, .color)
        ], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor.white
        m.roughness.contents = 0.95
        m.metalness.contents = 0.0
        geometry.materials = [m]
        node = SCNNode(geometry: geometry)
        node.name = "terrain"
    }
}

enum Geo {
    static func source(_ v: [SIMD3<Float>], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
        let packed = v.flatMap { [$0.x, $0.y, $0.z] }
        let data = packed.withUnsafeBufferPointer { Data(buffer: $0) }
        return SCNGeometrySource(data: data, semantic: semantic, vectorCount: v.count, usesFloatComponents: true,
                                 componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
    }

    static func source4(_ v: [SIMD4<Float>], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
        let packed = v.flatMap { [$0.x, $0.y, $0.z, $0.w] }
        let data = packed.withUnsafeBufferPointer { Data(buffer: $0) }
        return SCNGeometrySource(data: data, semantic: semantic, vectorCount: v.count, usesFloatComponents: true,
                                 componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
    }
}
