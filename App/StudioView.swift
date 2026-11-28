import SwiftUI

struct StudioView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ClientController { ClientController() }
    func updateUIViewController(_ controller: ClientController, context: Context) {}
}

@MainActor struct StudioSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            StudioView()
                .background(Color(red: 0.08, green: 0.05, blue: 0.13))
                .navigationTitle("Студия")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { dismiss() }
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}
