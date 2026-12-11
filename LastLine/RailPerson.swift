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
        Traveler(name: "Рита", coat: 0x7B5149, cap: 0x3D3B4B, shorter: true,
                 platformLine: "Возьму что-нибудь горячее, пока поезд стоит.",
                 trainLine: "На этой линии по стеклу видно, с какой стороны ветер."),
        Traveler(name: "Игорь", coat: 0x46534F, cap: 0x89724F, shorter: false,
                 platformLine: "Дальний путь открыли раньше, чем я ожидал.",
                 trainLine: "Записал номер вагона, у меня сумка на полке."),
        Traveler(name: "Вера", coat: 0x9C6252, cap: 0xE2CCB0, shorter: false,
                 platformLine: "Под навесом видно таблички всех путей.",
                 trainLine: "Если освободится место у окна, пересяду."),
        Traveler(name: "Костя", coat: 0x686D46, cap: 0x354956, shorter: true,
                 platformLine: "За переходом есть ещё одна платформа.",
                 trainLine: "В соседнем вагоне вроде тише."),
    ]

    private struct Appearance: Hashable {
        let coat: Int
        let cap: Int
        let role: Role
        let shorter: Bool
        let features: Int
    }

    private static var models: [Appearance: SCNNode] = [:]
    private static let skinTints = [0xC58F75, 0xAC765D, 0xD5A78C, 0x8B5540, 0xC3917D, 0xB88368]
    let node: SCNNode
    let profile: Traveler?
    private let rig: SCNNode
    private let legs: [SCNNode]
    private let knees: [SCNNode]
    private let boots: [SCNNode]
    private var lastPosition: SCNVector3?
    private var stepPhase: Float
    private var gaitBlend: Float = 0
    private var seating: Float = 0
    private let gaitLength: Float
    let posture: Int
    private let arms: [SCNNode]
    private let elbows: [SCNNode]
    private let head: SCNNode?
    private let farHead: SCNNode?
    private let distantBody: SCNNode?
    private let torso: SCNNode?
    var isDown: Bool { node.name == Self.downName }
    static let standingName = "rail-person"
    static let downName = "rail-person-down"

    static func traveler(_ id: Int) -> RailPerson {
        let index = abs(id) % travelers.count
        let profile = travelers[index]
        return RailPerson(coat: profile.coat, cap: profile.cap, shorter: profile.shorter, travelerIndex: index)
    }

    init(coat: Int, cap: Int, uniform: Bool = false, shorter: Bool = false, role: Role? = nil,
         travelerIndex: Int? = nil) {
        profile = travelerIndex.map { Self.travelers[$0] }
        let features = travelerIndex ?? ((coat ^ cap) % 12)
        posture = features % 4
        stepPhase = Float(features) * 0.083
        gaitLength = [0.83, 0.73, 0.90, 0.79][features % 4]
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
        node.name = Self.standingName
        let skeleton = person.childNode(withName: "personRig", recursively: false)!
        rig = skeleton
        legs = skeleton.childNodes.filter { $0.name == "thigh" }
        knees = legs.compactMap { $0.childNode(withName: "knee", recursively: false) }
        boots = knees.compactMap { $0.childNode(withName: "boot", recursively: false) }
        arms = skeleton.childNodes.filter { $0.name == "arm" }
        elbows = arms.compactMap { $0.childNode(withName: "elbow", recursively: false) }
        head = skeleton.childNode(withName: "head", recursively: false)
        farHead = head?.childNode(withName: "farHead", recursively: false)
        distantBody = person.childNode(withName: "distantBody", recursively: false)
        torso = skeleton.childNode(withName: "torso", recursively: false)
    }

    func detail(for observer: SCNVector3, at position: SCNVector3, faceRange: Float = 13) {
        let distance = hypotf(observer.x - position.x, observer.z - position.z)
        let far = distance > max(15, faceRange * 1.66)
        let face = distance < faceRange
        if rig.isHidden != far { rig.isHidden = far }
        let showProxy = far && seating < 0.01
        if distantBody?.isHidden == showProxy { distantBody?.isHidden = !showProxy }
        if farHead?.isHidden != face {
            farHead?.isHidden = face
            head?.childNode(withName: "faceDetail", recursively: false)?.isHidden = !face
        }
    }

    func pose(at position: SCNVector3, angle: Float, step: Float) {
        guard !isDown else { return }
        let displacement = lastPosition.map { hypotf(position.x - $0.x, position.z - $0.z) } ?? 0
        lastPosition = position
        node.position = position
        node.eulerAngles.y = angle
        seating = 0
        rig.position.y = 0
        torso?.eulerAngles.x = 0
        guard !rig.isHidden else { return }
        let moving = abs(step) > 0.025 || (displacement > 0.002 && displacement < 0.28)
        gaitBlend += ((moving ? 1 : 0) - gaitBlend) * 0.27
        if displacement < 0.3 { stepPhase = (stepPhase + displacement / gaitLength).truncatingRemainder(dividingBy: 1) }
        for index in 0..<2 {
            let stride = WalkingStep(cycle: stepPhase, stride: gaitLength * 0.62, swingHeight: 0.115, lead: Float(index) * 0.5)
            let z = stride.travel * gaitBlend
            let y = 0.075 + stride.lift * gaitBlend
            let upper: Float = 0.395
            let lower: Float = 0.395
            let down = legs[index].position.y - y
            let reach = min(upper + lower - 0.0004, hypotf(down, z))
            let bend = .pi - acosf(min(1, max(-1, (upper * upper + lower * lower - reach * reach) / (2 * upper * lower))))
            let hipAngle = -atan2f(z, down) + bend / 2
            legs[index].eulerAngles.x = hipAngle
            legs[index].eulerAngles.z = 0
            knees[index].eulerAngles.x = -bend
            boots[index].eulerAngles = SCNVector3(-(hipAngle - bend), 0, 0)
            arms[index].eulerAngles.x = -hipAngle * (posture == 1 ? 0.44 : 0.76)
            elbows[index].eulerAngles.x = 0.15 + max(0, hipAngle * 0.36)
        }
        head?.eulerAngles = SCNVector3(0, sin(stepPhase * 2 * .pi) * 0.055 * gaitBlend, 0)
    }

    func seated(progress: Float = 1, height: Float = 0.48) {
        guard !isDown else { return }
        let p = min(1, max(0, progress))
        let ease = p * p * (3 - 2 * p)
        seating = ease
        rig.position.y = (height / node.scale.y - 0.855) * ease
        distantBody?.isHidden = true
        guard !rig.isHidden else { return }
        torso?.eulerAngles.x = [0.06, -0.11, 0.15, -0.20][posture] * ease - sin(p * .pi) * 0.18
        head?.eulerAngles = SCNVector3([0.03, -0.14, 0.22, 0.04][posture] * ease, [0.05, 0.30, -0.13, -0.28][posture] * ease, 0)
        for index in 0..<2 {
            let side: Float = index == 0 ? -1 : 1
            let variation: Float = posture == 3 && index == 0 ? -0.14 : posture == 1 ? side * 0.10 : 0
            let down = 0.855 + rig.position.y - 0.073
            let forward = (0.36 + variation * 0.26) * ease
            let reach = min(0.789, hypotf(down, forward))
            let bend = -(Float.pi - acosf(min(1, max(-1, (0.31205 - reach * reach) / 0.31205))))
            let thighAngle = atan2f(forward, down) - bend / 2
            legs[index].eulerAngles = SCNVector3(thighAngle, 0, side * (posture == 1 ? 0.19 : 0.075) * ease)
            knees[index].eulerAngles.x = bend
            boots[index].eulerAngles = SCNVector3(-(thighAngle + bend), side * 0.12 * ease, 0)
            arms[index].eulerAngles.x = [0.35, 0.21, 0.55, 0.39][posture] * ease
            elbows[index].eulerAngles.x = (0.20 + (posture == 2 ? 0.77 : 0.35)) * ease
        }
    }

    private static func makeModel(_ style: Appearance) -> SCNNode {
        let root = SCNNode()
        let rig = SCNNode()
        rig.name = "personRig"
        root.addChildNode(rig)
        let role = style.role
        let coat = RailSurface.fabric.material(tint: style.coat, repeatU: 1.4, repeatV: 1.5)
        coat.lightingModel = .lambert
        let fit: Float = [0.98, 0.83, 1.10, 0.92, 0.89, 1.16, 0.88, 1.14, 1.01, 0.93, 1.04, 0.86][style.features % 12]
        let hem: Float = (style.features == 3 || style.features == 10) ? 0.71 : 0.85
        let cap = railMaterial(style.cap, rough: 0.82)
        let seams = railMaterial(role == .inspector ? 0xD6ECBF : 0x29343A)
        let pants = railMaterial(role == .inspector ? 0x202C39 : 0x30404C)
        let shoes = railMaterial(0x20272C, rough: 0.71)
        let torso = SCNNode()
        torso.addChildNode(SCNNode(geometry: shapedMesh(rings: [
            (hem, 0.160, 0.119, 0.008), (0.90, 0.179, 0.124, 0.005), (1.04, 0.184, 0.136, 0.003),
            (1.18, 0.202, 0.154, 0.006), (1.33, 0.212, 0.138, 0.007),
            (1.43, 0.104, 0.102, 0.002), (1.46, 0.075, 0.074, 0.002),
        ], sides: 20, material: coat)))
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
        addWardrobe(to: torso, style: style, coat: coat, trim: cap, hem: hem)
        let torsoMesh = torso.flattenedClone()
        torsoMesh.name = "torso"
        torsoMesh.scale.x = fit
        rig.addChildNode(torsoMesh)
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
        head.position = SCNVector3(0, 1.555, -0.011)
        let featured = face(style)
        featured.name = "faceDetail"
        head.addChildNode(featured)
        let simple = SCNNode()
        ellipsoid(simple, at: SCNVector3(0, 0, 0), size: SCNVector3(0.22, 0.29, 0.21),
                  railMaterial(skinTints[style.features % skinTints.count]), segments: 8)
        ellipsoid(simple, at: SCNVector3(0, 0.101, 0.012), size: SCNVector3(0.24, 0.13, 0.23), cap, segments: 8)
        let farHead = simple.flattenedClone()
        farHead.name = "farHead"
        farHead.isHidden = true
        head.addChildNode(farHead)
        rig.addChildNode(head)
        for side: Float in [-1, 1] {
            let leg = SCNNode()
            leg.name = "thigh"
            leg.position = SCNVector3(side * 0.107 * fit, 0.855, 0.012)
            leg.addChildNode(SCNNode(geometry: shapedMesh(rings: [
                (-0.409, 0.059, 0.068, 0), (-0.29, 0.071, 0.076, 0),
                (-0.12, 0.085 * fit, 0.092, 0), (0.022, 0.087 * fit, 0.092, 0.008),
            ], sides: 13, material: pants)))
            let shin = SCNNode()
            shin.name = "knee"
            shin.position.y = -0.395
            shin.addChildNode(SCNNode(geometry: shapedMesh(rings: [
                (-0.383, 0.050, 0.051, 0.005), (-0.25, 0.058, 0.061, 0.01),
                (-0.14, 0.067, 0.072, 0.009), (0.020, 0.064, 0.070, 0),
            ], sides: 12, material: pants)))
            let shoe = SCNNode()
            railBox(shoe, SCNVector3(0, -0.021, -0.049), SCNVector3(0.151, 0.125, 0.274), shoes, bevel: 0.043)
            railBox(shoe, SCNVector3(0, -0.061, -0.049), SCNVector3(0.163, 0.023, 0.291), seams, bevel: 0.008)
            for lace in 0..<3 {
                railBox(shoe, SCNVector3(0, 0.034 - Float(lace) * 0.005, -0.068 - Float(lace) * 0.025),
                        SCNVector3(0.064, 0.008, 0.007), cap, bevel: 0.002)
            }
            let boot = shoe.flattenedClone()
            boot.name = "boot"
            boot.position.y = -0.395
            shin.addChildNode(boot)
            leg.addChildNode(shin)
            rig.addChildNode(leg)
            let arm = SCNNode()
            arm.name = "arm"
            arm.position = SCNVector3(side * (0.179 * fit + 0.039), 1.34, 0.003)
            arm.addChildNode(SCNNode(geometry: shapedMesh(rings: [
                (-0.245, 0.056, 0.068, 0.004), (-0.14, 0.071, 0.074, 0.005),
                (-0.026, 0.083, 0.077, 0.004), (0.058, 0.036, 0.044, 0.003),
            ], sides: 13, material: coat)))
            let elbow = SCNNode()
            elbow.name = "elbow"
            elbow.position = SCNVector3(side * 0.038, -0.23, 0)
            let hand = SCNNode()
            ellipsoid(hand, at: SCNVector3(0, -0.112, 0), size: SCNVector3(0.137, 0.27, 0.154), coat)
            railBox(hand, SCNVector3(0, -0.229, 0), SCNVector3(0.13, 0.058, 0.126), cap, bevel: 0.019)
            ellipsoid(hand, at: SCNVector3(0, -0.273, -0.012), size: SCNVector3(0.10, 0.13, 0.123), cap)
            elbow.addChildNode(hand.flattenedClone())
            arm.addChildNode(elbow)
            rig.addChildNode(arm)
        }
        let heights: [Float] = [0.93, 1.08, 0.96, 1.05, 0.90, 1.10, 0.98, 1.03, 0.94, 1.13, 1.02, 0.88]
        let height = heights[style.features % heights.count] - (style.shorter ? 0.025 : 0)
        root.scale = SCNVector3(1, height, 0.92 + fit * 0.10)
        return root
    }

    private static func addWardrobe(to torso: SCNNode, style: Appearance, coat: SCNMaterial, trim: SCNMaterial, hem: Float) {
        guard style.role == .passenger else { return }
        switch style.features % 6 {
        case 0:
            let wool = RailSurface.fabric.material(tint: 0xCFAB76, repeatU: 3, repeatV: 2)
            for index in 0..<9 {
                let x = -0.102 + Float(index) * 0.025
                railBox(torso, SCNVector3(x, 1.419, -0.092), SCNVector3(0.019, 0.062, 0.032), index.isMultiple(of: 3) ? trim : wool, bevel: 0.009)
            }
        case 1:
            let leather = railMaterial(0x513E35, rough: 0.63)
            let satchel = railBox(torso, SCNVector3(0.20, 0.935, 0.065), SCNVector3(0.126, 0.23, 0.245), leather, bevel: 0.047)
            railBox(satchel, SCNVector3(0.067, 0.046, 0), SCNVector3(0.035, 0.12, 0.225), leather, bevel: 0.018)
            let strap = railBox(torso, SCNVector3(0.021, 1.18, -0.144), SCNVector3(0.023, 0.47, 0.021), leather, bevel: 0.008)
            strap.eulerAngles.z = 0.49
        case 2:
            let straps = railMaterial(0x4B5148)
            railBox(torso, SCNVector3(0.002, 1.129, 0.219), SCNVector3(0.304, 0.374, 0.181), trim, bevel: 0.076)
            railBox(torso, SCNVector3(0.002, 1.072, 0.315), SCNVector3(0.23, 0.137, 0.045), straps, bevel: 0.021)
            for x: Float in [-0.132, 0.132] {
                railBox(torso, SCNVector3(x, 1.23, 0), SCNVector3(0.029, 0.31, 0.28), straps, bevel: 0.013)
            }
        case 3:
            let buttons = railMaterial(0xDED8BD, rough: 0.69)
            for index in 0..<5 {
                railBox(torso, SCNVector3(0.043, hem + 0.195 + Float(index) * 0.078, -0.145), SCNVector3(0.023, 0.024, 0.022), buttons, bevel: 0.01)
            }
        case 4:
            let stripes = railMaterial(0xCBD3C7, rough: 0.73)
            railBox(torso, SCNVector3(0, 1.259, -0.139), SCNVector3(0.317, 0.029, 0.026), stripes, bevel: 0.009)
        default:
            let hood = SCNNode(geometry: shapedMesh(rings: [(1.275, 0.15, 0.095, 0.079), (1.365, 0.136, 0.114, 0.086),
                (1.48, 0.085, 0.085, 0.073), (1.525, 0.011, 0.022, 0.057)], sides: 16, material: coat))
            torso.addChildNode(hood)
        }
    }

    private static func face(_ style: Appearance) -> SCNNode {
        let face = SCNNode()
        let tint = style.features % 6
        let width: Float = [0.94, 0.82, 0.96, 1.03, 1.02, 1.09][tint]
        let length: Float = [1.01, 1.10, 1.01, 0.91, 0.95, 1.05][tint]
        let nose: Float = [0.040, 0.048, 0.035, 0.044, 0.033, 0.047][tint]
        let skin = railMaterial(skinTints[tint], rough: 0.74)
        let crease = railMaterial([0xA36057, 0x945A4A, 0xAA7062, 0x784337, 0x9C6156, 0xAA6E60][tint], rough: 0.82)
        let hair = railMaterial(style.role == .attendant || style.features == 9 ? 0x94877B : [0x382C28, 0x251C1A, 0x635042, 0x302320, 0x4C3830, 0x523B32][tint])
        let sclera = railMaterial(0xD8CFBF, rough: 0.52)
        let iris = railMaterial([0x63412E, 0x5E7259, 0x527588, 0x412C28, 0x586B67, 0x706356][tint], rough: 0.40)
        let trim = RailSurface.fabric.material(tint: style.cap, repeatU: 1.6, repeatV: 1.4)
        face.addChildNode(SCNNode(geometry: characterHead(width: width, length: length, nose: nose,
                                                         tint: skinTints[tint], age: style.features % 4)))
        ellipsoid(face, at: SCNVector3(0, -0.151, 0.010), size: SCNVector3(0.127, 0.12, 0.124), skin)
        let mouthWidth = Float(0.067 + Double(tint) * 0.0035)
        ellipsoid(face, at: SCNVector3(0, -0.079 * length, -0.108), size: SCNVector3(mouthWidth, 0.013, 0.024), crease)
        ellipsoid(face, at: SCNVector3(0, -0.091 * length, -0.103), size: SCNVector3(mouthWidth * 0.74, 0.013, 0.024), skin)
        for side: Float in [-1, 1] {
            let x = side * 0.048 * width
            let eyesY = (0.012 + Float(tint % 2) * 0.005) * length
            ellipsoid(face, at: SCNVector3(side * 0.102 * width, -0.003, 0.006), size: SCNVector3(0.035, 0.071, 0.056), skin)
            ellipsoid(face, at: SCNVector3(side * 0.113 * width, -0.004, -0.003), size: SCNVector3(0.016, 0.036, 0.027), crease)
            ellipsoid(face, at: SCNVector3(x, eyesY, -0.084), size: SCNVector3(0.043, 0.014, 0.021), sclera, segments: 10)
            ellipsoid(face, at: SCNVector3(x - side * 0.003, eyesY, -0.095), size: SCNVector3(0.013, 0.013, 0.009), iris)
            ellipsoid(face, at: SCNVector3(x - side * 0.003, eyesY, -0.101), size: SCNVector3(0.006, 0.008, 0.004), hair)
            let lid = ellipsoid(face, at: SCNVector3(x, eyesY + 0.008, -0.089), size: SCNVector3(0.045, 0.006, 0.015), crease)
            lid.eulerAngles.z = side * 0.07
            let brow = ellipsoid(face, at: SCNVector3(x, eyesY + 0.026 + Float(tint % 3) * 0.002, -0.089),
                                 size: SCNVector3(0.049, 0.008 + Float(tint % 2) * 0.003, 0.018), hair)
            brow.eulerAngles.z = side * [0.14, -0.09, 0.03][tint % 3]
            ellipsoid(face, at: SCNVector3(side * 0.088 * width, 0.070, 0.018), size: SCNVector3(0.049, 0.128, 0.176), hair)
        }
        switch style.features {
        case 3, 7, 9:
            ellipsoid(face, at: SCNVector3(0, -0.111, -0.068), size: SCNVector3(0.150 * width, 0.051, 0.131), hair)
            ellipsoid(face, at: SCNVector3(0, -0.065, -0.123), size: SCNVector3(0.074, 0.014, 0.021), hair)
        case 0, 6, 10:
            for side: Float in [-1, 1] {
                let frame = SCNTorus(ringRadius: 0.025, pipeRadius: 0.0026)
                frame.materials = [style.features == 10 ? railMaterial(0x896748, metal: 0.5) : hair]
                let lens = SCNNode(geometry: frame)
                lens.position = SCNVector3(side * 0.049 * width, 0.017 * length, -0.110)
                lens.eulerAngles.x = .pi / 2
                lens.scale.z = 0.76
                face.addChildNode(lens)
            }
            railBox(face, SCNVector3(0, 0.025, -0.127), SCNVector3(0.046, 0.007, 0.008), hair, bevel: 0.002)
        default: break
        }
        if style.role == .inspector || style.role == .driver || style.role == .officer {
            let visor = ellipsoid(face, at: SCNVector3(0, 0.103, -0.104), size: SCNVector3(0.222, 0.031, 0.142), hair)
            visor.eulerAngles.x = -0.15
            ellipsoid(face, at: SCNVector3(0, 0.135, 0.013), size: SCNVector3(0.254, 0.108, 0.238), trim)
            ellipsoid(face, at: SCNVector3(0, 0.146, -0.105), size: SCNVector3(0.031, 0.032, 0.016), railMaterial(0xC8AB65))
        } else if style.features == 2 || style.features == 10 {
            ellipsoid(face, at: SCNVector3(0, 0.094, 0.030), size: SCNVector3(0.222 * width, 0.155, 0.212), hair)
            ellipsoid(face, at: SCNVector3(0.040, 0.107, -0.070), size: SCNVector3(0.131, 0.079, 0.117), hair)
        } else {
            ellipsoid(face, at: SCNVector3(0, 0.124, 0.021), size: SCNVector3(0.253 * width, 0.154, 0.249), trim)
            ellipsoid(face, at: SCNVector3(0, 0.088, 0.014), size: SCNVector3(0.259 * width, 0.047, 0.249), trim)
            if style.features == 0 || style.features == 8 {
                ellipsoid(face, at: SCNVector3(0, 0.201, 0.036), size: SCNVector3(0.076, 0.070, 0.073), trim)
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

extension RailPerson {
    var diagnosticKneesForward: Bool {
        legs.allSatisfy { $0.eulerAngles.x > 1 } && knees.allSatisfy { $0.eulerAngles.x < -1 }
    }
}
