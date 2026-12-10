import SceneKit

enum RideVista: String, CaseIterable, Hashable {
    case bridge = "Мост над замёрзшей рекой"
    case gallery = "Каменная галерея"
    case signal = "Старая сигнальная башня"
    case siding = "Зимний разъезд"

    var z: Float {
        switch self {
        case .bridge: -1_060
        case .gallery: -2_260
        case .signal: -4_240
        case .siding: -6_450
        }
    }

    static func near(_ position: Float, radius: Float = 120) -> RideVista? {
        allCases.first { abs($0.z - position) < radius }
    }

    @MainActor
    func install(in scene: SCNScene) {
        let group = SCNNode()
        let frost = railMaterial(0xCBDBDF)
        let weathered = RailSurface.concrete.material(tint: 0xC5CFD8, repeatU: 3, repeatV: 5)
        let steel = RailSurface.steel.material(tint: 0xBEB6A9, repeatU: 2, repeatV: 2, shiny: true)
        let timber = RailSurface.boards.material(tint: 0xD0B393, repeatU: 2, repeatV: 3)
        let amber = railMaterial(0xF5C887, light: 0xB07839)
        let cold = railMaterial(0x8FAFC0, rough: 0.31)
        group.position.z = z
        switch self {
        case .bridge:
            for side: Float in [-1, 1] {
                railBox(group, SCNVector3(side * 40, 0.009, 0), SCNVector3(63, 0.016, 78), cold)
                for section in 0..<7 {
                    let p = Float(section - 3) * 11.6
                    railBox(group, SCNVector3(side * 9.36, 1.65, p), SCNVector3(0.25, 3.2, 0.27), steel, bevel: 0.03)
                    railBox(group, SCNVector3(side * 9.36, 3.24, p), SCNVector3(0.34, 0.06, 0.43), frost)
                    if section < 6 {
                        let diagonal = railBox(group, SCNVector3(side * 9.36, 1.65, p + 5.8), SCNVector3(0.18, 0.21, 12.02), steel)
                        diagonal.eulerAngles.x = (section.isMultiple(of: 2) ? -1 : 1) * 0.26
                    }
                }
                for y: Float in [0.61, 3.15] {
                    railBox(group, SCNVector3(side * 9.36, y, 0), SCNVector3(0.25, 0.205, 72.6), steel)
                }
            }
        case .gallery:
            for x: Float in [-9.62, 9.62] {
                for index in 0..<15 {
                    let p = Float(index - 7) * 21
                    railBox(group, SCNVector3(x, 4.7, p), SCNVector3(0.37, 0.15, 2.4), amber, bevel: 0.043)
                }
            }
        case .signal:
            railBox(group, SCNVector3(18, 3.05, 0), SCNVector3(3.2, 6.1, 3.8), weathered, bevel: 0.12)
            railBox(group, SCNVector3(18, 6.45, 0), SCNVector3(4.5, 1.0, 5.2), timber, bevel: 0.13)
            railBox(group, SCNVector3(18, 7.04, 0), SCNVector3(5, 0.25, 5.6), frost, bevel: 0.055)
            railBox(group, SCNVector3(15.72, 6.52, 0), SCNVector3(0.08, 0.47, 3.8), amber, bevel: 0.038)
            for p: Float in [-1.4, -0.5, 0.5, 1.4] {
                railBox(group, SCNVector3(15.66, 6.52, p), SCNVector3(0.10, 0.49, 0.055), steel)
            }
            railBox(group, SCNVector3(17, 7.82, -0.7), SCNVector3(0.085, 1.52, 0.082), steel)
            railBox(group, SCNVector3(17.02, 8.53, -0.7), SCNVector3(0.19, 0.14, 0.16), railMaterial(0xCC7455, light: 0xA13F34), bevel: 0.03)
        case .siding:
            for p: Float in [-20, 0, 20] {
                railBox(group, SCNVector3(22.0, 3.1, p), SCNVector3(0.21, 6.2, 0.24), steel)
                railBox(group, SCNVector3(19.8, 6.16, p), SCNVector3(4.6, 0.18, 0.22), steel)
                railBox(group, SCNVector3(17.63, 6.04, p), SCNVector3(0.52, 0.18, 0.34), amber)
            }
            for p: Float in [-33, -18, 8, 25] {
                let caseMetal = railMaterial(p < 0 ? 0x955A40 : 0x4C6A76, metal: 0.23)
                railBox(group, SCNVector3(26, 1.22, p), SCNVector3(2.7, 2.44, 9.2), caseMetal, bevel: 0.08)
                railBox(group, SCNVector3(26, 2.5, p), SCNVector3(2.67, 0.14, 9.16), frost, bevel: 0.05)
                for stride in 0..<14 {
                    railBox(group, SCNVector3(24.61, 1.16, p + Float(stride - 7) * 0.61), SCNVector3(0.09, 2.28, 0.12), caseMetal)
                }
            }
        }
        scene.rootNode.addChildNode(group.flattenedClone())
    }
}
