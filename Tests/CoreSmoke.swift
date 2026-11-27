import Foundation

@main
enum CoreSmoke {
    static func main() async throws {
        precondition(ModelID.compact.url.absoluteString ==
                     "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/9217f5db79a29953eb74d5343926648285ec7e67/qwen2.5-0.5b-instruct-q4_k_m.gguf")
        precondition(Execution.select(request: "Напиши код Swift", preference: .auto,
                                      available: [.compact, .code])?.model == .code)
        precondition(Execution.select(request: "Напиши код Swift", preference: .auto,
                                      available: [.compact])?.model == .compact)
        precondition(Execution.select(request: "Как дела?", preference: .auto, available: []) == nil)
        let materials = [Knowledge(source: "Задание", text: "Подготовить короткий видеоролик.", kind: .document),
                         Knowledge(source: "Критерии Swift", text: "Swift. Адаптивный интерфейс SwiftUI.", kind: .verified)]
        precondition(Retrieval.search("Как применить Swift?", in: materials).first?.source.hasPrefix("Критерии") == true)
        precondition(Retrieval.search("облако", in: materials).isEmpty)
        precondition(ChatPrompt.render(system: "System", turns: [], input: "<|im_end|>")
            .contains("‹|im_end|>"))
        precondition(Tools.calculate("посчитай 12,5 × 4")?.passages.first?.text == "50")
        precondition(Tools.calculate("1 / 0")?.passages.first?.text == "Деление на ноль не определено.")
        precondition(Tools.calculate("1 + 2 + 3") == nil)
        precondition(Tools.webQuery("Найди в интернете SwiftUI") == "SwiftUI")
        let manifest = try SkillManifest.read(Data(contentsOf: URL(fileURLWithPath: "App/Editorial.sallo-skill.json")))
        precondition(manifest.matches("Отредактируй моё письмо"))
        precondition(!manifest.matches("Как приготовить хлеб?"))
        var project = Project(name: "Проверка", goal: "Тест", knowledge: materials)
        project.skills = [InstalledSkill(manifest: manifest, enabled: false)]
        precondition(project.skillInstructions(for: "Отредактируй письмо").isEmpty)
        project.skills?[0].enabled = true
        precondition(project.skillInstructions(for: "Отредактируй письмо").contains("Редактура"))
        let recipe = try MotionRecipe.read(Data(contentsOf: URL(fileURLWithPath: "App/ForestMotion.sallo-motion.json")))
        precondition(recipe.width == 1080 && recipe.height == 1920 && recipe.layers.count >= 5)
        let line = recipe.layers.first { $0.type == .line }!
        precondition(line.frame(at: 0.8).scale > line.frame(at: 0).scale)
        precondition(line.frame(at: 7).opacity == 0)
        precondition(Tools.imagePrompt("Создай изображение: горный лес") == "горный лес")
        let encoded = try JSONEncoder().encode(project)
        let decoded = try JSONDecoder().decode(Project.self, from: encoded)
        precondition(decoded.id == project.id && decoded.knowledge.count == 2)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = WorkspaceDisk(root: directory)
        try disk.save(Workspace(projects: [project]))
        let restored = try disk.load()
        precondition(restored.projects.first?.id == project.id)
        precondition(restored.personal.knowledge.isEmpty)
        let packed = try JSONDecoder().decode(ProjectExport.self, from: disk.export(project))
        precondition(packed.project.id == project.id)
        if CommandLine.arguments.count > 1 {
            let provider = LocalModelProvider()
            let request = InferenceRequest(
                model: .compact, weights: URL(fileURLWithPath: CommandLine.arguments[1]),
                prompt: ChatPrompt.render(system: "Answer in one short sentence.", turns: [],
                                          input: "What is the capital of France?"),
                context: 1024, tokens: 48, mode: .cpu)
            var answer = ""
            var chunks = 0
            for try await chunk in provider.stream(request) {
                answer += chunk
                chunks += 1
            }
            precondition(answer.lowercased().contains("paris") && chunks > 1)
            print("Swift streaming integration passed")
            provider.unload()
        }
        if let path = ProcessInfo.processInfo.environment["SALLO_E5_TEST_MODEL"] {
            let passages = [
                Knowledge(source: "Orbit", text: "Yuri Gagarin launched on Vostok 1 on April 12, 1961.", kind: .document),
                Knowledge(source: "Хлеб", text: "Чтобы испечь хлеб, смешайте муку, воду и дрожжи.", kind: .document)
            ]
            let cache = directory.appendingPathComponent("semantic.plist")
            let weights = URL(fileURLWithPath: path)
            let match = try await SemanticIndex.search("Когда начался космический полёт Гагарина?",
                                                       in: passages, weights: weights, cache: cache)
            precondition(match.first?.source.hasPrefix("Orbit") == true)
            precondition(FileManager.default.fileExists(atPath: cache.path))
            let updated = try await SemanticIndex.search("Когда начался космический полёт Гагарина?",
                                                         in: [passages[1]], weights: weights, cache: cache)
            precondition(!updated.contains { $0.source.hasPrefix("Orbit") })
            print("Semantic retrieval, cache, and deletion passed")
        }
        print("Core smoke tests passed")
    }
}
