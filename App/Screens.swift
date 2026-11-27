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
                    LabeledContent("Версия", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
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
    @State private var images = false

    var body: some View {
        List {
            Section("На устройстве") {
                LabeledContent("Физическая память", value: format(Int64(DeviceCapacity.ram)))
                LabeledContent("Доступно процессу", value: format(Int64(available)))
                LabeledContent("Свободное место", value: format(DeviceCapacity.space(at: models.folder)))
                Button("Обновить показатели", systemImage: "arrow.clockwise") {
                    available = DeviceCapacity.available
                    models.recover()
                }
            }

            Section("Модели для чата") {
                Button {
                    models.select(nil)
                } label: {
                    Label("Автовыбор модели", systemImage: models.selected == nil ? "checkmark.circle.fill" : "circle")
                }
                ForEach(ModelID.allCases.filter(\.isChat)) { model in modelRow(model) }
            }

            Section("Вспомогательные веса") {
                ForEach(ModelID.allCases.filter { !$0.isChat }) { model in modelRow(model) }
            }

            Section("Диагностика") {
                LabeledContent("Папка весов", value: "Application Support/SALLO/Models")
                LabeledContent("Модель чата", value: models.selected?.name ?? "Автовыбор")
                if let problem = models.storageIssue { Text(problem).foregroundStyle(.secondary) }
                if !models.hasChatModel || (models.selected.map { !models.installed.contains($0) } ?? false) {
                    Text(models.missingChatExplanation()).font(.footnote).foregroundStyle(.secondary)
                }
                if let summary = models.lastTransfer {
                    Text(summary).font(.footnote).textSelection(.enabled)
                }
                if let engine = session.inferenceStatus {
                    Text(engine).font(.footnote).textSelection(.enabled)
                }
                if session.checkingModel {
                    ProgressView("Выполняю пробный запрос…")
                    Button("Остановить проверку", role: .cancel) { session.stop() }
                } else {
                    Button("Выполнить пробный запрос", systemImage: "cpu") { session.checkModel() }
                        .disabled(!models.hasChatModel || session.isComputing || session.importing ||
                                  (models.selected.map { !models.installed.contains($0) } ?? false))
                }
            }

            Section("Изображения") {
                Button("Stable Diffusion 1.5 · Core ML", systemImage: "wand.and.stars") { images = true }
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
        .onAppear { models.recover() }
        .sheet(isPresented: $images) { ImageStudio() }
        .sheet(item: $inspect) { id in
            NavigationStack {
                List {
                    switch id {
                    case .semantic: LabeledContent("Параметры", value: "117,5 млн")
                    case .compact: LabeledContent("Параметры", value: "0,49 млрд")
                    case .general, .code: LabeledContent("Параметры", value: "1,54 млрд")
                    case .vision: LabeledContent("Параметры", value: "0,5 млрд вместе с проектором")
                    case .visionProjector: LabeledContent("Подмодель", value: "Энкодер изображений")
                    }
                    LabeledContent("Квантизация", value: id.quantization)
                    LabeledContent("Размер", value: format(id.size))
                    LabeledContent("Лицензия", value: id.license)
                    LabeledContent("Вход", value: id == .vision || id == .visionProjector ? "Кадр" : "Текст")
                    LabeledContent("Выход", value: id == .semantic ? "384 компоненты"
                                   : (id == .visionProjector ? "Визуальные признаки" : "Текст"))
                    if id.isChat {
                        LabeledContent("Профили", value: Profile.allCases.filter { $0 != .auto && $0.preferredModel == id }.map(\.rawValue).joined(separator: ", "))
                    }
                    Link("Карточка модели и лицензия", destination: id.repository)
                    Text(id.checksum).font(.caption.monospaced()).textSelection(.enabled)
                    Section("Проверка движка · CPU Linux") {
                        if id == .semantic {
                            Label("Межъязыковой поиск на русском и английском", systemImage: "checkmark.circle")
                        } else if id.isChat {
                            Label("Потоковый ответ, отмена и ограничение контекста", systemImage: "checkmark.circle")
                        } else {
                            Label("Создание описания изображения с моделью и проектором", systemImage: "checkmark.circle")
                        }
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
                        Text("\(format(model.size)) · \(model.license) · \(model.quantization)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "info.circle").foregroundStyle(Palette.accent)
                }
            }
            .buttonStyle(.borderless)
            if model == .semantic {
                Text("Поиск по смыслу в материалах проекта").font(.footnote).foregroundStyle(.secondary)
            }
            if model == .vision || model == .visionProjector {
                Text("Для описания изображений установите модель и проектор SmolVLM.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let issue = models.fileIssues[model], models.state?.model != model {
                Text(issue).font(.footnote).foregroundStyle(.secondary)
            }
            if DeviceCapacity.recommended == model && !models.hasChatModel {
                Text("Рекомендуется этому устройству").font(.footnote).foregroundStyle(Palette.accent)
            }
            if models.installed.contains(model) {
                HStack {
                    Label("Установлена", systemImage: "checkmark.circle")
                    Spacer()
                    if model.isChat {
                        Button(models.selected == model ? "Выбрана" : "Выбрать") { models.select(model) }
                            .disabled(models.selected == model)
                    }
                    Button("Удалить", role: .destructive) { remove = model }
                        .disabled(session.isComputing || session.importing)
                }
                .font(.footnote)
                .buttonStyle(.borderless)
            } else if let status = models.state, status.model == model {
                statusControls(status)
            } else {
                Button(models.canResume(model) ? "Продолжить" : "Скачать", systemImage: "arrow.down.circle") { models.start(model) }
                    .buttonStyle(.borderless)
                    .disabled(models.state.map { [.downloading, .checking, .pausing].contains($0.phase) } == true)
                if DeviceCapacity.ram < model.minimumRAM {
                    Text("Для этого устройства рекомендуется модель меньшего размера.")
                        .font(.footnote).foregroundStyle(.secondary)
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
            if status.phase == .failed, models.canResume(status.model) {
                Button("Начать заново") { models.cancel(); models.start(status.model) }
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
    @State private var exportedProject: URL?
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
                    NavigationLink("Установленные навыки", destination: SkillLibrary())
                    if session.selection != nil {
                        Button("Подготовить экспорт проекта", systemImage: "archivebox") {
                            let item = session.project
                            let disk = session.disk
                            exporting = true
                            exportedProject = nil
                            Task {
                                defer { exporting = false }
                                do {
                                    exportedProject = try await Task.detached(priority: .utility) {
                                        try ProjectArchive.share(item, disk: disk)
                                    }.value
                                } catch { localError = error.localizedDescription }
                            }
                        }.disabled(exporting)
                        if exporting { ProgressView("Пакую проект…") }
                        if let exportedProject {
                            ShareLink(item: exportedProject) {
                                Label("Сохранить ZIP проекта", systemImage: "square.and.arrow.up")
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
