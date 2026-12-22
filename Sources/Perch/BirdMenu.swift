import AppKit
import PerchCore

/// Right-click the bird. Four switches, one tip and the way out.
@MainActor final class BirdMenu: NSObject {
    private let birds: [BirdSheet]
    private let choose: (BirdSheet) -> Void
    private let alerts: () -> Void

    init(birds: [BirdSheet], choose: @escaping (BirdSheet) -> Void, alerts: @escaping () -> Void) {
        (self.birds, self.choose, self.alerts) = (birds, choose, alerts)
    }

    func make() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, on: Bool = false, to target: NSMenu? = nil) -> NSMenuItem {
            let item = (target ?? menu).addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            return item
        }
        _ = add("Sound", #selector(sound), on: Settings.sound)
        _ = add("Come to My Drags", #selector(drags), on: Settings.comesToDrags)
        _ = add("Claude and Codex Alerts", #selector(agents), on: isListening)
        _ = add("Open at Login", #selector(login), on: Settings.opensAtLogin)
        menu.addItem(.separator())
        if birds.count > 1 {
            let list = NSMenu()
            for (index, bird) in birds.enumerated() { add(bird.name, #selector(pick(_:)), on: bird.name == Settings.bird, to: list).tag = index }
            menu.setSubmenu(list, for: menu.addItem(withTitle: "Bird", action: nil, keyEquivalent: ""))
        }
        _ = add("Alerts for Long Commands…", #selector(commands))
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return menu
    }

    private var isListening: Bool { !Agent.present.isEmpty && Agent.present.allSatisfy(\.isInstalled) }

    @objc private func sound() {
        Settings.sound.toggle()
        if Settings.sound { Chirp.play() }
    }

    @objc private func drags() { Settings.comesToDrags.toggle() }
    @objc private func pick(_ item: NSMenuItem) { choose(birds[item.tag]) }
    @objc private func agents() { isListening ? change(Agent.present) { try $0.remove() } : alerts() }

    @objc private func login() {
        do {
            try Settings.toggleLogin()
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    @objc private func commands() {
        let line = "source <('\(Agent.helper)' zsh)"
        let tip = NSAlert()
        tip.messageText = "Know when a long command ends"
        tip.informativeText = "Add this line to the file .zshrc in your home folder, then open a new terminal window. Commands that take more than 30 seconds will send the bird.\n\n\(line)"
        tip.addButton(withTitle: "Copy Line")
        tip.addButton(withTitle: "Close")
        NSApp.activate()
        guard tip.runModal() == .alertFirstButtonReturn else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(line, forType: .string)
    }
}
