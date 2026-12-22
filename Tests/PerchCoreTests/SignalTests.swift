import Foundation
import Testing
@testable import PerchCore

private func title(_ json: String, _ agent: String = "Claude") -> String? { agentTitle(event: Data(json.utf8), agent: agent) }

@Test func agentsSayWhatTheyWant() {
    #expect(title(#"{"hook_event_name":"Stop","cwd":"/Users/sam/dev/shop"}"#) == "Claude finished in shop")
    #expect(title(#"{"hook_event_name":"PermissionRequest","cwd":"/Users/sam/dev/shop","tool_name":"Bash"}"#, "Codex") == "Codex needs you in shop")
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
