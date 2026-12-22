import Foundation

public enum HeldKind: Codable, Equatable, Sendable {
    case file(bookmark: Data)
    case text(String)
    /// Something that never had a file of its own, such as a picture dragged out of a web page.
    /// It lives in the nest, and goes when the nest lets go.
    case own(fileName: String)
}

public struct HeldItem: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var kind: HeldKind
    public var title: String
    public let addedAt: Date
}

/// Holds files and text for one day, then lets go. Only ever points at your files; never moves or deletes them.
public final class Nest {
    public static let keepFor: TimeInterval = 24 * 60 * 60

    private let folder: URL
    private var held: [HeldItem] = []
    private var list: URL { folder.appending(path: "nest.json") }

    public init(folder: URL) {
        self.folder = folder
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let data = try? Data(contentsOf: list) else { return }
        do {
            held = try JSONDecoder().decode([HeldItem].self, from: data)
        } catch {
            let aside = folder.appending(path: "nest.broken.json")
            try? files.removeItem(at: aside)
            try? files.moveItem(at: list, to: aside)
        }
    }

    @discardableResult public func hold(file: URL, now: Date) throws -> HeldItem {
        let same = held.first { resolve($0)?.standardizedFileURL == file.standardizedFileURL }
        let home = folder.resolvingSymlinksInPath().path + "/"
        let path = file.resolvingSymlinksInPath().path
        if path.hasPrefix(home) {
            return try add(.own(fileName: String(path.dropFirst(home.count))), title: file.lastPathComponent, now: now, replacing: same)
        }
        return try add(.file(bookmark: file.bookmarkData()), title: file.lastPathComponent, now: now, replacing: same)
    }

    /// An empty place in the nest, for something that is about to arrive.
    public func inbox() throws -> URL {
        let place = folder.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: false)
        return place
    }

    @discardableResult public func hold(text: String, now: Date) throws -> HeldItem {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = String((words.components(separatedBy: .newlines).first ?? "").prefix(80))
        return try add(.text(text), title: title, now: now, replacing: held.first { $0.kind == .text(text) })
    }

    @discardableResult public func hold(image: Data, now: Date) throws -> HeldItem {
        let name = "Picture \(UUID().uuidString.prefix(4)).png"
        try image.write(to: folder.appending(path: name))
        return try add(.own(fileName: name), title: name, now: now, replacing: nil)
    }

    public func release(_ id: UUID) throws {
        guard let item = held.first(where: { $0.id == id }) else { return }
        forget(item)
        held.removeAll { $0.id == id }
        try save()
    }

    /// Newest first. Lets go of everything older than a day.
    public func items(now: Date) -> [HeldItem] {
        let old = held.filter { now.timeIntervalSince($0.addedAt) >= Self.keepFor }
        if !old.isEmpty {
            old.forEach(forget)
            held.removeAll { item in old.contains { $0.id == item.id } }
            try? save()
        }
        return held.sorted { $0.addedAt > $1.addedAt }.map { item in
            var item = item
            if case .file = item.kind, let name = resolve(item)?.lastPathComponent { item.title = name }
            return item
        }
    }

    /// Where a held file is now, even if it was renamed or moved. `nil` when it is gone or in the Trash.
    public func resolve(_ item: HeldItem) -> URL? {
        switch item.kind {
        case .text:
            return nil
        case .own(let name):
            let file = folder.appending(path: name)
            return FileManager.default.fileExists(atPath: file.path) ? file : nil
        case .file(let bookmark):
            var stale = false
            guard let file = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &stale),
                  FileManager.default.fileExists(atPath: file.path), !file.pathComponents.contains(".Trash")
            else { return nil }
            return file
        }
    }

    private func add(_ kind: HeldKind, title: String, now: Date, replacing old: HeldItem?) throws -> HeldItem {
        let item = HeldItem(id: UUID(), kind: kind, title: title, addedAt: now)
        held.removeAll { $0.id == old?.id }
        held.append(item)
        try save()
        return item
    }

    private func forget(_ item: HeldItem) {
        guard case .own(let name) = item.kind else { return }
        let file = folder.appending(path: name)
        try? FileManager.default.removeItem(at: file)
        // Its inbox goes too, once nothing is left in it.
        if name.contains("/") { rmdir(file.deletingLastPathComponent().path) }
    }

    private func save() throws {
        try JSONEncoder().encode(held).write(to: list, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: list.path)
    }
}
