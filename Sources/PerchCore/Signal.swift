import Foundation

/// What `perch-notify` tells the app.
public struct Signal: Codable, Equatable, Sendable {
    public var title: String
    /// The programs above the one that called, nearest first. One of them is the app to bring forward.
    public var parents: [Int32]

    public init(title: String, parents: [Int32]) {
        self.title = title
        self.parents = parents
    }
}

/// Turns what Claude Code or Codex sends to a hook into one short sentence.
public func agentTitle(event: Data) -> String? {
    struct Event: Decodable {
        let hook_event_name: String
        let cwd: String?
        let transcript_path: String?
        /// Only Codex sends this.
        let turn_id: String?
    }
    guard let event = try? JSONDecoder().decode(Event.self, from: event) else { return nil }
    let agent = event.turn_id != nil || event.transcript_path?.contains("/.codex") == true ? "Codex" : "Claude"
    let place = event.cwd.map { " in " + URL(filePath: $0).lastPathComponent } ?? ""
    return switch event.hook_event_name {
    case "Stop": "\(agent) finished\(place)"
    case "PermissionRequest": "\(agent) needs you\(place)"
    default: nil
    }
}

/// Programs you sit in front of. Closing one is not news.
private let interactive: Set = [
    "vi", "vim", "nvim", "nano", "emacs", "hx", "less", "more", "man", "top", "htop", "btop", "ssh", "mosh", "tmux", "screen",
    "claude", "codex", "gemini", "psql", "mysql", "sqlite3", "lazygit", "tig", "watch", "tail", "fg", "zsh", "bash", "fish",
]

public func commandTitle(_ command: String, status: Int, seconds: Int) -> String? {
    var words = command.split(separator: " ")
    // Leaves out "API_KEY=abc" in front of a command.
    while let first = words.first, first.contains("="), !first.hasPrefix("=") { words.removeFirst() }
    // 130 is Ctrl-C: you were there.
    guard seconds >= 30, status != 130, let first = words.first,
          !interactive.contains(URL(filePath: String(first)).lastPathComponent) else { return nil }
    var name = ""
    for word in words {
        guard name.count + word.count < 30 || name.isEmpty else {
            name += "…"
            break
        }
        name += (name.isEmpty ? "" : " ") + word.prefix(40)
    }
    return "\(name) \(status == 0 ? "finished" : "failed")"
}

/// Browsers download to a temporary name and rename it at the end. This watches for that moment.
public struct DownloadTracker {
    private let longerThan: TimeInterval
    private var started: [URL: Date] = [:]
    /// A long download whose temporary file just went away, and a file that just appeared.
    /// They belong together when both happen within two seconds, in either order.
    private var ended: (folder: URL, at: Date)?
    private var appeared: (file: URL, at: Date)?

    public init(longerThan: TimeInterval = 30) { self.longerThan = longerThan }

    private static func isTemporary(_ file: URL) -> Bool {
        ["crdownload", "download", "part", "partial", "opdownload"].contains(file.pathExtension.lowercased())
    }

    /// Tell it about every change in the folder. Returns the finished file, once.
    public mutating func see(_ file: URL, exists: Bool, now: Date) -> URL? {
        // Safari downloads into a folder: "movie.mp4.download/movie.mp4".
        if Self.isTemporary(file.deletingLastPathComponent()) {
            return exists ? see(file.deletingLastPathComponent(), exists: true, now: now) : nil
        }
        let folder = file.deletingLastPathComponent().standardizedFileURL
        if Self.isTemporary(file) {
            if exists {
                started[file] = started[file] ?? now
            } else if let start = started.removeValue(forKey: file), now.timeIntervalSince(start) >= longerThan {
                ended = (folder, now)
                if let appeared, appeared.file.deletingLastPathComponent().standardizedFileURL == folder {
                    return pair(appeared.file, at: appeared.at, now: now)
                }
            }
            return nil
        }
        guard exists, !file.lastPathComponent.hasPrefix(".") else { return nil }
        if let ended, ended.folder == folder, let found = pair(file, at: ended.at, now: now) { return found }
        appeared = (file, now)
        return nil
    }

    private mutating func pair(_ file: URL, at other: Date, now: Date) -> URL? {
        guard now.timeIntervalSince(other) <= 2 else { return nil }
        (ended, appeared) = (nil, nil)
        return file
    }
}
