import Foundation
import Testing
@testable import PerchCore

private let noon = Date(timeIntervalSince1970: 1_798_000_000)
private let day: TimeInterval = 24 * 60 * 60

@Test func itemsStayForOneDayAndTheOriginalStaysForever() throws {
    let folder = Folder()
    let file = folder.write("letter.txt", "hello")
    let nest = Nest(folder: folder.url.appending(path: "nest"))
    try nest.hold(file: file, now: noon)
    #expect(nest.items(now: noon + day - 60).map(\.title) == ["letter.txt"])
    #expect(nest.items(now: noon + day).isEmpty)
    #expect(folder.read("letter.txt") == "hello")
}

@Test func theNewestComesFirstAndTheSameFileOnlyOnce() throws {
    let folder = Folder()
    let nest = Nest(folder: folder.url.appending(path: "nest"))
    try nest.hold(file: folder.write("a", "a"), now: noon)
    try nest.hold(text: "  Flight ref QX7 41B\nsecond line", now: noon + 1)
    try nest.hold(file: folder.write("a", "a"), now: noon + 2)
    #expect(nest.items(now: noon + 3).map(\.title) == ["a", "Flight ref QX7 41B"])
}

@Test func aRenamedFileIsStillFoundAndADeletedOneIsNot() throws {
    let folder = Folder()
    let file = folder.write("draft.txt", "x")
    let nest = Nest(folder: folder.url.appending(path: "nest"))
    let item = try nest.hold(file: file, now: noon)
    let renamed = folder.url.appending(path: "final.txt")
    try FileManager.default.moveItem(at: file, to: renamed)
    #expect(nest.resolve(item)?.resolvingSymlinksInPath() == renamed.resolvingSymlinksInPath())
    #expect(nest.items(now: noon).first?.title == "final.txt")
    try FileManager.default.removeItem(at: renamed)
    #expect(nest.resolve(item) == nil)
    #expect(nest.items(now: noon).count == 1)
}

@Test func itSurvivesARestart() throws {
    let folder = Folder()
    let home = folder.url.appending(path: "nest")
    try Nest(folder: home).hold(text: "remember me", now: noon)
    let item = try #require(Nest(folder: home).items(now: noon).first)
    #expect(item.kind == .text("remember me"))
    let attributes = try FileManager.default.attributesOfItem(atPath: home.path)
    #expect(attributes[.posixPermissions] as? Int == 0o700)
}

@Test func releasingAPictureRemovesOnlyOurCopy() throws {
    let folder = Folder()
    let nest = Nest(folder: folder.url.appending(path: "nest"))
    let picture = try nest.hold(image: Data("png".utf8), now: noon)
    let copy = try #require(nest.resolve(picture))
    #expect(FileManager.default.fileExists(atPath: copy.path))
    let file = folder.write("keep.txt", "x")
    let held = try nest.hold(file: file, now: noon)
    try nest.release(picture.id)
    try nest.release(held.id)
    #expect(!FileManager.default.fileExists(atPath: copy.path))
    #expect(folder.read("keep.txt") == "x")
    #expect(nest.items(now: noon).isEmpty)
}

@Test func anExpiredPictureIsCleanedUp() throws {
    let folder = Folder()
    let nest = Nest(folder: folder.url.appending(path: "nest"))
    let copy = try #require(nest.resolve(try nest.hold(image: Data("png".utf8), now: noon)))
    _ = nest.items(now: noon + day)
    #expect(!FileManager.default.fileExists(atPath: copy.path))
}

@Test func aDamagedListIsSetAsideNotLost() throws {
    let folder = Folder()
    folder.write("nest/nest.json", "{ broken")
    let nest = Nest(folder: folder.url.appending(path: "nest"))
    #expect(nest.items(now: noon).isEmpty)
    #expect(folder.read("nest/nest.broken.json") == "{ broken")
    try nest.hold(text: "still works", now: noon)
    #expect(nest.items(now: noon).count == 1)
}

@Test func whatOnlyLivesInTheNestGoesWithIt() throws {
    let folder = Folder()
    let nest = Nest(folder: folder.url)
    let inbox = try nest.inbox()
    let photo = inbox.appending(path: "IMG 1.heic")
    try Data("x".utf8).write(to: photo)
    let smaller = inbox.appending(path: "IMG 1 (small).jpg")
    try Data("y".utf8).write(to: smaller)
    let now = Date()
    let first = try nest.hold(file: photo, now: now)
    let second = try nest.hold(file: smaller, now: now)
    #expect(first.title == "IMG 1.heic" && nest.resolve(first)?.lastPathComponent == "IMG 1.heic")
    try nest.release(first.id)
    #expect(!FileManager.default.fileExists(atPath: photo.path) && nest.resolve(second) != nil)
    #expect(Nest(folder: folder.url).items(now: now + Nest.keepFor).isEmpty)
    #expect(!FileManager.default.fileExists(atPath: inbox.path))
    #expect(folder.names == ["nest.json"])
}
