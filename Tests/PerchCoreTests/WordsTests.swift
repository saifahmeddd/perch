import Foundation
import Testing
@testable import PerchCore

@Test func sheNoticesWhatYouGaveHer() {
    #expect(greeting(for: .file(bookmark: Data()), at: URL(filePath: "/a.png")) == "Ooh, a picture!")
    #expect(greeting(for: .file(bookmark: Data()), at: URL(filePath: "/a.pdf")) == "Ooh, a PDF!")
    #expect(greeting(for: .file(bookmark: Data()), at: URL(filePath: "/a.mov")) == "Ooh, a film!")
    #expect(greeting(for: .file(bookmark: Data()), at: URL(filePath: "/a.mp3")) == "Ooh, a tune!")
    #expect(greeting(for: .file(bookmark: Data()), at: URL(filePath: "/usr", directoryHint: .isDirectory)) == "A whole folder!")
    #expect(greeting(for: .file(bookmark: Data()), at: URL(filePath: "/a.xyz")) == "Ooh, what's this?")
    #expect(greeting(for: .file(bookmark: Data()), at: nil) == "Ooh, what's this?")
    #expect(greeting(for: .own(fileName: "x.png"), at: URL(filePath: "/x.png")) == "Ooh, a picture!")
}

@Test func wordsAndLinksAreDifferentThings() {
    #expect(greeting(for: .text("hello there"), at: nil) == "Nice words!")
    #expect(greeting(for: .text("https://example.com/x"), at: nil) == "Ooh, a link!")
    #expect(greeting(for: .text("see https://example.com"), at: nil) == "Nice words!")
}
