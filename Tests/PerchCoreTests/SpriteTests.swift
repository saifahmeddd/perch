import CoreGraphics
import Foundation
import Testing
@testable import PerchCore

let pip = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Birds/pip").standardized

/// A throwaway folder that is removed when the test ends.
final class Folder {
    let url = FileManager.default.temporaryDirectory.appending(path: "perch-\(UUID().uuidString)")
    init() { try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult func write(_ name: String, _ text: String) -> URL {
        let file = url.appending(path: name)
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(text.utf8).write(to: file)
        return file
    }

    func read(_ name: String) -> String? { try? String(contentsOf: url.appending(path: name), encoding: .utf8) }
    var names: [String] { (try? FileManager.default.contentsOfDirectory(atPath: url.path).sorted()) ?? [] }
}

@Test func everyBirdInTheGalleryLoads() throws {
    let folders = try FileManager.default.contentsOfDirectory(at: pip.deletingLastPathComponent(), includingPropertiesForKeys: nil).filter(\.hasDirectoryPath)
    let names = try folders.map { try BirdSheet(folder: $0).name }
    #expect(names.contains("Pip") && Set(names).count == names.count)
}

@Test func theIncludedBirdHasEveryPose() throws {
    let bird = try BirdSheet(folder: pip)
    #expect(bird.name == "Pip")
    for mood in Mood.allCases where mood != .hidden {
        let frame = bird.frame(mood, tick: 0, blink: false)
        #expect(frame.width == 16 && frame.height == 15)
    }
}

@Test func movingPosesChangeAndStillOnesDoNot() throws {
    let bird = try BirdSheet(folder: pip)
    for mood in [Mood.wander, .nap, .fly, .hop] {
        #expect(bird.index(mood, tick: 0, blink: false) != bird.index(mood, tick: 1, blink: false))
    }
    for mood in [Mood.sit, .holdNote, .beg] {
        #expect(bird.index(mood, tick: 0, blink: false) == bird.index(mood, tick: 1, blink: false))
    }
    #expect(bird.index(.sit, tick: 0, blink: true) != bird.index(.sit, tick: 0, blink: false))
}

@Test func aBirdWithoutANapIsRefusedByName() throws {
    let folder = Folder()
    try FileManager.default.copyItem(at: pip.appending(path: "sheet.png"), to: folder.url.appending(path: "sheet.png"))
    let text = try String(contentsOf: pip.appending(path: "bird.json"), encoding: .utf8)
    folder.write("bird.json", text.replacingOccurrences(of: "\"nap\"", with: "\"nope\""))
    #expect(throws: BirdSheetError.missing("nap")) { try BirdSheet(folder: folder.url) }
    folder.write("bird.json", text.replacingOccurrences(of: "\"nap\": [", with: "\"nap\": [99, "))
    #expect(throws: BirdSheetError.missing("nap")) { try BirdSheet(folder: folder.url) }
    folder.write("bird.json", "{")
    #expect(throws: BirdSheetError.unreadable) { try BirdSheet(folder: folder.url) }
}
