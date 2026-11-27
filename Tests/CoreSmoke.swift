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
        let project = Project(name: "Проверка", goal: "Тест", knowledge: materials)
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
        print("Core smoke tests passed")
    }
}
