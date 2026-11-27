import SwiftUI
import UIKit
import UniformTypeIdentifiers

@main
struct SALLOApp: App {
    @StateObject private var session = Session()
    @AppStorage("appearance") private var appearance = "Системная"
    var body: some Scene {
        WindowGroup {
            Home()
                .environmentObject(session)
                .environmentObject(session.models)
                .tint(Palette.accent)
                .preferredColorScheme(appearance == "Тёмная" ? .dark : (appearance == "Светлая" ? .light : nil))
        }
    }
}

enum Palette {
    static let night = Color(red: 18/255, green: 19/255, blue: 17/255)
    static let paper = Color(red: 246/255, green: 243/255, blue: 234/255)
    static let cream = Color(red: 243/255, green: 240/255, blue: 231/255)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
        ? UIColor(red: 185/255, green: 201/255, blue: 166/255, alpha: 1)
        : UIColor(red: 59/255, green: 84/255, blue: 50/255, alpha: 1)
    })
}

struct Glass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Palette.accent.opacity(0.11)), in: .rect(cornerRadius: 24))
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        }
    }
}

struct Home: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var models: Models
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @StateObject private var voice = VoiceInput()
    @FocusState private var composing: Bool
    @State private var draft = ""
    @State private var showingImporter = false
    @State private var activeSheet: Sheet?
    @AppStorage("onboardingShown") private var onboardingShown = false

    private enum Sheet: String, Identifiable {
        case projects, settings, models, materials, studio
        var id: Self { self }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let issue = session.storageProblem {
                ContentUnavailableView("Ошибка хранилища", systemImage: "internaldrive", description: Text(issue))
            } else if session.project.messages.isEmpty && !session.busy {
                welcome
            } else {
                transcript
            }
        }
        .background((scheme == .dark ? Palette.night : Palette.paper).ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !session.project.archived && session.storageProblem == nil { composer }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .projects: ProjectList()
            case .settings: Settings()
            case .models: ModelCenter()
            case .materials: ProjectDetails()
            case .studio: Studio()
            }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item]) { result in
            switch result {
            case let .success(url): session.importFile(url)
            case let .failure(error): session.failure = error.localizedDescription
            }
        }
        .alert("SALLO", isPresented: Binding(get: { session.failure != nil }, set: { if !$0 { session.failure = nil } })) {
            Button("OK", role: .cancel) { session.failure = nil }
        } message: {
            Text(session.failure ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            session.reduceResources()
        }
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
            if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
                session.reduceResources(thermal: true)
            }
        }
        .onChange(of: phase) { _, next in
            if next == .background { voice.stop(); session.reduceResources() }
        }
        .onChange(of: session.selection) { _, _ in
            draft = ""
            voice.stop()
        }
        .task {
            if !onboardingShown {
                onboardingShown = true
                if models.installed.isEmpty && session.storageProblem == nil { activeSheet = .models }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Button { activeSheet = .projects } label: {
                Image(systemName: "sidebar.left").frame(width: 46, height: 46)
            }
            .accessibilityLabel("Проекты и история")
            Spacer(minLength: 7)
            HStack(spacing: 1) {
                Text("SALLO").font(.system(.title2, design: .serif, weight: .semibold)).tracking(2.9)
                Image("Mark").resizable().scaledToFit().frame(width: 43, height: 43)
                    .accessibilityHidden(true)
            }
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 7)
            Button { activeSheet = .settings } label: {
                Image(systemName: "line.3.horizontal.decrease").frame(width: 46, height: 46)
            }
            .accessibilityLabel("Настройки")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 3)
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                if session.selection != nil {
                    Button { activeSheet = .materials } label: {
                        VStack(alignment: .leading, spacing: 11) {
                            Text(session.project.name).font(.system(.largeTitle, design: .serif))
                                .accessibilityAddTraits(.isHeader)
                            Text(session.project.goal).foregroundStyle(.secondary)
                            Label("Материалы и правила", systemImage: "folder")
                                .font(.subheadline.weight(.medium)).foregroundStyle(Palette.accent)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 26)
                    }
                    .buttonStyle(.plain)
                } else {
                    GeometryReader { geometry in
                        Image("Forest")
                            .resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    }
                    .frame(height: 360)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 10,
                                                     bottomTrailingRadius: 10, topTrailingRadius: 24))
                    .accessibilityLabel("Фирменный символ на керамической тарелке в утреннем лесу")
                    Text("Что создадим сегодня?")
                        .font(.system(.largeTitle, design: .serif, weight: .regular))
                        .accessibilityAddTraits(.isHeader)
                    if models.installed.isEmpty {
                        Button { activeSheet = .models } label: {
                            Label("Установить локальную модель", systemImage: "arrow.down.circle")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                    let recent = workspaceProjects.prefix(3)
                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Недавние проекты").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                                .padding(.bottom, 5)
                            ForEach(recent) { project in
                                Button { session.select(project.id) } label: {
                                    HStack {
                                        Image(systemName: "folder").foregroundStyle(Palette.accent)
                                        Text(project.name)
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 18)
            .frame(maxWidth: 690)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var workspaceProjects: [Project] {
        session.workspace.projects.filter { !$0.archived }.sorted { $0.updated > $1.updated }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if session.selection != nil {
                        Button { activeSheet = .materials } label: {
                            Label(session.project.name, systemImage: "folder")
                                .font(.subheadline.weight(.semibold))
                        }
                        .accessibilityHint("Открывает материалы и правила проекта")
                    }
                    ForEach(session.project.messages) { message in
                        MessageView(message: message) {
                            session.saveMemory(message.text, kind: .method, source: "Ответ из чата")
                        }
                    }
                    if !session.draftAnswer.isEmpty {
                        MessageView(message: Message(role: .assistant, text: session.draftAnswer))
                    } else if let activity = session.activity {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(activity).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    if !session.busy, !session.project.archived,
                       let last = session.project.messages.last(where: { $0.role == .user }),
                       Tools.calculate(last.text) == nil {
                        Button { session.retry() } label: {
                            Label("Перегенерировать", systemImage: "arrow.clockwise")
                                .font(.subheadline)
                        }
                    }
                    Color.clear.frame(height: 1).id("latest")
                }
                .padding(22)
                .frame(maxWidth: 690)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .onChange(of: session.project.messages.last?.id) { _, _ in
                if reduceMotion { proxy.scrollTo("latest", anchor: .bottom) }
                else { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("latest", anchor: .bottom) } }
            }
            .onChange(of: session.draftAnswer) { _, _ in proxy.scrollTo("latest", anchor: .bottom) }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if session.importing {
                HStack { ProgressView(); Text("Читаю материал…").font(.footnote).foregroundStyle(.secondary) }
                    .padding(.leading, 12)
            }
            VStack(alignment: .leading, spacing: 5) {
                TextField("Ваш запрос", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...5)
                    .focused($composing)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                HStack(spacing: 0) {
                    Menu {
                        Button("Прикрепить файл", systemImage: "paperclip") {
                            composing = false
                            showingImporter = true
                        }.disabled(session.importing)
                        Button("Материалы и память", systemImage: "folder") { activeSheet = .materials }
                        Button("Студия титров", systemImage: "film") { activeSheet = .studio }
                        Button("Центр моделей", systemImage: "cpu") { activeSheet = .models }
                    } label: {
                        Image(systemName: "plus").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Файлы и инструменты")

                    Menu {
                        ForEach(Profile.allCases) { profile in
                            Button {
                                session.setProfile(profile)
                            } label: {
                                if profile == session.project.profile { Label(profile.rawValue, systemImage: "checkmark") }
                                else { Text(profile.rawValue) }
                            }
                        }
                        Button("Модели и профили", systemImage: "cpu") { activeSheet = .models }
                    } label: {
                        HStack(spacing: 5) {
                            Text(session.project.profile.rawValue).font(.subheadline.weight(.medium))
                            Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                        }
                        .padding(.horizontal, 7)
                        .frame(minHeight: 44)
                    }
                    .accessibilityLabel("Профиль модели: \(session.project.profile.rawValue)")
                    Spacer(minLength: 5)
                    Button {
                        if voice.recording { voice.stop() }
                        else {
                            let prior = draft
                            Task {
                                await voice.start { spoken in
                                    draft = prior.isEmpty ? spoken : "\(prior) \(spoken)"
                                } failed: { session.failure = $0.localizedDescription }
                            }
                        }
                    } label: {
                        Image(systemName: voice.recording ? "mic.fill" : "mic").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(voice.recording ? "Остановить диктовку" : "Диктовка")
                    Button {
                        if session.busy { session.stop() }
                        else if session.send(draft) {
                            voice.stop()
                            draft = ""
                            composing = false
                        }
                    } label: {
                        Image(systemName: session.busy ? "stop.fill" : "arrow.up")
                            .font(.system(.body, weight: .semibold))
                            .frame(width: 37, height: 37)
                            .foregroundStyle(scheme == .dark ? Palette.night : .white)
                            .background(Palette.accent, in: Circle())
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(session.busy ? "Остановить вычисление" : "Отправить")
                    .disabled(!session.busy && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .buttonStyle(.plain)
            }
            .padding(9)
            .modifier(Glass())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(maxWidth: 690)
        .frame(maxWidth: .infinity)
    }
}

private struct MessageView: View {
    let message: Message
    var save: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if message.role == .assistant {
                HStack(spacing: 4) {
                    Image("Mark").resizable().scaledToFit().frame(width: 26, height: 26)
                        .accessibilityHidden(true)
                    Text(message.profile?.rawValue ?? "SALLO").font(.caption.weight(.semibold))
                    if let model = message.model {
                        Text(model.name).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Text("Вы").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(message.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(message.sources.enumerated()), id: \.offset) { index, source in
                if let link = URL(string: source), ["https", "http"].contains(link.scheme) {
                    Link("[\(index + 1)] " + (source.removingPercentEncoding ?? source), destination: link)
                        .font(.footnote).lineLimit(2)
                } else {
                    Label("[\(index + 1)] \(source)", systemImage: "doc.text").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(message.role == .user ? 13 : 0)
        .background {
            if message.role == .user {
                RoundedRectangle(cornerRadius: 15).fill(Palette.accent.opacity(0.11))
            }
        }
        .contextMenu {
            Button("Скопировать", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text }
            if let save, message.role == .assistant {
                Button("Сохранить как удачный метод", systemImage: "bookmark", action: save)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
