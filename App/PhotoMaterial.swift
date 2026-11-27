import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct PhotoMaterial: Transferable {
    let copy: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { item in
            try temporaryCopy(item.file, fallback: "mov")
        }
        FileRepresentation(importedContentType: .image) { item in
            try temporaryCopy(item.file, fallback: "jpg")
        }
    }

    private static func temporaryCopy(_ url: URL, fallback: String) throws -> Self {
        let suffix = url.pathExtension.isEmpty ? fallback : url.pathExtension
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let original = url.deletingPathExtension().lastPathComponent
        let name = original.isEmpty ? "Материал" : String(original.prefix(85))
        let copy = root.appendingPathComponent(name).appendingPathExtension(suffix)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            return Self(copy: copy)
        } catch {
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }
}
