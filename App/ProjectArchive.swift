import Foundation
import ZIPFoundation

enum ProjectArchive {
    static func share(_ project: Project, disk: WorkspaceDisk) throws -> URL {
        let temporary = FileManager.default.temporaryDirectory
        let staging = temporary.appendingPathComponent(UUID().uuidString)
        let safeName = String(project.name.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "-" }.prefix(36))
        let output = temporary.appendingPathComponent("SALLO-\(safeName)-\(UUID().uuidString.prefix(8)).zip")
        let fm = FileManager.default
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        let document = staging.appendingPathComponent("Project.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(Manifest(project: project)).write(to: document, options: .atomic)

        do {
            let archive = try Archive(url: output, accessMode: .create)
            try archive.addEntry(with: "Project.json", fileURL: document, compressionMethod: .deflate)
            let folder = disk.attachments(project.id)
            let files = Set(project.knowledge.compactMap(\.filename))
            for name in files.sorted() {
                try Task.checkCancellation()
                guard name == URL(fileURLWithPath: name).lastPathComponent else {
                    throw CocoaError(.fileReadInvalidFileName)
                }
                let file = folder.appendingPathComponent(name)
                try archive.addEntry(with: "Materials/\(name)", fileURL: file)
            }
            return output
        } catch {
            try? fm.removeItem(at: output)
            throw error
        }
    }

    private struct Manifest: Encodable {
        private let version = 2
        let project: Project
    }
}
