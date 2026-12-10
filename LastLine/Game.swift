import SwiftUI
import SceneKit
import UIKit

@main struct LastLine: App {
    var body: some Scene { WindowGroup { Screen().ignoresSafeArea().statusBarHidden() } }
}

struct Screen: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> GameController { GameController() }
    func updateUIViewController(_ controller: GameController, context: Context) {}
}

private let stops = ["Северная бухта", "Лесное озеро", "Старый порт", "Высокий берег"]
private let orders = ["Доставь датчик льда", "Отвези образцы воды", "Доставь маяк", "Привези метеозонд"]
private let trains = ["Полюс", "Ива", "Прилив", "Стриж"]
private let skies = [0x293853, 0xD5E4E6, 0xE59F80, 0x97CBE0]
private let soils = [0xDFE8ED, 0x6C8761, 0x996543, 0x84965C]
private let accents = [0xED894E, 0x79BA96, 0xF5C962, 0x75B5E5]
private func color(_ n: Int) -> UIColor {
    UIColor(red: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255,
            blue: CGFloat(n & 255) / 255, alpha: 1)
}

final class GameController: UIViewController {
    private enum Phase { case walk, lift, ride, done }
    private var phase = Phase.walk
    private var level = 0, progress: Float = 0, yaw: Float = 0, pitch: Float = 0
    private var move = CGPoint.zero
    private var holding = false
    private let world = SCNView(), hud = UILabel(), button = UIButton(type: .system)
    private let stick = UIView(), look = UIView()
    private var scene = SCNScene(), eye = SCNNode(), train = SCNNode()
    private var timer: CADisplayLink?
    private var previous: CFTimeInterval = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        world.frame = view.bounds
        world.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        world.antialiasingMode = .multisampling2X
        view.addSubview(world)
        for panel in [stick, look, hud, button] { view.addSubview(panel) }
        stick.backgroundColor = UIColor.white.withAlphaComponent(0.16)
        stick.layer.cornerRadius = 45
        stick.layer.borderColor = UIColor.white.withAlphaComponent(0.65).cgColor
        stick.layer.borderWidth = 1
        stick.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(walk(_:))))
        look.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(turn(_:))))
        hud.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        hud.textColor = .white
        hud.numberOfLines = 3
        hud.backgroundColor = UIColor.black.withAlphaComponent(0.58)
        button.tintColor = .white
        button.backgroundColor = color(0x293A43)
        button.layer.cornerRadius = 17
        button.addTarget(self, action: #selector(press), for: .touchDown)
        button.addTarget(self, action: #selector(releasePress), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        loadStop()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.safeAreaLayoutGuide.layoutFrame
        look.frame = CGRect(x: b.midX, y: 0, width: b.width/2, height: view.bounds.height)
        stick.frame = CGRect(x: b.minX+24, y: b.maxY-112, width: 90, height: 90)
        hud.frame = CGRect(x: b.minX+12, y: b.minY+8, width: min(440,b.width-24), height: 69)
        button.frame = CGRect(x: b.maxX-184, y: b.maxY-72, width: 168, height: 50)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        previous = 0
        timer = CADisplayLink(target: self, selector: #selector(frame(_:)))
        timer?.add(to: .main, forMode: .common)
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
        timer = nil
    }

    @discardableResult private func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat,
        _ x: Float, _ y: Float, _ z: Float, _ tint: Int, on parent: SCNNode,
        bevel: CGFloat = 0, glow: Bool = false) -> SCNNode {
        let mesh = SCNBox(width: w, height: h, length: d, chamferRadius: bevel)
        let material = SCNMaterial()
        material.diffuse.contents = color(tint)
        if glow { material.emission.contents = color(tint) }
        mesh.materials = [material]
        let n = SCNNode(geometry: mesh)
        n.position = SCNVector3(x,y,z)
        parent.addChildNode(n)
        return n
    }

    private func loadStop() {
        scene = SCNScene()
        eye = SCNNode()
        train = SCNNode()
        phase = .walk
        progress = 0
        holding = false
        yaw = 0.18
        pitch = 0
        move = .zero
        let root = scene.rootNode, sky = color(skies[level])
        scene.background.contents = sky
        scene.fogColor = sky
        scene.fogStartDistance = 35
        scene.fogEndDistance = 125
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = [320,950,750,1100][level]
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.eulerAngles = SCNVector3(level == 2 ? -0.42 : -0.95,0.6,0)
        root.addChildNode(sun)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.color = sky
        fill.light?.intensity = 480
        root.addChildNode(fill)
        box(230,1,360,0,-0.6,-85,soils[level],on:root)
        for x: Float in [-3.6,-2] { box(0.1,0.15,250,x,0.15,-85,0x596473,on:root) }
        for i in -19...120 {
            box(2.6,0.14,0.23,-2.8,0.06,-Float(i)*1.5,0x524D49,on:root)
        }
        for z: Float in [3,-115] {
            box(7,1,38,3.8,0.5,z,0x777E80,on:root)
            box(0.16,0.02,37,0.8,1.02,z,0xF1C469,on:root)
            box(6.6,0.32,25,4.2,5.4,z,0x3D535D,on:root)
            let lamp = SCNNode()
            lamp.position = SCNVector3(3.5, 4.9, z)
            lamp.light = SCNLight()
            lamp.light?.type = .omni
            lamp.light?.color = color(0xFFE1AA)
            lamp.light?.intensity = level == 0 ? 1050 : 350
            lamp.light?.attenuationEndDistance = 16
            root.addChildNode(lamp)
            for i in -2...2 {
                let p = z+Float(i)*5
                box(0.2,4.4,0.2,5.8,3.2,p,0x54636A,on:root)
                box(3,0.07,0.18,4,5.2,p,0xFFE1A8,on:root,glow:true)
                if i % 2 == 0 { box(1,0.46,2,6,1.24,p,0x79594B,on:root,bevel:0.1) }
            }
        }
        for i in 0..<72 {
            let z = 24-Float(i)*2.65
            let x = Float(13+(i*7)%23) * (i.isMultiple(of:2) ? -1 : 1)
            if level == 2 || (level == 3 && i.isMultiple(of:4)) {
                let h = CGFloat(3+(i*3)%8)
                box(4,h,4,x,Float(h)/2,z,0x756960,on:root)
                box(3,0.4,0.1,x,2,z+2,0xFFD59B,on:root,glow:true)
            } else {
                let h = CGFloat(3+(i*7)%5)
                let tree = SCNNode(geometry: SCNCone(topRadius: 0,bottomRadius: h*0.32,height:h))
                tree.geometry?.firstMaterial?.diffuse.contents = color(level == 0 ? 0xC5D8DB : 0x42654C)
                tree.position = SCNVector3(x,Float(h)/2,z)
                root.addChildNode(tree)
            }
        }
        root.addChildNode(train)
        train.position.x = -2.8
        for car in 0..<(2+level%3) {
            let z = Float(car)*10
            box(3.1,2.4,9.6,0,1.65,z,0xCBD3D4,on:train,bevel:level.isMultiple(of:2) ? 0.45 : 0.16)
            for side: Float in [-1,1] {
                box(0.06,0.22,8.8,side*1.54,1.24,z,accents[level],on:train)
                for i in -2...2 {
                    box(0.065,0.74,1.05,side*1.54,2.03,z+Float(i)*1.55,0x375261,on:train,bevel:0.03)
                }
            }
        }
        box(2.1,0.12,3,0,2.89,0,accents[level],on:train,glow:true)
        box(1.35,0.06,2.2,1.55,1.05,0,accents[level],on:root,glow:true)
        eye.camera = SCNCamera()
        eye.camera?.fieldOfView = 76
        eye.camera?.zFar = 210
        eye.position = SCNVector3(3,2.6,13)
        root.addChildNode(eye)
        world.scene = scene
        world.pointOfView = eye
        updateHUD()
    }

    @objc private func walk(_ g: UIPanGestureRecognizer) {
        let p = g.translation(in: stick)
        let scale = max(40,hypot(p.x,p.y))
        move = g.state == .changed ? CGPoint(x:p.x/scale,y:p.y/scale) : .zero
    }
    @objc private func turn(_ g: UIPanGestureRecognizer) {
        let p = g.translation(in: look)
        yaw -= Float(p.x)*0.006
        pitch = min(1.12,max(-1.12,pitch-Float(p.y)*0.006))
        g.setTranslation(.zero,in:look)
    }
    private var near: Bool { hypotf(eye.position.x-1.55,eye.position.z)<1.9 }
    @objc private func press() {
        switch phase {
        case .walk where near: phase = .lift; holding = true
        case .lift: holding = true
        case .done: level = (level+1)%4; loadStop()
        default: break
        }
        updateHUD()
    }
    @objc private func releasePress() { holding = false }

    @objc private func frame(_ link: CADisplayLink) {
        let dt = previous == 0 ? Float.zero : Float(min(0.05,link.timestamp-previous))
        previous = link.timestamp
        eye.eulerAngles = SCNVector3(pitch,yaw,0)
        switch phase {
        case .walk:
            let x = Float(move.x), z = Float(move.y)
            eye.position.x = max(0.8,min(5,eye.position.x+(x*cos(yaw)+z*sin(yaw))*dt*4))
            eye.position.z = max(-14,min(20,eye.position.z+(z*cos(yaw)-x*sin(yaw))*dt*4))
        case .lift:
            if holding { progress = min(1,progress+dt*0.55) }
            eye.position = SCNVector3(1.55-4.35*progress,2.6+1.95*progress+sin(progress*Float.pi),0)
            if progress >= 1 { phase = .ride; progress = 0 }
        case .ride:
            progress = min(1,progress+dt/18)
            let eased = progress*progress*(3-2*progress)
            train.position.z = -115*eased
            eye.position.z = train.position.z
            if progress >= 1 { phase = .done }
        case .done: break
        }
        updateHUD()
    }
    private var lastHUD = ""
    private func updateHUD() {
        let detail: String
        let action: String
        switch phase {
        case .walk:
            detail = near ? "Удерживай кнопку магнитного подъёма" : "Иди к светящейся метке у вагона · справа обзор"
            action = "Подъём"
        case .lift: detail = "Магнитный подъём · \(Int(progress*100))%"; action = "Удерживай"
        case .ride: detail = "До станции назначения · \(Int(115*(1-progress))) м"; action = "В пути"
        case .done: detail = "Заказ доставлен"; action = level == 3 ? "Сначала" : "Новый заказ"
        }
        let title = "  \(stops[level])  /  \(trains[level])\n  \(orders[level])\n  \(detail)"
        if title != lastHUD {
            hud.text = title
            lastHUD = title
            button.setTitle(action,for:.normal)
            button.isEnabled = phase == .lift || phase == .done || (phase == .walk && near)
            button.alpha = button.isEnabled ? 1 : 0.5
        }
    }
}
