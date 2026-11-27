import SwiftUI
import UniformTypeIdentifiers

private struct Close: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Готово") { dismiss() } }
}

struct ProjectList: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var creating = false
    @State private var name = ""
    @State private var goal = ""

    var body: some View {
        NavigationStack {
            List {
                Button {
                    session.select(nil)
                    dismiss()
                } label: {
                    HStack {
                        Label("Личный чат", systemImage: "bubble")
                        Spacer()
                        if session.selection == nil { Image(systemName: "checkmark") }
                    }
                }
                let sorted = session.workspace.projects.sorted { $0.updated > $1.updated }
                Section("Активные") {
                    ForEach(sorted.filter { !$0.archived }) { item in row(item) }
                    if sorted.allSatisfy(\.archived) {
                        Text("Создайте проект, чтобы хранить материалы и историю отдельно.").foregroundStyle(.secondary)
                    }
                }
                if sorted.contains(where: \.archived) {
                    Section("Архив") {
                        ForEach(sorted.filter(\.archived)) { item in row(item) }
                    }
                }
            }
            .navigationTitle("Проекты")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Close() }
                ToolbarItem(placement: .primaryAction) {
                    Button("Новый проект", systemImage: "plus") { creating = true }
                }
            }
            .sheet(isPresented: $creating) {
                NavigationStack {
                    Form {
                        TextField("Название", text: $name)
                        Section("Чего вы хотите достичь?") {
                            TextField("Цель проекта", text: $goal, axis: .vertical)
                                .lineLimit(3...8)
                        }
                    }
                    .navigationTitle("Новый проект")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { creating = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Создать") {
                                let before = session.selection
                                session.create(name: name, goal: goal)
                                if session.selection != before {
                                    creating = false
                                    name = ""
                                    goal = ""
                                    dismiss()
                                }
                            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                       goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
        }
    }

    private func row(_ project: Project) -> some View {
        Button {
            session.select(project.id)
            dismiss()
        } label: {
            HStack {
                Image(systemName: project.archived ? "archivebox" : "folder")
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.name)
                    Text(project.goal).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                if session.selection == project.id { Image(systemName: "checkmark") }
            }
        }
    }
}

struct Settings: View {
    @EnvironmentObject private var session: Session
    @AppStorage("appearance") private var appearance = "Системная"
    @AppStorage("compute") private var compute: ComputeMode = .metal
    @AppStorage("wikipedia") private var allowWeb = false
    @State private var showModels = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Интерфейс") {
                    Picker("Оформление", selection: $appearance) {
                        ForEach(["Системная", "Тёмная", "Светлая"], id: \.self) { Text($0) }
                    }
                }
                Section {
                    Button("Центр моделей", systemImage: "cpu") { showModels = true }
                    Picker("Вычисления", selection: $compute) {
                        ForEach(ComputeMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                } header: { Text("Локальный движок") }
                footer: { Text("Выбор CPU или Metal применяется к следующему запросу.") }
                Section {
                    Toggle("Поиск по Википедии", isOn: $allowWeb)
                } footer: {
                    Text("Запрос с фразы «Найди в интернете» отправляет поисковый текст в Википедию. Документы и память проекта остаются на устройстве.")
                }
                Section("О приложении") {
                    LabeledContent("Версия", value: "1.0")
                    Link("llama.cpp · MIT", destination: URL(string: "https://github.com/ggml-org/llama.cpp")!)
                }
            }
            .navigationTitle("Настройки")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Close() } }
            .navigationDestination(isPresented: $showModels) { ModelCenterContent() }
        }
    }
}

struct ModelCenter: View {
    var body: some View {
        NavigationStack {
            ModelCenterContent()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Close() } }
        }
    }
}

struct ModelCenterContent: View {
    @EnvironmentObject private var models: Models
    @EnvironmentObject private var session: Session
    @State private var inspect: ModelID?
    @State private var remove: ModelID?
    @State private var available = DeviceCapacity.available

    var body: some View {
        List {
            Section("На устройстве") {
                LabeledContent("Физическая память", value: format(Int64(DeviceCapacity.ram)))
                LabeledContent("Доступно процессу", value: format(Int64(available)))
                LabeledContent("Свободное место", value: format(DeviceCapacity.space(at: models.folder)))
                Button("Обновить показатели", systemImage: "arrow.clockwise") { available = DeviceCapacity.available }
            }

            Section {
                ForEach(ModelID.allCases) { model in modelRow(model) }
            } header: {
                Text("Веса GGUF")
            } footer: {
                Text("Загружайте только нужные модели. Проверка SHA-256 выполняется перед первым запуском.")
            }

            Section("Профили") {
                ForEach(Profile.allCases) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.rawValue).font(.headline)
                        Text(item.description).foregroundStyle(.secondary)
                        if item != .auto {
                            Text(item.preferredModel.name).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Модели")
        .sheet(item: $inspect) { id in
            NavigationStack {
                List {
                    LabeledContent("Параметры", value: id == .compact ? "0,49 млрд" : "1,54 млрд")
                    LabeledContent("Квантизация", value: "Q4_K_M")
                    LabeledContent("Размер", value: format(id.size))
                    LabeledContent("Лицензия", value: "Apache 2.0")
                    LabeledContent("Вход", value: "Текст")
                    LabeledContent("Выход", value: "Текст")
                    LabeledContent("Профили", value: Profile.allCases.filter { $0 != .auto && $0.preferredModel == id }.map(\.rawValue).joined(separator: ", "))
                    Link("Карточка модели и лицензия", destination: id.repository)
                    Text(id.checksum).font(.caption.monospaced()).textSelection(.enabled)
                    Section("Проверка движка · CPU Linux") {
                        Label("Потоковый ответ, отмена и отклонение запроса сверх окна контекста", systemImage: "checkmark.circle")
                        Text("Скорость и использование памяти на iPhone ещё не измерены.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .navigationTitle(id.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Close() } }
            }
        }
        .confirmationDialog("Удалить скачанные веса?", isPresented: Binding(
            get: { remove != nil }, set: { if !$0 { remove = nil } }
        ), titleVisibility: .visible) {
            Button("Удалить модель", role: .destructive) { if let remove { session.removeModel(remove) }; remove = nil }
        }
    }

    @ViewBuilder
    private func modelRow(_ model: ModelID) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Button { inspect = model } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.name).font(.headline)
                        Text("\(format(model.size)) · Apache 2.0 · Q4_K_M")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "info.circle").foregroundStyle(Palette.accent)
                }
            }
            .buttonStyle(.borderless)
            if DeviceCapacity.recommended == model && models.installed.isEmpty {
                Text("Рекомендуется этому устройству").font(.footnote).foregroundStyle(Palette.accent)
            }
            if models.installed.contains(model) {
                HStack {
                    Label("Установлена", systemImage: "checkmark.circle")
                    Spacer()
                    Button("Удалить", role: .destructive) { remove = model }
                        .disabled(session.busy)
                }
                .font(.footnote)
                .buttonStyle(.borderless)
            } else if let status = models.state, status.model == model {
                statusControls(status)
            } else {
                Button(models.canResume(model) ? "Продолжить" : "Скачать", systemImage: "arrow.down.circle") { models.start(model) }
                    .buttonStyle(.borderless)
                    .disabled(DeviceCapacity.ram < model.minimumRAM ||
                              models.state.map { [.downloading, .checking, .pausing].contains($0.phase) } == true)
                if DeviceCapacity.ram < model.minimumRAM {
                    Text("Недостаточно оперативной памяти").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 5)
    }

    @ViewBuilder
    private func statusControls(_ status: Models.Status) -> some View {
        switch status.phase {
        case .downloading:
            ProgressView(value: min(1, Double(status.bytes) / Double(status.model.size)))
            Text("\(format(status.bytes)) из \(format(status.model.size))").font(.footnote)
        case .pausing:
            ProgressView("Сохраняю позицию…")
        case .checking:
            ProgressView("Проверка размера, формата и SHA-256…")
        case .paused:
            Text("Загрузка на паузе").font(.footnote)
        case .failed:
            Label("Ошибка загрузки", systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
        }
        if !status.detail.isEmpty {
            Text(status.detail).font(.footnote).foregroundStyle(.secondary)
        }
        HStack(spacing: 20) {
            if status.phase == .downloading {
                Button("Пауза") { models.pause() }
            }
            if status.phase == .paused || status.phase == .failed {
                Button(status.phase == .paused ? "Продолжить" : "Повторить") { models.start(status.model) }
            }
            Button("Отмена", role: .destructive) { models.cancel() }
        }
        .buttonStyle(.borderless)
    }

    private func format(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}

struct ProjectDetails: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var goal = ""
    @State private var instructions = ""
    @State private var criteria = ""
    @State private var pendingRemoval: Knowledge?
    @State private var destructive = false
    @State private var authoring = false
    @State private var memory = ""
    @State private var source = ""
    @State private var type: Knowledge.Kind = .verified
    @State private var export: ExportDocument?
    @State private var exporting = false
    @State private var viewItem: Knowledge?
    @State private var localError: String?
    @State private var taskTitle = ""

    var body: some View {
        NavigationStack {
            Form {
                if session.selection != nil {
                    Section("Цель и правила") {
                        TextField("Название", text: $name)
                        TextField("Цель", text: $goal, axis: .vertical).lineLimit(2...7)
                        TextField("Правила", text: $instructions, axis: .vertical).lineLimit(2...7)
                        TextField("Критерии качества", text: $criteria, axis: .vertical).lineLimit(2...7)
                        Button("Сохранить") { session.edit(name: name, goal: goal, instructions: instructions, criteria: criteria) }
                            .disabled(session.busy || session.project.archived)
                        Button("Сформировать правила из цели", systemImage: "sparkles") {
                            session.edit(name: name, goal: goal, instructions: instructions, criteria: criteria)
                            session.generateBrief()
                        }
                        .disabled(session.busy || session.project.archived || goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if session.activity == "Подготовка правил проекта" {
                            ProgressView("Подготовка правил…")
                            Button("Остановить") { session.stop() }
                        }
                    }
                }
                if session.selection != nil {
                    Section("Задачи") {
                        let tasks = session.project.tasks ?? []
                        ForEach(tasks) { task in
                            Button {
                                session.toggleTask(task.id)
                            } label: {
                                Label(task.title, systemImage: task.completed ? "checkmark.circle.fill" : "circle")
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(task.completed ? .isSelected : [])
                            .disabled(session.project.archived)
                        }
                        .onDelete { offsets in
                            session.dropTasks(Set(offsets.map { tasks[$0].id }))
                        }
                        if !session.project.archived {
                            HStack {
                                TextField("Новая задача", text: $taskTitle)
                                Button("Добавить задачу", systemImage: "plus.circle") {
                                    session.addTask(taskTitle)
                                    taskTitle = ""
                                }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .disabled(taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    }
                }
                Section(session.selection == nil ? "Личная память" : "Материалы и память проекта") {
                    if session.project.knowledge.isEmpty {
                        Text("Добавьте материал через меню в поле сообщения или сохраните заметку.").foregroundStyle(.secondary)
                    }
                    ForEach(session.project.knowledge.reversed()) { item in
                        Button { viewItem = item } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.source)
                                Text("\(item.kind.rawValue) · \(item.date.formatted(date: .numeric, time: .omitted))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("Удалить", role: .destructive) { pendingRemoval = item }
                        }
                    }
                    Button("Добавить запись", systemImage: "plus") { authoring = true }
                        .disabled(session.project.archived)
                }
                Section {
                    if session.selection != nil {
                        Button("Экспортировать проект", systemImage: "square.and.arrow.up") {
                            let item = session.project
                            let disk = session.disk
                            Task {
                                do {
                                    let data = try await Task.detached(priority: .utility) { try disk.export(item) }.value
                                    export = ExportDocument(data: data)
                                    exporting = true
                                } catch { localError = error.localizedDescription }
                            }
                        }
                        Button(session.project.archived ? "Вернуть из архива" : "Архивировать") {
                            session.archive()
                            dismiss()
                        }
                        Button("Удалить проект", role: .destructive) { destructive = true }
                    } else {
                        Button("Очистить историю", role: .destructive) { destructive = true }
                    }
                }
            }
            .navigationTitle(session.selection == nil ? "Личный чат" : "Проект")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Close() } }
            .onAppear(perform: load)
            .onChange(of: session.project.instructions) { _, value in instructions = value }
            .onChange(of: session.project.criteria) { _, value in criteria = value }
            .onChange(of: session.failure) { _, value in if let value { localError = value; session.failure = nil } }
            .sheet(isPresented: $authoring) {
                NavigationStack {
                    Form {
                        Picker("Тип", selection: $type) {
                            ForEach(Knowledge.Kind.allCases.filter { $0 != .document }, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        TextField("Источник", text: $source)
                        TextField("Запись", text: $memory, axis: .vertical).lineLimit(4...9)
                    }
                    .navigationTitle("Новая запись")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { authoring = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Сохранить") {
                                session.saveMemory(memory, kind: type, source: source)
                                memory = ""
                                source = ""
                                authoring = false
                            }
                            .disabled(memory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
            .sheet(item: $viewItem) { item in
                NavigationStack {
                    ScrollView {
                        Text(item.text).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding()
                    }
                    .navigationTitle(item.source)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Close() }
                        if let filename = item.filename {
                            ToolbarItem(placement: .primaryAction) {
                                ShareLink(item: session.disk.attachments(session.project.id).appendingPathComponent(filename)) {
                                    Label("Поделиться оригиналом", systemImage: "square.and.arrow.up")
                                }
                            }
                        }
                    }
                }
            }
            .fileExporter(isPresented: $exporting, document: export, contentType: .json, defaultFilename: "SALLO-Project") {
                if case let .failure(error) = $0 { localError = error.localizedDescription }
                export = nil
            }
            .alert("Удалить данные?", isPresented: $destructive) {
                Button("Отмена", role: .cancel) {}
                Button("Удалить", role: .destructive) {
                    if session.selection == nil { session.clearConversation() }
                    else { session.removeProject() }
                    dismiss()
                }
            } message: {
                Text(session.selection == nil ? "Будет удалена история личного чата." : "Будут удалены чат, материалы и память проекта.")
            }
            .confirmationDialog("Удалить запись?", isPresented: Binding(
                get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
            ), titleVisibility: .visible) {
                Button("Удалить", role: .destructive) { if let pendingRemoval { session.dropKnowledge(pendingRemoval) }; pendingRemoval = nil }
            }
            .alert("SALLO", isPresented: Binding(get: { localError != nil }, set: { if !$0 { localError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(localError ?? "") }
        }
    }

    private func load() {
        name = session.project.name
        goal = session.project.goal
        instructions = session.project.instructions
        criteria = session.project.criteria
    }
}

private struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
