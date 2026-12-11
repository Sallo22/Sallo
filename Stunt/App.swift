import UIKit
import SpriteKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = GameViewController()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

final class GameViewController: UIViewController {
    private var presented = false
    private var skView: SKView { view as! SKView }

    override func loadView() {
        view = SKView(frame: UIScreen.main.bounds)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !presented, skView.bounds.width > skView.bounds.height else { return }
        presented = true
        skView.isMultipleTouchEnabled = true
        skView.ignoresSiblingOrder = false
        skView.preferredFramesPerSecond = 60
        Nav.view = skView
        Nav.showMenu()
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
}

@MainActor
enum Nav {
    static weak var view: SKView?

    private static func present(_ scene: SKScene) {
        guard let v = view else { return }
        scene.scaleMode = .resizeFill
        v.presentScene(scene, transition: SKTransition.fade(withDuration: 0.35))
    }

    static func showMenu() {
        guard let v = view else { return }
        present(MenuScene(size: v.bounds.size))
    }

    static func showGarage() {
        guard let v = view else { return }
        present(GarageScene(size: v.bounds.size))
    }

    static func startRide() {
        guard let v = view else { return }
        present(GameScene(size: v.bounds.size))
    }
}
