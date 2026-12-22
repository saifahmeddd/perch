import Foundation
import Testing
@testable import PerchCore

private let helper = "/Applications/Perch.app/Contents/MacOS/perch-notify"

private func object(_ data: Data) throws -> NSDictionary {
    try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
}

private func commands(_ data: Data, _ event: String) throws -> [String] {
    let hooks = try object(data)["hooks"] as? [String: [[String: Any]]] ?? [:]
    return (hooks[event] ?? []).flatMap { $0["hooks"] as? [[String: Any]] ?? [] }.compactMap { $0["command"] as? String }
}

private let busy = Data("""
{
  "model": "opus",
  "zoom": 1.50,
  "note": "caf\\u00e9 \\/ \\"quoted\\"",
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "say done"
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": []
      }
    ]
  },
  "empty": {},
  "none": null
}

""".utf8)

@Test func yourOwnHooksAllStay() throws {
    let after = try HookInstaller.merged(settings: busy, helperPath: helper)
    #expect(try commands(after, "Stop") == ["say done", helper])
    #expect(try commands(after, "PermissionRequest") == [helper])
    #expect(try object(after)["hooks"].map { ($0 as! NSDictionary)["PreToolUse"] != nil } == true)
    #expect(HookInstaller.isInstalled(settings: after, helperPath: helper))
    #expect(!HookInstaller.isInstalled(settings: busy, helperPath: helper))
}

@Test func everythingElseKeepsItsOrderAndSpelling() throws {
    let after = String(decoding: try HookInstaller.merged(settings: busy, helperPath: helper), as: UTF8.self)
    #expect(after.hasPrefix("{\n  \"model\": \"opus\",\n  \"zoom\": 1.50,\n  \"note\": \"caf\\u00e9 \\/ \\\"quoted\\\"\",\n  \"hooks\": {\n"))
    #expect(after.hasSuffix("  \"empty\": {},\n  \"none\": null\n}\n"))
}

@Test func addingTwiceIsAddingOnceAndRemovingRestores() throws {
    let once = try HookInstaller.merged(settings: busy, helperPath: helper)
    #expect(try HookInstaller.merged(settings: once, helperPath: helper) == once)
    #expect(try HookInstaller.removed(settings: once, helperPath: helper) == busy)
}

@Test func aMissingOrEmptyFileIsAFreshStart() throws {
    for start in ["", "  \n", "{}"] {
        let after = try HookInstaller.merged(settings: Data(start.utf8), helperPath: helper)
        #expect(try commands(after, "Stop") == [helper])
        #expect(try object(HookInstaller.removed(settings: after, helperPath: helper)) == [:])
    }
}

@Test func whatItDoesNotUnderstandItDoesNotTouch() {
    for bad in ["{", "[]", "{\"hooks\": []}", "{\"hooks\": {\"Stop\": 3}}", "{\"a\": 1,}", "{} trailing", "// comment\n{}", "{\"a\" 1}", "nope"] {
        #expect(throws: HookError.notUnderstood, "\(bad)") { try HookInstaller.merged(settings: Data(bad.utf8), helperPath: helper) }
    }
}

@Test func aPathWithSpacesStillRuns() throws {
    let spaced = "/Users/sam/My Apps/Perch.app/Contents/MacOS/perch-notify"
    let after = try HookInstaller.merged(settings: Data("{}".utf8), helperPath: spaced)
    #expect(try commands(after, "Stop") == ["'\(spaced)'"])
    #expect(HookInstaller.isInstalled(settings: after, helperPath: spaced))
}

@Test func movingTheAppLeavesNoDeadLineBehind() throws {
    let old = "/Users/sam/My Apps/Perch.app/Contents/MacOS/perch-notify"
    let before = try HookInstaller.merged(settings: busy, helperPath: old)
    #expect(!HookInstaller.isInstalled(settings: before, helperPath: helper))
    let after = try HookInstaller.merged(settings: before, helperPath: helper)
    #expect(try commands(after, "Stop") == ["say done", helper] && commands(after, "PermissionRequest") == [helper])
    #expect(try HookInstaller.removed(settings: before, helperPath: helper) == busy)
}
