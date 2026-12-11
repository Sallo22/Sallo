import SwiftUI
import UIKit

@main
struct NorvenApp: App {
    var body: some Scene {
        WindowGroup { RootView().ignoresSafeArea().statusBarHidden().preferredColorScheme(.dark) }
    }
}

final class AppModel: ObservableObject {
    @Published var playing: CampaignState?
    @Published var session = UUID()
    func start(_ s: CampaignState) { session = UUID(); playing = s }
}

struct RootView: View {
    @StateObject private var model = AppModel()
    var body: some View {
        if let s = model.playing {
            GameScreen(state: s) { model.playing = nil }.id(model.session).ignoresSafeArea()
        } else {
            MainMenu(model: model)
        }
    }
}

struct GameScreen: UIViewControllerRepresentable {
    let state: CampaignState
    let onExit: () -> Void
    func makeUIViewController(context: Context) -> GameController {
        GameController(state: state) { DispatchQueue.main.async { onExit() } }
    }
    func updateUIViewController(_ vc: GameController, context: Context) {}
}
