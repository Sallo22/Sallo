import Foundation
import SwiftUI

@MainActor
final class Session: ObservableObject {
    @Published private(set) var workspace = Workspace()
    @Published private(set) var selection: UUID?
    @Published private(set) var draftAnswer = ""
    @Published private(set) var activity: String?
    @Published private(set) var importing = false
    @Published var failure: String?
    @Published private(set) var storageProblem: String?
    @Published private(set) var inferenceStatus: String?
    @Published private(set) var checkingModel = false
    var compute: ComputeMode {
        UserDefaults.standard.string(forKey: "compute").flatMap(ComputeMode.init(rawValue:)) ?? .metal
    }
    var allowWeb: Bool { UserDefaults.standard.bool(forKey: "wikipedia") }

    let models: Models
    let disk: WorkspaceDisk
    private let provider = LocalModelProvider()
    private var operation: Task<Void, Never>?
    @Published private var mediaCompute = false
    private var operationID: UUID?
    private var imports: Task<Void, Never>?

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SALLO", isDirectory: true)
        disk = WorkspaceDisk(root: base)
        models = Models(folder: base.appendingPathComponent("Models", isDirectory: true))
        do { workspace = try disk.load() }
        catch { storageProblem = "Не удалось открыть локальные проекты. \(error.localizedDescription)" }
    }

    var project: Project {
        workspace.projects.first { $0.id == selection } ?? workspace.personal
    }

    var busy: Bool { operation != nil }
    var isComputing: Bool { busy || mediaCompute }

    func beginMediaCompute() async -> Bool {
        guard !isComputing, !importing else { return false }
        mediaCompute = true
        await provider.unloadAndWait()
        if Task.isCancelled {
            mediaCompute = false
            return false
        }
        return true
    }

    func endMediaCompute() { mediaCompute = false }

    func select(_ id: UUID?) {
        guard id != selection else { return }
        stop()
        selection = id
    }

    func clearConversation() {
        let id = project.id
        stop()
        persist(at: id) { $0.messages.removeAll() }
    }

    func create(name: String, goal: String) {
        guard storageProblem == nil else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let objective = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !objective.isEmpty else { return }
        let next = Project(name: String(title.prefix(100)), goal: String(objective.prefix(2500)))
        var copy = workspace
        copy.projects.insert(next, at: 0)
        if commit(copy) {
            select(next.id)
            if models.hasChatModel && !busy { generateBrief() }
        }
    }

    func edit(name: String, goal: String, instructions: String, criteria: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        persist(at: project.id) {
            $0.name = String(title.prefix(100))
            $0.goal = String(goal.prefix(2500))
            $0.instructions = String(instructions.prefix(3500))
            $0.criteria = String(criteria.prefix(2500))
        }
    }

    func archive() {
        let current = project
        guard current.id != workspace.personal.id else { return }
        stop()
        if persist(at: current.id, { $0.archived.toggle() }) { select(nil) }
    }

    func removeProject() {
        let id = project.id
        guard id != workspace.personal.id else { return }
        stop()
        var copy = workspace
        copy.projects.removeAll { $0.id == id }
        if commit(copy) {
            select(nil)
            discardAttachmentDirectory(id)
        }
    }

    func removeModel(_ model: ModelID) {
        guard !isComputing, !importing else { return }
        provider.unload()
        do { try models.remove(model) }
        catch { failure = error.localizedDescription }
    }

    func setProfile(_ profile: Profile) {
        persist(at: project.id) { $0.profile = profile }
    }

    func saveMemory(_ text: String, kind: Knowledge.Kind, source: String) {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        persist(at: project.id) {
            $0.knowledge.append(Knowledge(source: source.isEmpty ? "Пользователь" : String(source.prefix(150)),
                                          text: String(body.prefix(4000)), kind: kind))
        }
    }

    func addTask(_ text: String) {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !project.archived else { return }
        persist(at: project.id) {
            if $0.tasks == nil { $0.tasks = [] }
            $0.tasks?.append(ProjectTask(title: String(title.prefix(300))))
        }
    }

    func toggleTask(_ id: UUID) {
        guard !project.archived else { return }
        persist(at: project.id) {
            if let index = $0.tasks?.firstIndex(where: { $0.id == id }) {
                $0.tasks?[index].completed.toggle()
            }
        }
    }

    func dropTasks(_ ids: Set<UUID>) {
        guard !project.archived else { return }
        persist(at: project.id) { $0.tasks?.removeAll { ids.contains($0.id) } }
    }

    func dropKnowledge(_ item: Knowledge) {
        let id = project.id
        if persist(at: id, { $0.knowledge.removeAll { $0.id == item.id } }) {
            try? FileManager.default.removeItem(at: disk.semanticCache(id))
            if let filename = item.filename {
                try? FileManager.default.removeItem(at: disk.attachments(id).appendingPathComponent(filename))
            }
        }
    }

    func installSkill(_ manifest: SkillManifest) throws {
        guard !project.archived else { return }
        let skills = project.skills ?? []
        guard skills.count < 12 || skills.contains(where: { $0.id == manifest.id }) else {
            throw SkillManifest.Failure.capacity
        }
        persist(at: project.id) {
            $0.skills = skills.filter { $0.id != manifest.id } + [InstalledSkill(manifest: manifest, enabled: false)]
        }
    }

    func enableSkill(_ id: String, enabled: Bool) {
        guard !project.archived else { return }
        persist(at: project.id) {
            if let index = $0.skills?.firstIndex(where: { $0.id == id }) { $0.skills?[index].enabled = enabled }
        }
    }

    func removeSkill(_ id: String) {
        guard !project.archived else { return }
        persist(at: project.id) { $0.skills?.removeAll { $0.id == id } }
    }

    func saveResult(_ file: URL, text: String) throws {
        let id = project.id
        guard !project.archived else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSLocalizedDescriptionKey: "Проект находится в архиве."])
        }
        let folder = disk.attachments(id)
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + "." + file.pathExtension
        let copy = folder.appendingPathComponent(name)
        try fm.copyItem(at: file, to: copy)
        let source = file.pathExtension.lowercased() == "mp4" ? "Ролик SALLO" : "Изображение SALLO"
        if !persist(at: id, { $0.knowledge.append(Knowledge(source: source, text: String(text.prefix(4000)),
                                                            kind: .method, filename: name)) }) {
            try? fm.removeItem(at: copy)
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: failure ?? "Не удалось сохранить результат в проект."])
        }
    }

    func rememberAnswer(_ message: Message, correction: String? = nil) {
        let history = project.messages
        guard let i = history.firstIndex(where: { $0.id == message.id }) else { return }
        let request = history.prefix(i).last { $0.role == .user }?.text ?? ""
        if let correction, !correction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveMemory("Запрос: \(request.prefix(650))\nОшибка в ответе: \(message.text.prefix(500))\nИсправление пользователя: \(correction)",
                       kind: .mistake, source: "Исправление в чате")
        } else {
            saveMemory("Запрос: \(request.prefix(650))\nУдачный ответ: \(message.text)",
                       kind: .method, source: "Подтверждённый ответ")
        }
    }

    func importFile(_ file: URL, target: UUID? = nil, temporary: Bool = false) {
        guard !importing, !mediaCompute, storageProblem == nil else {
            if temporary { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            return
        }
        models.recover()
        importing = true
        let id = target ?? project.id
        let directory = disk.attachments(id)
        let vision: VisionWeights?
        if !busy, models.installed.contains(.vision), models.installed.contains(.visionProjector) {
            vision = VisionWeights(model: models.path(.vision), projector: models.path(.visionProjector), compute: compute)
        } else {
            vision = nil
        }
        imports = Task {
            defer {
                importing = false
                imports = nil
                if temporary { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            }
            do {
                if vision != nil { await provider.unloadAndWait() }
                let material = try await Materials.add(file, directory: directory, vision: vision)
                if !persist(at: id, { $0.knowledge.append(material) }),
                   let filename = material.filename {
                    try? FileManager.default.removeItem(at: directory.appendingPathComponent(filename))
                }
                if id != workspace.personal.id && !workspace.projects.contains(where: { $0.id == id }) {
                    discardAttachmentDirectory(id)
                }
            } catch is CancellationError {
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    @discardableResult
    func send(_ text: String) -> Bool {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isComputing, !importing, !input.isEmpty, !project.archived else { return false }
        guard input.count <= 4200 else {
            failure = "Запрос длиннее 4200 знаков. Прикрепите большой текст как материал."
            return false
        }
        if Tools.webQuery(input) != nil && !allowWeb {
            failure = "Включите поиск по Википедии в настройках, чтобы отправить этот запрос."
            return false
        }
        let current = project
        let previous = current.messages
        if case let .calculation(result)? = Tools.calculate(input) {
            return persist(at: current.id) {
                $0.messages.append(Message(role: .user, text: input))
                $0.messages.append(Message(role: .assistant, text: result, sources: ["Локальный калькулятор"]))
            }
        }
        guard let choice = execution(input, profile: current.profile) else { return false }
        guard persist(at: current.id, { $0.messages.append(Message(role: .user, text: input)) }) else { return false }
        run(input: input, project: current, previous: previous, execution: choice)
        return true
    }

    func retry() {
        let current = project
        guard !isComputing, !importing, !current.archived, let index = current.messages.lastIndex(where: { $0.role == .user }) else { return }
        let input = current.messages[index].text
        if case .calculation? = Tools.calculate(input) { return }
        if Tools.webQuery(input) != nil && !allowWeb {
            failure = "Включите поиск по Википедии в настройках."
            return
        }
        guard let choice = execution(input, profile: current.profile) else { return }
        run(input: input, project: current, previous: Array(current.messages.prefix(index)),
            execution: choice, replaceAfter: index)
    }

    private func execution(_ input: String, profile: Profile) -> Execution? {
        models.recover()
        let installed = models.installed
        let fitting = installed.filter { (try? LocalModelProvider.requireMemory($0, mode: .cpu)) != nil }
        let candidates = models.selected == nil && !fitting.isEmpty ? fitting : installed
        guard let plan = Execution.select(request: input, preference: profile, available: candidates,
                                          selectedModel: models.selected) else {
            failure = models.missingChatExplanation()
            return nil
        }
        return plan
    }

    private func reporter(for id: UUID) -> @Sendable (String) -> Void {
        { [weak self] report in
            Task { @MainActor in
                guard self?.operationID == id else { return }
                self?.inferenceStatus = report
            }
        }
    }

    func checkModel() {
        guard !isComputing, !importing, let plan = execution("", profile: project.profile) else { return }
        let id = UUID()
        operationID = id
        checkingModel = true
        activity = "Проверка модели"
        inferenceStatus = "\(plan.model.name) · чтение файла"
        let request = InferenceRequest(model: plan.model, weights: models.path(plan.model),
                                       prompt: ChatPrompt.render(system: "Reply in one word.", turns: [], input: "What color is snow?"),
                                       context: 512, tokens: 12, mode: compute, report: reporter(for: id))
        operation = Task {
            defer { cleanup() }
            do {
                var answer = ""
                for try await piece in provider.stream(request) {
                    try Task.checkCancellation()
                    answer += piece
                }
                try Task.checkCancellation()
                guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ModelFailure.noOutput }
                inferenceStatus = "\(plan.model.name) · пробный запрос выполнен. \(answer.trimmingCharacters(in: .whitespacesAndNewlines))"
            } catch is CancellationError {
                inferenceStatus = "Проверка остановлена."
            } catch {
                inferenceStatus = error.localizedDescription
            }
        }
    }

    private func run(input: String, project: Project, previous: [Message], execution: Execution,
                     replaceAfter: Int? = nil) {
        let id = UUID()
        operationID = id
        activity = execution.profile == .zenith ? "Планирование и проверка" : "Генерация"
        inferenceStatus = "\(execution.model.name) · чтение GGUF"
        let engine = Orchestrator(provider: provider, report: reporter(for: id))
        let compute = compute
        let allowWeb = allowWeb
        let weights = models.path(execution.model)
        let embeddingWeights = models.installed.contains(.semantic) ? models.path(.semantic) : nil
        let cache = disk.semanticCache(project.id)
        operation = Task {
            defer { cleanup() }
            do {
                var passages: [Retrieved] = []
                if let embeddingWeights, !project.knowledge.isEmpty {
                    let generationActivity = activity
                    activity = "Семантический поиск"
                    await provider.unloadAndWait()
                    do {
                        passages = try await SemanticIndex.search(input, in: project.knowledge,
                                                                  weights: embeddingWeights, cache: cache)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        activity = "Лексический поиск"
                    }
                    try Task.checkCancellation()
                    if activity != "Лексический поиск" { activity = generationActivity }
                }
                let response = try await engine.respond(
                    input: input, project: project, previous: previous, execution: execution,
                    weights: weights, mode: compute, allowWeb: allowWeb, semantic: passages
                ) { [weak self] text in
                    await self?.show(text, operation: id)
                }
                try Task.checkCancellation()
                persist(at: project.id) {
                    if let replaceAfter { $0.messages = Array($0.messages.prefix(replaceAfter + 1)) }
                    $0.messages.append(response)
                }
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled {
                    inferenceStatus = error.localizedDescription
                    failure = error.localizedDescription
                }
            }
        }
    }

    func generateBrief() {
        let current = project
        guard !isComputing, !importing, !current.archived, !current.goal.isEmpty,
              let plan = execution(current.goal, profile: .moss) else { return }
        let id = UUID()
        operationID = id
        activity = "Подготовка правил проекта"
        inferenceStatus = "\(plan.model.name) · чтение GGUF"
        let engine = Orchestrator(provider: provider, report: reporter(for: id))
        let compute = compute
        let weights = models.path(plan.model)
        operation = Task {
            defer { cleanup() }
            do {
                let brief = try await engine.brief(goal: current.goal, execution: plan, weights: weights, mode: compute)
                try Task.checkCancellation()
                persist(at: current.id) {
                    $0.instructions = brief.instructions
                    $0.criteria = brief.criteria
                    if $0.tasks?.isEmpty != false, let proposed = brief.tasks {
                        $0.tasks = proposed.prefix(4).compactMap { value in
                            let title = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            return title.isEmpty ? nil : ProjectTask(title: String(title.prefix(300)))
                        }
                    }
                }
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }

    private func show(_ text: String, operation id: UUID) {
        if operationID == id { draftAnswer = text }
    }

    func stop() {
        operationID = nil
        operation?.cancel()
        draftAnswer = ""
        if operation != nil { activity = "Остановка" }
    }

    func reduceResources(thermal: Bool = false, memoryWarning: Bool = false) {
        if busy || importing {
            if thermal {
                failure = ModelFailure.thermal.localizedDescription
                inferenceStatus = failure
            } else if memoryWarning {
                let remaining = ByteCountFormatter.string(fromByteCount: Int64(DeviceCapacity.available), countStyle: .memory)
                failure = "iOS остановила текущую операцию из-за нехватки памяти. Процессу доступно \(remaining). Выберите меньшую модель и повторите запрос."
                inferenceStatus = failure
            }
        }
        imports?.cancel()
        stop()
        provider.unload()
    }

    private func cleanup() {
        operation = nil
        operationID = nil
        checkingModel = false
        activity = nil
        draftAnswer = ""
    }

    @discardableResult
    private func persist(at id: UUID, _ edit: (inout Project) -> Void) -> Bool {
        var copy = workspace
        if copy.personal.id == id {
            edit(&copy.personal)
            copy.personal.updated = .now
        } else if let index = copy.projects.firstIndex(where: { $0.id == id }) {
            edit(&copy.projects[index])
            copy.projects[index].updated = .now
        } else {
            return false
        }
        return commit(copy)
    }

    private func commit(_ updated: Workspace) -> Bool {
        guard storageProblem == nil else { return false }
        do {
            try disk.save(updated)
            workspace = updated
            return true
        } catch {
            failure = error.localizedDescription
            return false
        }
    }

    private func discardAttachmentDirectory(_ id: UUID) {
        try? FileManager.default.removeItem(at: disk.attachments(id))
        try? FileManager.default.removeItem(at: disk.semanticCache(id))
    }
}
