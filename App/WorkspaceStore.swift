import Foundation

struct ProjectExport: Codable {
    var version = 1
    let project: Project
    let attachments: [String: Data]
}

struct WorkspaceDisk {
    let root: URL
    private var file: URL { root.appendingPathComponent("Workspace.json") }

    func load() throws -> Workspace {
        guard FileManager.default.fileExists(atPath: file.path) else { return Workspace() }
        return try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: file))
    }

    func save(_ workspace: Workspace) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(workspace)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func attachments(_ id: UUID) -> URL {
        root.appendingPathComponent("Materials", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func semanticCache(_ id: UUID) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SALLO-E5-b6cac961", isDirectory: true)
            .appendingPathComponent(id.uuidString + ".plist")
    }

    func export(_ project: Project) throws -> Data {
        var files: [String: Data] = [:]
        var total: Int64 = 0
        for item in project.knowledge {
            guard let filename = item.filename else { continue }
            let file = attachments(project.id).appendingPathComponent(filename)
            let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            total += Int64(bytes)
            guard total <= 50_000_000 else { throw MaterialFailure.size }
            files[filename] = try Data(contentsOf: file, options: .mappedIfSafe)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(ProjectExport(project: project, attachments: files))
    }
}
