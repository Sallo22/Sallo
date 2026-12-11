import SceneKit

@MainActor
func spruceTier(variant: Int, radius: Float, material: SCNMaterial) -> SCNGeometry {
    let segments = 13
    let rings: [(Float, Float)] = [(-0.219, 0.91), (-0.124, 1.0), (0.012, 0.61), (0.225, 0.045)]
    var vertices: [SCNVector3] = []
    var normals: [SCNVector3] = []
    var uv: [CGPoint] = []
    var indices: [Int32] = []
    let offset = Float(variant) * 0.72
    for (level, ring) in rings.enumerated() {
        for step in 0...segments {
            let phase = Float(step) / Float(segments)
            let angle = phase * .pi * 2 + offset
            let line = cos(angle * 5 + offset) * 0.15 + sin(angle * 3 - offset) * 0.095
            let length = radius * ring.1 * (1 + line)
            let base = level == 0 ? (sin(angle * 7) + cos(angle * 3)) * 0.022 : 0
            vertices.append(SCNVector3(cos(angle) * length, ring.0 + base, sin(angle) * length))
            normals.append(SCNVector3(cos(angle) * 0.84, 0.54, sin(angle) * 0.84))
            uv.append(CGPoint(x: CGFloat(phase * 2), y: CGFloat(Float(level) / Float(rings.count - 1))))
        }
    }
    for ring in 0..<(rings.count - 1) {
        for step in 0..<segments {
            let start = Int32(ring * (segments + 1) + step)
            let upper = start + Int32(segments + 1)
            indices += [start, upper, start + 1, start + 1, upper, upper + 1]
        }
    }
    let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
    let mesh = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: uv)], elements: [element])
    mesh.materials = [material]
    return mesh
}
