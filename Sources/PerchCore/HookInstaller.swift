import Foundation

public enum HookError: Error, Equatable { case notUnderstood }

/// Adds Perch to the hooks of Claude Code or Codex, next to whatever is already there.
/// Both keep them in the same shape.
public enum HookInstaller {
    public static let events = ["Stop", "PermissionRequest"]

    public static func merged(settings: Data, helperPath: String) throws -> Data {
        let empty = settings.allSatisfy { [0x20, 0x09, 0x0A, 0x0D].contains($0) }
        var text = JSONText(empty ? Data("{}\n".utf8) : settings)
        // Perch was moved since: the old line would call something that is no longer there.
        if !isInstalled(settings: Data(text.bytes), helperPath: helperPath) {
            text = JSONText(try removed(settings: Data(text.bytes), helperPath: helperPath))
        }
        let quoted = String(decoding: try JSONEncoder.plain.encode(command(helperPath)), as: UTF8.self)
        let group = """
        {
          "hooks": [
            {
              "type": "command",
              "command": \(quoted)
            }
          ]
        }
        """
        for event in events {
            let root = try text.parse()
            guard root.isObject else { throw HookError.notUnderstood }
            guard let hooks = root["hooks"] else {
                text.append("\"hooks\": {\n  \"\(event)\": [\n    \(group.replacingOccurrences(of: "\n", with: "\n    "))\n  ]\n}", to: root)
                continue
            }
            guard hooks.isObject else { throw HookError.notUnderstood }
            guard let list = hooks[event] else {
                text.append("\"\(event)\": [\n  \(group.replacingOccurrences(of: "\n", with: "\n  "))\n]", to: hooks)
                continue
            }
            guard list.elements != nil else { throw HookError.notUnderstood }
            if find(event, in: text, root: root, where: { $0 == command(helperPath) }) == nil { text.append(group, to: list) }
        }
        return Data(text.bytes)
    }

    public static func removed(settings: Data, helperPath: String) throws -> Data {
        var text = JSONText(settings)
        for event in events {
            while true {
                let root = try text.parse()
                guard let (group, entry) = find(event, in: text, root: root, where: { $0 == command(helperPath) || isAnyPerch($0) }),
                      let hooks = root["hooks"], let list = hooks[event], let groups = list.elements,
                      let entries = groups[group]["hooks"], case .object(let named) = hooks.kind, case .object(let all) = root.kind
                else { break }
                // Take out the smallest thing that leaves nothing empty behind.
                if entries.elements?.count ?? 0 > 1 {
                    text.remove(entry, from: entries)
                } else if groups.count > 1 {
                    text.remove(group, from: list)
                } else if named.count > 1, let index = named.firstIndex(where: { $0.key == event }) {
                    text.remove(index, from: hooks)
                } else if let index = all.firstIndex(where: { $0.key == "hooks" }) {
                    text.remove(index, from: root)
                }
            }
        }
        return Data(text.bytes)
    }

    public static func isInstalled(settings: Data, helperPath: String) -> Bool {
        var text = JSONText(settings)
        guard let root = try? text.parse() else { return false }
        return events.allSatisfy { find($0, in: text, root: root, where: { $0 == command(helperPath) }) != nil }
    }

    /// Where our own entry is: which group, and which hook in it.
    private static func find(_ event: String, in text: JSONText, root: JSONText.Node, where isOurs: (String) -> Bool) -> (Int, Int)? {
        for (group, node) in (root["hooks"]?[event]?.elements ?? []).enumerated() {
            for (entry, hook) in (node["hooks"]?.elements ?? []).enumerated() where text.string(hook["command"]).map(isOurs) == true {
                return (group, entry)
            }
        }
        return nil
    }

    /// Our helper, wherever Perch was when the line was added.
    private static func isAnyPerch(_ command: String) -> Bool {
        command.trimmingCharacters(in: ["'"]).hasSuffix("/Perch.app/Contents/MacOS/perch-notify")
    }

    private static func command(_ path: String) -> String {
        path.contains(where: { !($0.isLetter || $0.isNumber || "/._-".contains($0)) })
            ? "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'" : path
    }
}

private extension JSONEncoder {
    static let plain: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return encoder
    }()
}
