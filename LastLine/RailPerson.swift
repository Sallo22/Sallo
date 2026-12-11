import SceneKit

@MainActor
final class RailPerson {
    enum Role: Hashable { case passenger, driver, inspector, attendant, officer }

    struct Traveler {
        let name: String
        let coat: Int
        let cap: Int
        let shorter: Bool
        let platformLine: String
        let trainLine: String
    }

    static let travelers = [
        Traveler(name: "Лида", coat: 0xB45B4D, cap: 0xDBC3AE, shorter: true,
                 platformLine: "У лестницы к смотровой заметно теплее, если встать за навесом.",
                 trainLine: "Люблю ехать в последнем вагоне. Видно, как станция уходит в снег."),
        Traveler(name: "Вадим", coat: 0x4D6C70, cap: 0x283C4C, shorter: false,
                 platformLine: "Из Бухты есть тропа над станцией. Со смотровой видно все три пути.",
                 trainLine: "Стриж пролетает этот перегон вдвое быстрее. А я всё равно выбираю Полюс."),
        Traveler(name: "Соня", coat: 0xAA874B, cap: 0x634F75, shorter: true,
                 platformLine: "В порту вечером включают маяк. Отсюда туда ходит Прилив.",
                 trainLine: "Когда проедем мост, посмотри в правое окно. Там начинается открытый берег."),
        Traveler(name: "Илья", coat: 0x3D535D, cap: 0x6B6854, shorter: false,
                 platformLine: "У причала есть старый журнал. На его обложке ещё видны соляные пятна.",
                 trainLine: "Первый вагон тихий, пока машинист едет накатом. Слышно почти одни рельсы."),
        Traveler(name: "Нина", coat: 0x806579, cap: 0xD6B87C, shorter: true,
                 platformLine: "Я жду электричку. У неё двери шире, с сумкой удобнее.",
                 trainLine: "Не люблю резких остановок. Каждый раз держу сумку на коленях."),
        Traveler(name: "Глеб", coat: 0x777346, cap: 0x9B5E4E, shorter: false,
                 platformLine: "Снег сбивает указатели. Запомни светильники с жёлтыми стёклами, они стоят у входа.",
                 trainLine: "Прилив обычно тормозит мягче. Я сажусь ближе к середине состава."),
        Traveler(name: "Майя", coat: 0x4E718E, cap: 0xA37558, shorter: true,
                 platformLine: "Пришла поснимать. В Бухте лучше вид с настила, в порту — с дальнего конца причала.",
                 trainLine: "Снежинки на стекле исчезают в салоне. Снаружи поезд весь в инее."),
        Traveler(name: "Арсен", coat: 0xAD7653, cap: 0x344953, shorter: false,
                 platformLine: "Если торопишься, посмотри в телефоне станцию отправления. Составы стоят на разных путях.",
                 trainLine: "Гарью не пахнет. Это снег сыплется на тёплые тормоза, когда поезд останавливается."),
    ]

    private struct Appearance: Hashable {
        let coat: Int
        let cap: Int
        let role: Role
        let shorter: Bool
        let features: Int
    }

    private static var models: [Appearance: SCNNode] = [:]
    let node: SCNNode
    let profile: Traveler?
    private let legs: [SCNNode]
    private let knees: [SCNNode]
    private let arms: [SCNNode]
    private let elbows: [SCNNode]
    private let head: SCNNode?
    private let farHead: SCNNode?
    private let distantBody: SCNNode?
    private let torso: SCNNode?
    var isDown: Bool {
        let flag = node.userData?.object(forKey: "signalDown") as? NSNumber
        return flag?.boolValue ?? false
    }

    static func traveler(_ id: Int) -> RailPerson {
        let index = abs(id) % travelers.count
        let profile = travelers[index]
        return RailPerson(coat: profile.coat, cap: profile.cap, shorter: profile.shorter, travelerIndex: index)
    }

    init(coat: Int, cap: Int, uniform: Bool = false, shorter: Bool = false, role: Role? = nil,
         travelerIndex: Int? = nil) {
        profile = travelerIndex.map { Self.travelers[$0] }
        let features = travelerIndex ?? ((coat ^ cap) % 8)
        let style = Appearance(coat: coat, cap: cap, role: role ?? (uniform ? .driver : .passenger),
                               shorter: shorter, features: features)
        let template: SCNNode
        if let model = Self.models[style] {
            template = model
        } else {
            template = Self.makeModel(style)
            Self.models[style] = template
        }
        let person = template.clone()
        node = person
        node.name = "rail-person"
        legs = person.childNodes.filter { $0.name == "thigh" }
        knees = legs.compactMap { $0.childNode(withName: "knee", recursively: false) }
        arms = person.childNodes.filter { $0.name == "arm" }
        elbows = arms.compactMap { $0.childNode(withName: "elbow", recursively: false) }
        head = person.childNode(withName: "head", recursively: false)
        farHead = head?.childNode(withName: "farHead", recursively: false)
        distantBody = person.childNode(withName: "distantBody", recursively: false)
        torso = person.childNode(withName: "torso", recursively: false)
    }

    func detail(for observer: SCNVector3, at position: SCNVector3, faceRange: Float = 13) {
        let distance = hypotf(observer.x - position.x, observer.z - position.z)
        let far = distance > max(29, faceRange * 1.75)
        let face = distance < faceRange
        if distantBody?.isHidden == far {
            distantBody?.isHidden = !far
            torso?.isHidden = far
            for limb in legs { limb.isHidden = far }
            for limb in arms { limb.isHidden = far }
            head?.isHidden = far
        }
        if farHead?.isHidden != face {
            farHead?.isHidden = face
            head?.childNode(withName: "faceDetail", recursively: false)?.isHidden = !face
        }
    }

    func pose(at position: SCNVector3, angle: Float, step: Float) {
        guard !isDown else { return }
        node.position = position
        node.eulerAngles.y = angle
        guard distantBody?.isHidden != false else { return }
        for index in 0..<2 {
            let swing = index == 0 ? step : -step
            legs[index].eulerAngles.x = swing
            knees[index].eulerAngles.x = max(0, -swing * 0.94)
            arms[index].eulerAngles.x = -swing * 0.66
            elbows[index].eulerAngles.x = -0.15 - max(0, swing * 0.38)
        }
        head?.eulerAngles.y = step * 0.13
    }

    func seated() {
        guard !isDown else { return }
        for leg in legs { leg.eulerAngles.x = -.pi / 2 }
        for knee in knees { knee.eulerAngles.x = .pi / 2 }
    }

    private static func makeModel(_ style: Appearance) -> SCNNode {
        let root = SCNNode()
        let role = style.role
        let coat = RailSurface.fabric.material(tint: style.coat, repeatU: 3, repeatV: 3)
        let cap = railMaterial(style.cap, rough: 0.82)
        let seams = railMaterial(role == .inspector ? 0xD6ECBF : 0x29343A)
        let pants = railMaterial(role == .inspector ? 0x202C39 : 0x30404C)
        let shoes = railMaterial(0x20272C, rough: 0.71)
        let torso = SCNNode()
        ellipsoid(torso, at: SCNVector3(0, 1.15, 0), size: SCNVector3(0.44, 0.60, 0.29), coat)
        railBox(torso, SCNVector3(0, 0.90, 0), SCNVector3(0.35, 0.25, 0.24), coat, bevel: 0.07)
        railBox(torso, SCNVector3(0, 1.16, -0.148), SCNVector3(0.015, 0.43, 0.015), seams, bevel: 0.004)
        railBox(torso, SCNVector3(0, 1.385, -0.018), SCNVector3(0.23, 0.098, 0.227), cap, bevel: 0.032)
        for side: Float in [-1, 1] {
            railBox(torso, SCNVector3(side * 0.114, 1.043, -0.129), SCNVector3(0.096, 0.102, 0.027), coat, bevel: 0.015)
            railBox(torso, SCNVector3(side * 0.114, 1.098, -0.143), SCNVector3(0.090, 0.017, 0.010), seams, bevel: 0.005)
        }
        if role == .inspector {
            let highVis = railMaterial(0xECAA31, light: 0x59401B)
            railBox(torso, SCNVector3(0, 1.235, -0.146), SCNVector3(0.39, 0.10, 0.027), highVis, bevel: 0.016)
            railBox(torso, SCNVector3(0, 1.235, 0.146), SCNVector3(0.39, 0.10, 0.027), highVis, bevel: 0.016)
            let badge = railMaterial(0xE8DABB, metal: 0.18)
            railBox(torso, SCNVector3(-0.109, 1.33, -0.151), SCNVector3(0.089, 0.057, 0.014), badge, bevel: 0.010)
            railBox(torso, SCNVector3(-0.117, 1.34, -0.160), SCNVector3(0.039, 0.008, 0.006), pants)
            railBox(torso, SCNVector3(-0.118, 1.32, -0.160), SCNVector3(0.045, 0.007, 0.006), pants)
        } else if role == .driver {
            railBox(torso, SCNVector3(0.105, 1.306, -0.151), SCNVector3(0.08, 0.055, 0.025), railMaterial(0xCCAA67), bevel: 0.008)
        } else if role == .officer {
            let badge = railMaterial(0xBAC3C5, metal: 0.48)
            railBox(torso, SCNVector3(0.108, 1.30, -0.147), SCNVector3(0.081, 0.050, 0.026), badge, bevel: 0.012)
            railBox(torso, SCNVector3(-0.109, 1.29, -0.152), SCNVector3(0.078, 0.106, 0.036), pants, bevel: 0.01)
            railBox(torso, SCNVector3(0, 0.973, 0), SCNVector3(0.377, 0.066, 0.274), pants, bevel: 0.024)
        } else if style.features == 2 || style.features == 6 {
            railBox(torso, SCNVector3(0, 1.135, 0.181), SCNVector3(0.30, 0.40, 0.23), cap, bevel: 0.055)
            for side: Float in [-1, 1] {
                railBox(torso, SCNVector3(side * 0.145, 1.202, -0.11), SCNVector3(0.044, 0.31, 0.043), cap, bevel: 0.014)
            }
        }
        if style.features == 0 || style.features == 4 {
            let scarf = railMaterial(style.features == 0 ? 0xC28666 : 0xCD9B51)
            railBox(torso, SCNVector3(0, 1.409, -0.02), SCNVector3(0.25, 0.095, 0.25), scarf, bevel: 0.042)
            railBox(torso, SCNVector3(-0.063, 1.263, -0.151), SCNVector3(0.079, 0.25, 0.034), scarf, bevel: 0.016)
        } else if style.features == 5 || style.features == 7 {
            ellipsoid(torso, at: SCNVector3(0, 1.381, 0.096), size: SCNVector3(0.29, 0.19, 0.20), coat)
            railBox(torso, SCNVector3(0.11, 1.18, -0.15), SCNVector3(0.083, 0.015, 0.018), railMaterial(0xB3C5BD))
        }
        if style.features == 0 || style.features == 2 || style.features == 6 {
            for i in 0..<4 {
                let height = 0.99 + Float(i) * 0.09
                let width = 0.27 + Float(i) * 0.021
                railBox(torso, SCNVector3(0, height, -0.139), SCNVector3(width, 0.012, 0.016), coat, bevel: 0.004)
            }
        }
        let torsoMesh = torso.flattenedClone()
        torsoMesh.name = "torso"
        root.addChildNode(torsoMesh)
        let distant = SCNNode()
        let flatCoat = railMaterial(style.coat)
        ellipsoid(distant, at: SCNVector3(0, 1.13, 0), size: SCNVector3(0.52, 0.64, 0.31), flatCoat, segments: 7)
        ellipsoid(distant, at: SCNVector3(0, 1.52, 0), size: SCNVector3(0.23, 0.29, 0.23), cap, segments: 7)
        for side: Float in [-1, 1] {
            railBox(distant, SCNVector3(side * 0.112, 0.43, 0.02), SCNVector3(0.16, 0.80, 0.16), pants, bevel: 0.024)
        }
        let lowMesh = distant.flattenedClone()
        lowMesh.name = "distantBody"
        lowMesh.isHidden = true
        root.addChildNode(lowMesh)
        let head = SCNNode()
        head.name = "head"
        head.position = SCNVector3(0, 1.51, -0.005)
        let featured = face(style)
        featured.name = "faceDetail"
        head.addChildNode(featured)
        let simple = SCNNode()
        ellipsoid(simple, at: SCNVector3(0, 0, 0), size: SCNVector3(0.22, 0.29, 0.21), railMaterial(0xC8947C), segments: 8)
        ellipsoid(simple, at: SCNVector3(0, 0.101, 0.012), size: SCNVector3(0.24, 0.13, 0.23), cap, segments: 8)
        let farHead = simple.flattenedClone()
        farHead.name = "farHead"
        farHead.isHidden = true
        head.addChildNode(farHead)
        root.addChildNode(head)
        for side: Float in [-1, 1] {
            let leg = SCNNode()
            leg.name = "thigh"
            leg.position = SCNVector3(side * 0.113, 0.84, 0.014)
            ellipsoid(leg, at: SCNVector3(0, -0.18, 0), size: SCNVector3(0.177, 0.40, 0.185), pants)
            let shin = SCNNode()
            shin.name = "knee"
            shin.position.y = -0.37
            let boot = SCNNode()
            ellipsoid(boot, at: SCNVector3(0, -0.14, 0), size: SCNVector3(0.145, 0.34, 0.163), pants)
            railBox(boot, SCNVector3(0, -0.384, -0.047), SCNVector3(0.158, 0.15, 0.281), shoes, bevel: 0.041)
            railBox(boot, SCNVector3(0, -0.454, -0.048), SCNVector3(0.170, 0.038, 0.288), seams, bevel: 0.010)
            shin.addChildNode(boot.flattenedClone())
            leg.addChildNode(shin)
            root.addChildNode(leg)
            let arm = SCNNode()
            arm.name = "arm"
            arm.position = SCNVector3(side * 0.228, 1.34, -0.005)
            ellipsoid(arm, at: SCNVector3(side * 0.026, -0.11, 0), size: SCNVector3(0.15, 0.29, 0.162), coat)
            let elbow = SCNNode()
            elbow.name = "elbow"
            elbow.position = SCNVector3(side * 0.038, -0.23, 0)
            let hand = SCNNode()
            ellipsoid(hand, at: SCNVector3(0, -0.112, 0), size: SCNVector3(0.137, 0.27, 0.154), coat)
            railBox(hand, SCNVector3(0, -0.229, 0), SCNVector3(0.13, 0.058, 0.126), cap, bevel: 0.019)
            ellipsoid(hand, at: SCNVector3(0, -0.273, -0.012), size: SCNVector3(0.10, 0.13, 0.123), cap)
            elbow.addChildNode(hand.flattenedClone())
            arm.addChildNode(elbow)
            root.addChildNode(arm)
        }
        if style.shorter || role == .attendant { root.scale = SCNVector3(0.89, 0.90 + Float(style.features % 3) * 0.024, 0.93) }
        else if style.features == 5 || style.features == 7 { root.scale = SCNVector3(1.11, 1.045, 1.04) }
        else if style.features == 1 { root.scale = SCNVector3(0.91, 1.06, 0.98) }
        return root
    }

    private static func face(_ style: Appearance) -> SCNNode {
        let face = SCNNode()
        let tint = style.features % 4
        let cheekWidth: Float = style.features == 5 || style.features == 7 ? 0.202 : style.features == 1 ? 0.156 : 0.179
        let noseWidth: Float = style.features.isMultiple(of: 2) ? 0.053 : 0.071
        let skin = railMaterial([0xC38970, 0xAD755B, 0xDCAB8A, 0x9B6C59][tint], rough: 0.73)
        let cheek = railMaterial([0xBA7868, 0xA56B59, 0xCB937D, 0x8E6054][tint], rough: 0.80)
        let hair = railMaterial(style.role == .attendant ? 0xAA9D91 : [0x42332E, 0x241F21, 0x68513C, 0x382B2B][tint])
        let whites = railMaterial(0xE8DCD0, rough: 0.46)
        let iris = railMaterial([0x594039, 0x53646A, 0x62654C, 0x4C3B32][tint], rough: 0.36)
        let mouth = railMaterial([0x874F46, 0x7C4941, 0xA3655D, 0x70483F][tint])
        let winterHat = railMaterial(style.cap, rough: 0.87)
        ellipsoid(face, at: SCNVector3(0, 0.031, 0.004), size: SCNVector3(0.231, 0.233, 0.231), skin, segments: 18)
        ellipsoid(face, at: SCNVector3(0, -0.049, -0.020), size: SCNVector3(cheekWidth, 0.171, 0.173), skin, segments: 16)
        ellipsoid(face, at: SCNVector3(0, -0.16, 0), size: SCNVector3(0.125, 0.155, 0.138), skin)
        ellipsoid(face, at: SCNVector3(0, -0.021, -0.112), size: SCNVector3(0.038, 0.086, 0.042), skin)
        ellipsoid(face, at: SCNVector3(0, -0.043, -0.141), size: SCNVector3(noseWidth, 0.036, 0.041), skin)
        ellipsoid(face, at: SCNVector3(0, -0.091, -0.097), size: SCNVector3(0.085, 0.020, 0.026), mouth)
        ellipsoid(face, at: SCNVector3(0, -0.105, -0.095), size: SCNVector3(0.065, 0.017, 0.020), cheek)
        for side: Float in [-1, 1] {
            ellipsoid(face, at: SCNVector3(side * 0.113, -0.003, 0.002), size: SCNVector3(0.039, 0.077, 0.052), skin)
            ellipsoid(face, at: SCNVector3(side * 0.125, -0.005, -0.011), size: SCNVector3(0.018, 0.047, 0.023), cheek)
            ellipsoid(face, at: SCNVector3(side * 0.071, -0.034, -0.086), size: SCNVector3(0.067, 0.047, 0.038), cheek)
            ellipsoid(face, at: SCNVector3(side * 0.052, 0.016, -0.100), size: SCNVector3(0.055, 0.031, 0.023), cheek)
            ellipsoid(face, at: SCNVector3(side * 0.052, 0.016, -0.111), size: SCNVector3(0.045, 0.019, 0.019), whites)
            ellipsoid(face, at: SCNVector3(side * 0.049, 0.016, -0.120), size: SCNVector3(0.018, 0.017, 0.011), iris)
            ellipsoid(face, at: SCNVector3(side * 0.049, 0.016, -0.125), size: SCNVector3(0.008, 0.010, 0.004), hair)
            let brow = ellipsoid(face, at: SCNVector3(side * 0.052, 0.045, -0.107), size: SCNVector3(0.049, 0.014, 0.016), hair)
            brow.eulerAngles.z = -side * 0.14
            ellipsoid(face, at: SCNVector3(side * 0.095, 0.068, 0.018), size: SCNVector3(0.060, 0.11, 0.165), hair)
        }
        if style.features == 1 || style.features == 4 || style.role == .attendant {
            for side: Float in [-1, 1] {
                for i in 0..<2 {
                    let fold = ellipsoid(face, at: SCNVector3(side * (0.064 + Float(i) * 0.011), -0.006 - Float(i) * 0.008, -0.111),
                                         size: SCNVector3(0.019, 0.004, 0.008), cheek, segments: 7)
                    fold.eulerAngles.z = side * 0.18
                }
            }
        }
        if style.features == 3 || style.features == 7, style.role == .passenger {
            ellipsoid(face, at: SCNVector3(0, -0.105, -0.057), size: SCNVector3(0.167, 0.077, 0.14), hair)
            ellipsoid(face, at: SCNVector3(0, -0.073, -0.118), size: SCNVector3(0.087, 0.019, 0.027), hair)
        }
        if style.role == .inspector || style.role == .driver {
            let visor = ellipsoid(face, at: SCNVector3(0, 0.106, -0.098), size: SCNVector3(0.246, 0.038, 0.136), winterHat)
            visor.eulerAngles.x = -0.13
            ellipsoid(face, at: SCNVector3(0, 0.135, 0.011), size: SCNVector3(0.255, 0.106, 0.244), winterHat)
            ellipsoid(face, at: SCNVector3(0, 0.146, -0.111), size: SCNVector3(0.040, 0.031, 0.018), railMaterial(0xD9B55E))
        } else {
            ellipsoid(face, at: SCNVector3(0, 0.137, 0.018), size: SCNVector3(0.257, 0.129, 0.251), winterHat)
            ellipsoid(face, at: SCNVector3(0, 0.100, 0.003), size: SCNVector3(0.260, 0.039, 0.254), winterHat)
            if style.role == .attendant || style.features == 0 || style.features == 6 {
                for side: Float in [-1, 1] {
                    railBox(face, SCNVector3(side * 0.054, 0.030, -0.132), SCNVector3(0.063, 0.008, 0.008), hair, bevel: 0.002)
                    railBox(face, SCNVector3(side * 0.054, -0.002, -0.128), SCNVector3(0.062, 0.008, 0.008), hair, bevel: 0.002)
                }
                railBox(face, SCNVector3(0, 0.019, -0.143), SCNVector3(0.053, 0.008, 0.010), hair, bevel: 0.002)
            }
        }
        return face.flattenedClone()
    }

    @discardableResult
    private static func ellipsoid(_ parent: SCNNode, at position: SCNVector3, size: SCNVector3,
                                  _ material: SCNMaterial, segments: Int = 10) -> SCNNode {
        let shape = SCNSphere(radius: 0.5)
        shape.segmentCount = segments
        shape.materials = [material]
        let node = SCNNode(geometry: shape)
        node.position = position
        node.scale = size
        parent.addChildNode(node)
        return node
    }
}
