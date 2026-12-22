import Foundation

/// Reads JSON while remembering where everything is, so that one entry can be
/// added or taken out without touching a single other character.
struct JSONText {
    struct Node {
        enum Kind {
            case object([(key: String, value: Node, start: Int)])
            case array([Node])
            case other
        }
        let kind: Kind
        let range: Range<Int>

        subscript(key: String) -> Node? {
            guard case .object(let members) = kind else { return nil }
            return members.last { $0.key == key }?.value
        }
        var elements: [Node]? { if case .array(let nodes) = kind { nodes } else { nil } }
        var isObject: Bool { if case .object = kind { true } else { false } }
    }

    private(set) var bytes: [UInt8]
    private var at = 0

    init(_ data: Data) { bytes = Array(data) }

    func string(_ node: Node?) -> String? {
        guard let node, bytes[node.range.lowerBound] == UInt8(ascii: "\"") else { return nil }
        return try? JSONDecoder().decode(String.self, from: Data(bytes[node.range]))
    }

    // MARK: Reading

    mutating func parse() throws -> Node {
        // Foundation is the judge of what is valid. This reader only finds the places.
        guard (try? JSONSerialization.jsonObject(with: Data(bytes))) != nil else { throw HookError.notUnderstood }
        at = 0
        return try value()
    }

    private mutating func space() {
        while at < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[at]) { at += 1 }
    }

    private mutating func take(_ character: Character) -> Bool {
        space()
        guard at < bytes.count, bytes[at] == character.asciiValue else { return false }
        at += 1
        return true
    }

    private mutating func value() throws -> Node {
        space()
        let start = at
        if take("{") {
            var members: [(key: String, value: Node, start: Int)] = []
            while !take("}") {
                guard members.isEmpty || take(",") else { throw HookError.notUnderstood }
                space()
                let keyStart = at
                let key = try value()
                guard let name = string(key), take(":") else { throw HookError.notUnderstood }
                members.append((name, try value(), keyStart))
            }
            return Node(kind: .object(members), range: start..<at)
        }
        if take("[") {
            var nodes: [Node] = []
            while !take("]") {
                guard nodes.isEmpty || take(",") else { throw HookError.notUnderstood }
                nodes.append(try value())
            }
            return Node(kind: .array(nodes), range: start..<at)
        }
        if take("\"") {
            while at < bytes.count, bytes[at] != UInt8(ascii: "\"") { at += bytes[at] == UInt8(ascii: "\\") ? 2 : 1 }
            at += 1
        } else {
            while at < bytes.count, !",]} \t\r\n".utf8.contains(bytes[at]) { at += 1 }
        }
        guard at > start, at <= bytes.count else { throw HookError.notUnderstood }
        return Node(kind: .other, range: start..<at)
    }

    // MARK: Changing

    /// Adds `text` as the last thing inside an object or array, indented like its neighbours.
    mutating func append(_ text: String, to node: Node) {
        let last: (start: Int, end: Int)? = switch node.kind {
        case .object(let members): members.last.map { ($0.start, $0.value.range.upperBound) }
        case .array(let nodes): nodes.last.map { ($0.range.lowerBound, $0.range.upperBound) }
        case .other: nil
        }
        if let last {
            let inner = indentation(at: last.start)
            bytes.insert(contentsOf: Array((",\n" + inner + indented(text, by: inner)).utf8), at: last.end)
        } else {
            let outer = indentation(at: node.range.lowerBound)
            let inner = outer + "  "
            bytes.replaceSubrange(node.range.lowerBound + 1..<node.range.upperBound - 1, with: Array(("\n" + inner + indented(text, by: inner) + "\n" + outer).utf8))
        }
    }

    /// Takes out the entry at `index`, together with its comma.
    mutating func remove(_ index: Int, from node: Node) {
        let spans: [Range<Int>] = switch node.kind {
        case .object(let members): members.map { $0.start..<$0.value.range.upperBound }
        case .array(let nodes): nodes.map(\.range)
        case .other: []
        }
        if index > 0 {
            bytes.removeSubrange(spans[index - 1].upperBound..<spans[index].upperBound)
        } else if spans.count > 1 {
            bytes.removeSubrange(spans[0].lowerBound..<spans[1].lowerBound)
        } else {
            bytes.removeSubrange(node.range.lowerBound + 1..<node.range.upperBound - 1)
        }
    }

    private func indentation(at position: Int) -> String {
        let start = bytes[..<position].lastIndex(of: 0x0A).map { $0 + 1 } ?? 0
        return String(decoding: bytes[start..<position].prefix { $0 == 0x20 || $0 == 0x09 }, as: UTF8.self)
    }

    private func indented(_ text: String, by indent: String) -> String {
        text.replacingOccurrences(of: "\n", with: "\n" + indent)
    }
}
