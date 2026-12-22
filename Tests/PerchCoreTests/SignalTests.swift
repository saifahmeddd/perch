import Foundation
import Testing
@testable import PerchCore

private func title(_ json: String) -> String? { agentTitle(event: Data(json.utf8)) }

@Test func agentsSayWhatTheyWant() {
    #expect(title(#"{"hook_event_name":"Stop","cwd":"/Users/sam/dev/shop"}"#) == "Claude finished in shop")
    #expect(title(#"{"hook_event_name":"PermissionRequest","cwd":"/Users/sam/dev/shop","tool_name":"Bash"}"#) == "Claude needs you in shop")
    #expect(title(#"{"hook_event_name":"Stop","cwd":"/dev/shop","turn_id":"7"}"#) == "Codex finished in shop")
    #expect(title(#"{"hook_event_name":"Stop","cwd":"/dev/shop","transcript_path":"/Users/sam/.codex/sessions/x"}"#) == "Codex finished in shop")
    #expect(title(#"{"hook_event_name":"Stop"}"#) == "Claude finished")
    #expect(title(#"{"hook_event_name":"PreToolUse","cwd":"/x"}"#) == nil)
    #expect(title("nonsense") == nil)
}

@Test func onlyLongCommandsAreWorthMentioning() {
    #expect(commandTitle("npm run build", status: 0, seconds: 29) == nil)
    #expect(commandTitle("npm run build", status: 0, seconds: 30) == "npm run build finished")
    #expect(commandTitle("  cargo test --all --release --features everything", status: 101, seconds: 90) == "cargo test --all --release… failed")
    #expect(commandTitle("vim notes.md", status: 0, seconds: 900) == nil)
    #expect(commandTitle("sleep 40", status: 130, seconds: 35) == nil)
    #expect(commandTitle("API_KEY=abc123 ./deploy", status: 0, seconds: 60) == "./deploy finished")
    #expect(commandTitle("", status: 0, seconds: 60) == nil)
}

private let folder = URL(filePath: "/Users/sam/Downloads")
private let noon = Date(timeIntervalSince1970: 1_798_000_000)

@Test func aLongDownloadIsAnnouncedOnce() {
    for (part, whole) in [("Unconfirmed 39.crdownload", "big.zip"), ("big.zip.download", "big.zip"), ("big.Xy12.zip.part", "big.zip")] {
        var tracker = DownloadTracker()
        let (part, whole) = (folder.appending(path: part), folder.appending(path: whole))
        #expect(tracker.see(part, exists: true, now: noon) == nil)
        #expect(tracker.see(part, exists: true, now: noon + 20) == nil)
        #expect(tracker.see(part, exists: false, now: noon + 31) == nil)
        #expect(tracker.see(whole, exists: true, now: noon + 31.2) == whole)
        #expect(tracker.see(whole, exists: true, now: noon + 31.3) == nil)
    }
}

@Test func theFinishedFileMayBeSeenFirst() {
    var tracker = DownloadTracker()
    let (part, whole) = (folder.appending(path: "Unconfirmed 1.crdownload"), folder.appending(path: "a.zip"))
    _ = tracker.see(part, exists: true, now: noon)
    #expect(tracker.see(whole, exists: true, now: noon + 40) == nil)
    #expect(tracker.see(part, exists: false, now: noon + 40.1) == whole)
}

@Test func shortCancelledAndUnrelatedFilesStayQuiet() {
    var tracker = DownloadTracker()
    let part = folder.appending(path: "a.crdownload")
    _ = tracker.see(part, exists: true, now: noon)
    _ = tracker.see(part, exists: false, now: noon + 10)
    #expect(tracker.see(folder.appending(path: "a.zip"), exists: true, now: noon + 10) == nil)
    _ = tracker.see(part, exists: true, now: noon + 100)
    _ = tracker.see(part, exists: false, now: noon + 200)
    #expect(tracker.see(folder.appending(path: "later.txt"), exists: true, now: noon + 204) == nil)
    #expect(tracker.see(folder.appending(path: ".DS_Store"), exists: true, now: noon + 200.5) == nil)
    #expect(tracker.see(folder.appending(path: "x/deep.txt"), exists: true, now: noon + 200.5) == nil)
}

@Test func onlyAFileDragCounts() {
    var watcher = DragWatcher()
    func look(_ down: Bool, _ count: Int, _ file: Bool, _ at: Double) -> Bool {
        watcher.look(buttonDown: down, clipboardCount: count, holdsFile: file, now: noon + at)
    }
    // Moving a window or selecting text: the button is down, the drag clipboard stays the same.
    #expect(!look(false, 5, true, 0) && !look(true, 5, true, 1) && !look(true, 5, true, 9) && !look(false, 5, true, 10))
    // Dragging text: the clipboard changes, but holds no file.
    #expect(!look(true, 6, false, 11) && !look(true, 6, false, 20) && !look(false, 6, false, 21))
    // A file: noticed after 0.4 seconds, over when the button comes up.
    #expect(!look(true, 6, false, 30) && !look(true, 7, true, 30.2) && !look(true, 7, true, 30.5))
    #expect(look(true, 7, true, 30.7) && look(true, 7, true, 50) && !look(false, 7, true, 51))
    // The same file again needs a new drag.
    #expect(!look(true, 7, true, 52) && !look(true, 7, true, 60))
}

@Test func signalsArriveOverTheSocket() async throws {
    let folder = Folder()
    let path = folder.url.appending(path: "p.sock").path
    let (signals, tell) = AsyncStream.makeStream(of: Signal.self)
    let listener = try SignalListener(path: path) { tell.yield($0) }
    let sent = Signal(title: "Claude finished in shop", parents: [3, 2, 1])
    #expect(send(Data("rubbish\n".utf8), to: path))
    #expect(send(try JSONEncoder().encode(sent), to: path))
    var arrived = signals.makeAsyncIterator()
    #expect(await arrived.next() == sent)
    listener.stop()
    #expect(!send(Data("x".utf8), to: path))
    #expect(!send(Data("x".utf8), to: folder.url.appending(path: "nobody.sock").path))
}

@Test func aSocketLeftBehindIsReplaced() throws {
    let folder = Folder()
    folder.write("p.sock", "left behind")
    let listener = try SignalListener(path: folder.url.appending(path: "p.sock").path) { _ in }
    listener.stop()
}
