import SwiftUI
import UniformTypeIdentifiers

struct SkillLibrary: View {
    @EnvironmentObject private var session: Session
    @State private var importing = false
    @State private var error: String?
    @State private var removal: InstalledSkill?

    var body: some View {
        List {
            Section {
                if (session.project.skills ?? []).isEmpty {
                    Text("В проекте пока нет установленных навыков.").foregroundStyle(.secondary)
                }
                ForEach(session.project.skills ?? []) { item in
                    NavigationLink {
                        Form {
                            Section {
                                Toggle("Включить в проекте", isOn: Binding(
                                    get: { session.project.skills?.first { $0.id == item.id }?.enabled ?? false },
                                    set: { session.enableSkill(item.id, enabled: $0) }
                                ))
                                .disabled(session.project.archived)
                                LabeledContent("Версия", value: item.manifest.version)
                            }
                            Section("Инструкции") {
                                Text(item.manifest.instructions).textSelection(.enabled)
                            }
                            Section("Активация") {
                                Text(item.manifest.triggers.isEmpty
                                     ? "Для любого запроса"
                                     : item.manifest.triggers.joined(separator: ", "))
                            }
                            Button("Удалить навык", role: .destructive) { removal = item }
                                .disabled(session.project.archived)
                        }
                        .navigationTitle(item.manifest.name)
                        .confirmationDialog("Удалить навык?", isPresented: Binding(
                            get: { removal?.id == item.id }, set: { if !$0 { removal = nil } }
                        ), titleVisibility: .visible) {
                            Button("Удалить", role: .destructive) { session.removeSkill(item.id); removal = nil }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.manifest.name)
                            Text(item.enabled ? "Включён" : "Выключен").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text(session.project.name)
            } footer: {
                Text("Навык добавляет инструкции к запросу проекта. Откройте инструкции навыка перед включением.")
            }
            if !session.project.archived {
                Section("Добавить") {
                    Button("Установить из JSON", systemImage: "square.and.arrow.down") { importing = true }
                    if let sample = Bundle.main.url(forResource: "Editorial.sallo-skill", withExtension: "json") {
                        Button("Установить навык «Редактура»", systemImage: "text.document") { install(sample) }
                        ShareLink(item: sample) { Label("Скачать пример манифеста", systemImage: "square.and.arrow.up") }
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.secondary) }
        }
        .navigationTitle("Навыки")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case let .success(url): install(url)
            case let .failure(error): self.error = error.localizedDescription
            }
        }
    }

    private func install(_ url: URL) {
        error = nil
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let data = try file.read(upToCount: 32_769) ?? Data()
            try session.installSkill(SkillManifest.read(data))
        } catch {
            self.error = error.localizedDescription
        }
    }
}
