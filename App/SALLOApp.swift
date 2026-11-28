import SwiftUI

@main
struct SALLOApp: App {
    var body: some Scene {
        WindowGroup {
            LocalClient()
                .ignoresSafeArea()
                .preferredColorScheme(.dark)
        }
    }
}

struct LocalClient: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ClientController { ClientController() }
    func updateUIViewController(_ controller: ClientController, context: Context) {}
}
