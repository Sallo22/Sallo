import SceneKit
import UIKit
import simd

@MainActor
func shapedMesh(rings: [(Float, Float, Float, Float)], sides: Int, material: SCNMaterial) -> SCNGeometry {
    var vertices: [SCNVector3] = []
    var uv: [CGPoint] = []
    var indices: [Int32] = []
    for (row, ring) in rings.enumerated() {
        let v = CGFloat(row) / CGFloat(rings.count - 1)
        for column in 0...sides {
            let u = Float(column) / Float(sides)
            let angle = u * 2 * .pi
            vertices.append(SCNVector3(sin(angle) * ring.1, ring.0, ring.3 - cos(angle) * ring.2))
            uv.append(CGPoint(x: CGFloat(u), y: v))
        }
    }
    for row in 0..<(rings.count - 1) {
        for column in 0..<sides {
            let index = Int32(row * (sides + 1) + column)
            let next = index + Int32(sides + 1)
            indices += [index, next, index + 1, index + 1, next, next + 1]
        }
    }
    return bodyGeometry(vertices: vertices, uv: uv, indices: indices, sides: sides, material: material)
}

@MainActor
func characterHead(width: Float, length: Float, nose: Float, tint: Int, age: Int) -> SCNGeometry {
    let slices = 30
    let levels: [(Float, Float, Float, Float)] = [
        (-0.140, 0.008, 0.009, -0.037), (-0.124, 0.046, 0.043, -0.035),
        (-0.107, 0.063, 0.066, -0.017), (-0.083, 0.084, 0.088, -0.013),
        (-0.056, 0.092, 0.099, -0.008), (-0.030, 0.103, 0.107, 0.001),
        (-0.005, 0.104, 0.106, 0.006), (0.020, 0.105, 0.108, 0.009),
        (0.043, 0.107, 0.116, 0.010), (0.070, 0.106, 0.114, 0.013),
        (0.098, 0.101, 0.109, 0.018), (0.120, 0.082, 0.092, 0.020),
        (0.139, 0.054, 0.060, 0.023), (0.149, 0.002, 0.002, 0.023),
    ]
    var vertices: [SCNVector3] = []
    var points: [CGPoint] = []
    var indices: [Int32] = []
    for (row, level) in levels.enumerated() {
        let (y, rx, rz, center) = level
        for column in 0...slices {
            let u = Float(column) / Float(slices)
            let theta = (u - 0.5) * 2 * .pi
            let x = sin(theta) * rx * width
            let bridge = exp(-pow((theta / 0.24), 2)) * exp(-pow((y + 0.016) / 0.036, 2)) * nose
            let cheek = exp(-pow((abs(theta) - 0.56) / 0.34, 2)) * exp(-pow((y + 0.048) / 0.028, 2)) * 0.010
            let orbit = exp(-pow((abs(theta) - 0.46) / 0.21, 2)) * exp(-pow((y - 0.011) / 0.016, 2)) * 0.012
            let mouth = exp(-pow(theta / 0.37, 2)) * exp(-pow((y + 0.080) / 0.018, 2)) * 0.013
            let z = center - cos(theta) * rz - bridge - cheek + orbit - mouth
            vertices.append(SCNVector3(x, y * length, z))
            points.append(CGPoint(x: CGFloat(u), y: CGFloat(row) / CGFloat(levels.count - 1)))
        }
    }
    for row in 0..<(levels.count - 1) {
        for column in 0..<slices {
            let index = Int32(row * (slices + 1) + column)
            let next = index + Int32(slices + 1)
            indices += [index, next, index + 1, index + 1, next, next + 1]
        }
    }
    let skin = railMaterial(tint, rough: 0.70)
    skin.lightingModel = .blinn
    skin.specular.contents = railColor(0x28272A)
    skin.shininess = 14
    skin.diffuse.contents = skinTexture(tint: tint, age: age)
    skin.diffuse.mipFilter = .linear
    return bodyGeometry(vertices: vertices, uv: points, indices: indices, sides: slices, material: skin)
}

@MainActor
private func skinTexture(tint: Int, age: Int) -> UIImage {
    let size = CGSize(width: 256, height: 128)
    return UIGraphicsImageRenderer(size: size, format: opaqueTextureFormat()).image { drawing in
        let ctx = drawing.cgContext
        let fill = railColor(tint)
        ctx.setFillColor(fill.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        let shades: [(CGFloat, CGFloat, CGFloat, CGFloat, Int, CGFloat)] = [
            (108, 63, 26, 13, 0xA65B57, 0.16), (148, 63, 26, 13, 0xA65B57, 0.16),
            (115, 49, 18, 8, 0x4B4049, 0.12), (141, 49, 18, 8, 0x4B4049, 0.12),
            (128, 24, 53, 20, 0xF5D7BB, 0.10), (128, 108, 44, 13, 0x70423B, 0.14),
        ]
        for (x, y, w, h, color, opacity) in shades {
            for layer in 0..<8 {
                let fraction = 1 - CGFloat(layer) * 0.077
                ctx.setFillColor(railColor(color).withAlphaComponent(opacity / 5).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - w * fraction, y: y - h * fraction,
                                           width: 2 * w * fraction, height: 2 * h * fraction))
            }
        }
        var random = RailRandom(seed: tint + age * 731)
        for _ in 0..<(age > 1 ? 250 : 115) {
            let x = 70 + CGFloat(random.next()) * 116
            let y = 33 + CGFloat(random.next()) * 61
            ctx.setFillColor(railColor(0x71463F).withAlphaComponent(CGFloat(random.next()) * 0.075).cgColor)
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: 1.1, height: 0.9))
        }
    }
}

@MainActor
private func opaqueTextureFormat() -> UIGraphicsImageRendererFormat {
    let format = UIGraphicsImageRendererFormat()
    format.opaque = true
    format.scale = 1
    return format
}

@MainActor
private func bodyGeometry(vertices: [SCNVector3], uv: [CGPoint], indices: [Int32], sides: Int,
                          material: SCNMaterial) -> SCNGeometry {
    let positions = vertices.map { SIMD3<Float>($0.x, $0.y, $0.z) }
    var normals = positions.map { _ in SIMD3<Float>.zero }
    for triangle in stride(from: 0, to: indices.count, by: 3) {
        let a = Int(indices[triangle]), b = Int(indices[triangle + 1]), c = Int(indices[triangle + 2])
        let normal = simd_cross(positions[b] - positions[a], positions[c] - positions[a])
        normals[a] += normal
        normals[b] += normal
        normals[c] += normal
    }
    for start in stride(from: 0, to: positions.count, by: sides + 1) {
        let seam = normals[start] + normals[start + sides]
        normals[start] = seam
        normals[start + sides] = seam
    }
    let smooth = normals.map { normal -> SCNVector3 in
        let unit = simd_length_squared(normal) > 0.00000000001 ? simd_normalize(normal) : SIMD3<Float>(0, 1, 0)
        return SCNVector3(unit.x, unit.y, unit.z)
    }
    let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
    let mesh = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices),
                                     SCNGeometrySource(normals: smooth),
                                     SCNGeometrySource(textureCoordinates: uv)], elements: [element])
    mesh.materials = [material]
    return mesh
}

struct WalkingStep {
    let travel: Float
    let lift: Float

    init(cycle: Float, stride: Float, swingHeight: Float, lead: Float) {
        let phase = (cycle + lead).truncatingRemainder(dividingBy: 1)
        if phase < 0.62 {
            travel = stride * (phase / 0.62 - 0.5)
            lift = 0
        } else {
            let swing = (phase - 0.62) / 0.38
            let eased = swing * swing * (3 - 2 * swing)
            travel = stride * (0.5 - eased)
            lift = sin(swing * .pi) * swingHeight
        }
    }
}

func legKnee(hip: SIMD3<Float>, ankle: SIMD3<Float>, upper: Float, lower: Float,
             forward: SIMD3<Float> = SIMD3(0, 0, -1)) -> SIMD3<Float> {
    let segment = ankle - hip
    let span = max(0.01, simd_length(segment))
    let line = segment / span
    let reach = min(span, upper + lower - 0.001)
    let along = (upper * upper - lower * lower + reach * reach) / (2 * reach)
    let forwardPlane = forward - line * simd_dot(forward, line)
    let outward = simd_normalize(simd_length_squared(forwardPlane) > 0.00001 ? forwardPlane : SIMD3<Float>(0, 1, 0))
    return hip + line * along + outward * sqrt(max(0, upper * upper - along * along))
}

func drawLimb(_ limb: SCNNode, from a: SIMD3<Float>, to b: SIMD3<Float>) {
    let segment = b - a
    let length = simd_length(segment)
    guard length > 0.0001 else { return }
    limb.simdPosition = (a + b) * 0.5
    limb.simdScale.y = length
    limb.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: segment / length)
}
