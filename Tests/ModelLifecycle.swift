import Combine
import Foundation

@main
enum ModelLifecycle {
    @MainActor
    static func main() async throws {
        if CommandLine.arguments.dropFirst() == ["--model-url"] {
            print(ModelID.compact.url.absoluteString)
            return
        }
        guard CommandLine.arguments.count == 3, let source = URL(string: CommandLine.arguments[2]) else {
            throw Check.failed("Expected fixture path and local HTTP URL.")
        }
        let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("Application Support/SALLO/Models", isDirectory: true)
        let suite = "SALLO.ModelLifecycle." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? fm.removeItem(at: root)
        }
        let manager = Models(folder: folder, defaults: defaults) { _ in source }
        try expect(!manager.hasChatModel, "Empty container reported installed weights.")

        // A failed 1.0 install could leave an invalid GGUF at the final filename.
        try Data("bad file".utf8).write(to: manager.path(.compact))
        manager.refresh()
        try expect(!manager.installed.contains(.compact), "Invalid destination was reported installed.")
        try expect(manager.fileIssues[.compact]?.contains("байт") == true, "Invalid file size lacked diagnostics.")
        var deliveredInstallation = false
        let observation = manager.$installed.sink { if $0.contains(.compact) { deliveredInstallation = true } }
        manager.start(.compact)
        try await installed(.compact, with: manager)
        try expect(deliveredInstallation, "Installation was not published for SwiftUI observers.")
        withExtendedLifetime(observation) {}
        try expect(manager.lastTransfer?.contains("SHA-256") == true, "Transfer did not reach verified final storage.")
        try expect(!fm.fileExists(atPath: folder.appendingPathComponent("compact.part").path), "Staged file remained after install.")

        manager.select(.compact)
        let relaunched = Models(folder: folder, defaults: UserDefaults(suiteName: suite)!)
        try expect(relaunched.installed.contains(.compact), "Verified GGUF was not detected on relaunch.")
        try expect(relaunched.selected == .compact, "Chat model selection was not restored.")

        let execution = Execution.select(request: "What is the capital of France?", preference: .flint,
                                         available: [.compact, .code], selectedModel: relaunched.selected)
        try expect(execution?.model == .compact && execution?.profile == .flint,
                   "Profile overrode the explicitly selected file.")
        let engine = LocalModelProvider()
        let run = InferenceRequest(model: .compact, weights: relaunched.path(.compact),
                                   prompt: ChatPrompt.render(system: "Answer with just the city name.", turns: [],
                                                             input: "What is the capital of France?"),
                                   context: 512, tokens: 16, mode: .cpu)
        var response = ""
        for try await token in engine.stream(run) { response += token }
        try expect(response.lowercased().contains("paris"), "Downloaded GGUF did not generate the expected test answer.")
        await engine.unloadAndWait()

        let lowAvailable: UInt64 = 100_000_000
        do {
            try LocalModelProvider.requireMemory(.compact, mode: .cpu, available: lowAvailable)
            throw Check.failed("CPU inference accepted an insufficient memory budget.")
        } catch let error as InferenceFailure {
            if case let .memory(model, _, available, required) = error {
                try expect(model == .compact && available == lowAvailable && required != nil,
                           "Memory error is missing model and process numbers.")
            } else {
                throw error
            }
        }

        try relaunched.remove(.compact)
        try expect(relaunched.selected == nil && !relaunched.hasChatModel, "Removing a model left a stale selection.")

        let legacy = folder.appendingPathComponent(UUID().uuidString + ".part")
        try fm.copyItem(at: fixture, to: legacy)
        let recovered = Models(folder: folder, defaults: defaults)
        try await installed(.compact, with: recovered)
        try expect(!fm.fileExists(atPath: legacy.path), "Verified legacy staging file was not moved.")

        // Losing the receipt after a re-sign or interrupted upgrade must trigger a hash check.
        let receipt = folder.appendingPathComponent("compact.verification.json")
        try fm.removeItem(at: receipt)
        let migrated = Models(folder: folder, defaults: defaults)
        try await installed(.compact, with: migrated)
        try expect(fm.fileExists(atPath: receipt.path), "Existing weights were not re-verified.")

        let modified = try FileHandle(forWritingTo: migrated.path(.compact))
        try modified.seek(toOffset: 4096)
        try modified.write(contentsOf: Data(repeating: 0xff, count: 32))
        try modified.close()
        let rejected = Models(folder: folder, defaults: defaults)
        try await wait {
            rejected.state?.phase == .failed
        }
        try expect(!rejected.hasChatModel, "Same-size corrupted GGUF was accepted.")
        try expect(rejected.state?.detail.contains("Контрольная сумма") == true, "Corrupt GGUF lacked checksum diagnostics.")
        print("Model download, verification, replacement, selection, recovery and llama.cpp inference passed.")
    }

    enum Check: Error { case failed(String) }

    static func expect(_ value: Bool, _ error: String) throws {
        if !value { throw Check.failed(error) }
    }

    @MainActor
    static func installed(_ model: ModelID, with manager: Models) async throws {
        try await wait { manager.installed.contains(model) || manager.state?.phase == .failed }
        try expect(manager.installed.contains(model), manager.state?.detail ?? "Model installation did not finish.")
    }

    @MainActor
    static func wait(_ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(90)
        while !ready() {
            guard ContinuousClock.now < deadline else { throw Check.failed("Timed out waiting for the model state.") }
            try await Task.sleep(for: .milliseconds(60))
        }
    }
}
