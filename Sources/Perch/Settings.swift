import AppKit
import PerchCore
import ServiceManagement

/// Five switches. That is all of them.
@MainActor enum Settings {
    static func start() { UserDefaults.standard.register(defaults: ["sound": true, "drags": true, "hides": true]) }

    static var sound: Bool {
        get { UserDefaults.standard.bool(forKey: "sound") }
        set { UserDefaults.standard.set(newValue, forKey: "sound") }
    }

    static var comesToDrags: Bool {
        get { UserDefaults.standard.bool(forKey: "drags") }
        set { UserDefaults.standard.set(newValue, forKey: "drags") }
    }

    /// Off when you want her on screen whatever happens, for example in your own recordings.
    static var hides: Bool {
        get { UserDefaults.standard.bool(forKey: "hides") }
        set { UserDefaults.standard.set(newValue, forKey: "hides") }
    }

    static var opensAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    static func toggleLogin() throws {
        if opensAtLogin { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
    }

    /// Where you put her, if you did.
    static var place: CGPoint? {
        get { UserDefaults.standard.string(forKey: "place").map(NSPointFromString) }
        set { UserDefaults.standard.set(newValue.map(NSStringFromPoint), forKey: "place") }
    }

    static var bird: String {
        get { UserDefaults.standard.string(forKey: "bird") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "bird") }
    }

    static var hasMet: Bool {
        get { UserDefaults.standard.bool(forKey: "met") }
        set { UserDefaults.standard.set(newValue, forKey: "met") }
    }
}

/// Claude Code and Codex keep their hooks in one file each.
struct Agent {
    let name: String
    let file: URL

    static let all = [
        Agent(name: "Claude", file: .homeDirectory.appending(path: ".claude/settings.json")),
        Agent(name: "Codex", file: .homeDirectory.appending(path: ".codex/hooks.json")),
    ]
    /// Only the ones you use.
    static var present: [Agent] {
        all.filter { FileManager.default.fileExists(atPath: $0.file.deletingLastPathComponent().path) }
    }

    static var helper: String { Bundle.main.executableURL!.deletingLastPathComponent().appending(path: "perch-notify").path }

    private var text: Data { (try? Data(contentsOf: file)) ?? Data() }
    var isInstalled: Bool { HookInstaller.isInstalled(settings: text, helperPath: Self.helper) }

    func install() throws { try change(HookInstaller.merged) }
    func remove() throws { try change(HookInstaller.removed) }

    /// Saves a dated copy first, then writes into the same file, so links and permissions stay as they are.
    private func change(_ edit: (Data, String) throws -> Data) throws {
        let exists = FileManager.default.fileExists(atPath: file.path)
        let old = exists ? try Data(contentsOf: file) : Data()
        let new = try edit(old, Self.helper)
        guard new != old else { return }
        if exists {
            let stamp = Date().formatted(.verbatim("\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .current))
            let copy = file.deletingPathExtension().lastPathComponent + ".before-perch-\(stamp).json"
            try FileManager.default.copyItem(at: file.resolvingSymlinksInPath(), to: file.deletingLastPathComponent().appending(path: copy))
        }
        try new.write(to: file.resolvingSymlinksInPath())
    }
}
