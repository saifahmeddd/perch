import Foundation
import UniformTypeIdentifiers

/// What she says when you hand her something.
public func greeting(for kind: HeldKind, at file: URL?) -> String {
    if case .text(let words) = kind {
        let isLink = !words.contains(where: \.isWhitespace) && ["http", "https"].contains(URL(string: words)?.scheme)
        return isLink ? "Ooh, a link!" : "Nice words!"
    }
    guard let file else { return "Ooh, what's this?" }
    if file.hasDirectoryPath { return "A whole folder!" }
    let type = UTType(filenameExtension: file.pathExtension.lowercased()) ?? .data
    let names: [(UTType, String)] = [(.pdf, "a PDF"), (.image, "a picture"), (.movie, "a film"), (.audio, "a tune")]
    return names.first { type.conforms(to: $0.0) }.map { "Ooh, \($0.1)!" } ?? "Ooh, what's this?"
}
