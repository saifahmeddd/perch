import AppKit
import PerchCore

/// Looks around, asks the bird what to do, and draws it.
@MainActor final class Perch: NSObject, NSApplicationDelegate {
    private let window = BirdWindow()
    private let bubble = Bubble()
    private let nest = Nest(folder: perchFolder)
    private lazy var panel = PanelWindow(nest: nest)
    private lazy var menu = BirdMenu(birds: birds, choose: { [weak self] in self?.wear($0) }, alerts: { [weak self] in self?.setUpAlerts() }, roam: { [weak self] in self?.letRoam() })

    private var birds: [BirdSheet] = []
    private var sheet: BirdSheet!
    private var bird = Bird(now: Date())
    private var drags = DragWatcher()
    private var view = Scenery(ledge: Ledge(minX: 0, maxX: 0, y: 0), grounded: false, fullScreen: false)
    private var showtime = Steady()
    private var around: Surroundings?
    /// macOS says when this changes, which is much cheaper than asking.
    private var front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    private var viewedAt = Date.distantPast
    private var viewedPID: Int32?
    private var wasDown = false
    private var countedAt = Date.distantPast

    private var timer: Timer?
    private var listener: SignalListener?
    private var downloads: DownloadWatcher?

    // MARK: Starting

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 { return NSApp.terminate(nil) }
        Settings.start()
        birds = Self.loadBirds()
        guard let first = birds.first else { fatalError("Perch was installed without its birds") }
        wear(birds.first { $0.name == Settings.bird } ?? first)

        window.bird.clicked = { [weak self] in self?.click() }
        window.bird.rightClicked = { [weak self] event in
            guard let self else { return }
            NSMenu.popUpContextMenu(menu.make(isPlaced: bird.place != nil), with: event, for: window.bird)
        }
        window.bird.carriedAlong = { [weak self] in self?.carry(to: $0) }
        window.bird.dropped = { [weak self] in self?.catchDrop($0) ?? false }
        panel.setUpAlerts = { [weak self] in self?.setUpAlerts() }
        panel.finishedWhileClosed = { [weak self] in self?.bird.raise(Alert(title: $0, file: $1, raisedAt: Date())) }

        do {
            listener = try SignalListener(path: socketPath) { [weak self] signal in
                Task { @MainActor in self?.hear(signal) }
            }
        } catch {
            NSLog("Perch cannot listen for Claude, Codex or the terminal: %@", "\(error)")
        }
        downloads = DownloadWatcher { [weak self] file in
            self?.bird.raise(Alert(title: "\(file.lastPathComponent) is here", file: file, raisedAt: Date()))
        }

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(sleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(tick), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(frontChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        KillSwitch.start()
        bird.settle(at: Settings.place, now: Date())
        screensChanged()
        tick()
        window.orderFrontRegardless()
        if !Settings.hasMet {
            Settings.hasMet = true
            panel.open(.hello, beside: window.frame)
        }
    }

    /// Opening Perch again is how you reach her while she is out of sight.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        panel.open(.nest, beside: window.frame)
        // An open panel brings her back, and then it can go where she is.
        tick()
        panel.open(.nest, beside: window.frame)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { listener?.stop() }

    /// The birds that come with the app, then your own from ~/Library/Application Support/Perch/Birds.
    private static func loadBirds() -> [BirdSheet] {
        [Bundle.main.resourceURL?.appending(path: "Birds"), perchFolder.appending(path: "Birds")].compactMap { $0 }.flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { try? BirdSheet(folder: $0) }
        }
    }

    private func wear(_ bird: BirdSheet) {
        sheet = bird
        Settings.bird = bird.name
        panel.name = bird.name
        window.bird.setAccessibilityLabel(bird.name)
    }

    // MARK: Living

    @objc private func sleep() { timer?.invalidate() }

    @objc private func tick() {
        around = nil
        frame()
    }

    /// One picture of her. Four times a second she also looks around, which costs more than moving does.
    private func frame() {
        let now = Date()
        let around = around.flatMap { now.timeIntervalSince($0.now) < 0.25 ? $0 : nil } ?? lookAround(now)
        self.around = around
        var here = around
        here.now = now
        here.panelOpen = panel.isVisible
        if bird.step(here, ledge: view.ledge, cursor: NSEvent.mouseLocation), Settings.sound { Chirp.play() }
        draw(now, dragging: around.dragging)

        timer?.invalidate()
        let next = Timer(timeInterval: bird.pause, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.frame() } }
        next.tolerance = bird.pause / 5
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    @objc private func frontChanged(_ change: Notification) {
        front = (change.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
    }

    private func lookAround(_ now: Date) -> Surroundings {
        let sinceInput = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        look(at: front, now: now, isQuiet: sinceInput > 2)

        var around = Surroundings(now: now, lastInput: now - sinceInput, frontPID: front)
        around.grounded = view.grounded
        around.watching = Settings.hides && showtime.value
        around.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        around.dragging = isFileDragged(now)
        return around
    }

    /// Windows move while the mouse button is down, hardly ever otherwise, and never when nobody is there.
    private func look(at front: Int32?, now: Date, isQuiet: Bool) {
        // Her own Save and Choose windows are not something to stand on.
        guard front != ProcessInfo.processInfo.processIdentifier else { return }
        let often = NSEvent.pressedMouseButtons != 0 || (bird.pause < 0.1 && bird.mood != .flutter) ? 0.2 : showtime.isInDoubt ? 0.5 : isQuiet || view.fullScreen ? 2 : 0.9
        guard front != viewedPID || now.timeIntervalSince(viewedAt) > often else { return }
        (viewedPID, viewedAt) = (front, now)
        if let scenery = scenery(front: front, bird: Bird.size) { view = scenery }
        _ = showtime.see(isShowtime(front: front, fullScreen: view.fullScreen), at: now)
    }

    private func isFileDragged(_ now: Date) -> Bool {
        guard Settings.comesToDrags, !window.bird.isGivingAway else { return false }
        let isDown = NSEvent.pressedMouseButtons & 1 != 0
        // Asking for the clipboard is the most expensive thing she does, so only when it can matter.
        guard isDown || wasDown || now.timeIntervalSince(countedAt) > 2 else { return false }
        (wasDown, countedAt) = (isDown, now)
        let clipboard = NSPasteboard(name: .drag)
        return drags.look(buttonDown: isDown, clipboardCount: clipboard.changeCount,
                          holdsFile: isDown && clipboard.availableType(from: [.fileURL]) != nil, now: now)
    }

    private func draw(_ now: Date, dragging: Bool) {
        guard bird.mood != .hidden else {
            bubble.hide()
            return window.orderOut(nil)
        }
        let look = bird.look(at: now)
        // A mirrored "z" would be an "s".
        window.bird.show(sheet.frame(look.pose, tick: look.tick, blink: look.blink), facingRight: bird.facingRight && look.pose != .nap)
        window.bird.catching = dragging
        let place = CGPoint(x: bird.position.x.rounded(), y: (bird.position.y + look.lift).rounded())
        if window.frame.origin != place { window.setFrameOrigin(place) }
        if !window.isVisible { window.orderFrontRegardless() }

        if bird.mood == .hop, look.pose != .fly, let title = bird.alert?.title {
            bubble.say(title, above: CGRect(origin: bird.position, size: Bird.size))
        } else {
            bubble.hide()
        }
        window.bird.carried = bird.alert?.file
        let tip = bird.alert?.title
        if window.bird.toolTip != tip { window.bird.toolTip = tip }
    }

    // MARK: What happens to her

    /// You hold her by the middle.
    private func carry(to cursor: NSPoint?) {
        guard let cursor else {
            bird.putDown(on: view.ledge, now: Date())
            Settings.place = bird.place
            return tick()
        }
        if !bird.isHeld {
            panel.shut()
            bird.pickUp()
        }
        bird.carry(to: CGPoint(x: cursor.x - Bird.size.width / 2, y: cursor.y - Bird.size.height / 2))
        draw(Date(), dragging: false)
    }

    private func letRoam() {
        bird.letRoam()
        Settings.place = nil
        tick()
    }

    /// The screen she was put on may have been unplugged.
    @objc private func screensChanged() {
        guard let place = bird.place, !NSScreen.screens.contains(where: { $0.frame.contains(CGPoint(x: place.x + Bird.size.width / 2, y: place.y + Bird.size.height / 2)) }) else { return }
        bird.letRoam()
    }

    private func hear(_ signal: Signal) {
        let app = signal.parents.first { NSRunningApplication(processIdentifier: $0)?.activationPolicy == .regular }
        bird.raise(Alert(title: signal.title, appPID: app, raisedAt: Date()))
        tick()
    }

    private func click() {
        guard let alert = bird.answer() else {
            return panel.isVisible ? panel.shut() : panel.open(.nest, beside: window.frame)
        }
        if let file = alert.file {
            guard let item = try? nest.hold(file: file, now: Date()) else { return panel.open(.nest, saying: "Oh no, that file flew away.", beside: window.frame) }
            panel.open(.ask(item), beside: window.frame)
        } else if let pid = alert.appPID, let app = NSRunningApplication(processIdentifier: pid)?.bundleURL {
            // Works from the background, where `activate` may be ignored.
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
        tick()
    }

    private func catchDrop(_ dropped: NSPasteboard) -> Bool {
        let now = Date()
        do {
            if let files = dropped.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
                received(try files.map { try nest.hold(file: $0, now: now) })
            } else if let promises = dropped.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver], !promises.isEmpty {
                try wait(for: promises)
            } else if let picture = NSImage(pasteboard: dropped)?.tiffRepresentation, let png = NSBitmapImageRep(data: picture)?.representation(using: .png, properties: [:]) {
                received([try nest.hold(image: png, now: now)])
            } else if let text = dropped.string(forType: .string) ?? NSURL(from: dropped)?.absoluteString, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                received([try nest.hold(text: text, now: now)])
            } else {
                return false
            }
            return true
        } catch {
            panel.open(.nest, saying: "Oops, I couldn't hold that.", beside: window.frame)
            return false
        }
    }

    /// Photos and Mail hand over a promise first, and the file a moment later.
    private func wait(for promises: [NSFilePromiseReceiver]) throws {
        let inbox = try nest.inbox()
        for promise in promises {
            promise.receivePromisedFiles(atDestination: inbox, options: [:], operationQueue: .main) { file, error in
                MainActor.assumeIsolated {
                    guard error == nil, let item = try? self.nest.hold(file: file, now: Date()) else { return }
                    self.received([item])
                }
            }
        }
    }

    private func received(_ items: [HeldItem]) {
        // Asking about one thing is helpful. Asking about ten is not.
        if items.count == 1 { panel.open(.ask(items[0]), beside: window.frame) } else { panel.open(.nest, saying: items.count == 2 ? "Caught both!" : "Caught all \(items.count)!", beside: window.frame) }
    }

    // MARK: Claude and Codex

    private func setUpAlerts() {
        panel.shut()
        let agents = Agent.present
        let ask = NSAlert()
        // Opened straight from a download, an app runs from a hidden place that is gone the next day.
        if Agent.helper.contains("/AppTranslocation/") {
            ask.messageText = "Move Perch to your Applications folder first"
            ask.informativeText = "Then open it from there and try again."
            _ = inFront { ask.runModal() }
            return
        }
        ask.messageText = agents.isEmpty ? "Claude Code and Codex were not found" : "Let \(agents.map(\.name).formatted()) call \(sheet.name)?"
        ask.informativeText = agents.isEmpty
            ? "Perch looks for the folders .claude and .codex in your home folder."
            : """
            Perch adds this command to the "Stop" and "PermissionRequest" hooks:

            \(Agent.helper)

            in \(agents.map { $0.file.path.replacingOccurrences(of: URL.homeDirectory.path, with: "~") }.formatted()). Your other settings stay as they are, and a dated copy is saved next to each file first.\(agents.contains { $0.name == "Codex" } ? "\n\nCodex then asks you to approve the hook once. Type /hooks in Codex." : "")
            """
        ask.addButton(withTitle: agents.isEmpty ? "OK" : "Add")
        if !agents.isEmpty { ask.addButton(withTitle: "Cancel") }
        guard inFront({ ask.runModal() }) == .alertFirstButtonReturn else { return }
        change(agents) { try $0.install() }
    }
}

/// Changes agent settings, and says so plainly when a file could not be understood.
@MainActor func change(_ agents: [Agent], _ edit: (Agent) throws -> Void) {
    for agent in agents {
        do {
            try edit(agent)
        } catch {
            let failed = NSAlert()
            failed.messageText = "\(agent.name)'s settings were not changed"
            failed.informativeText = error is HookError ? "Perch could not read \(agent.file.path). Check that it is valid JSON." : error.localizedDescription
            _ = inFront { failed.runModal() }
        }
    }
}

/// Shows a window that needs an answer, then gives the keyboard back to the app you were in.
@MainActor func inFront<Answer>(_ ask: () -> Answer) -> Answer {
    let before = NSWorkspace.shared.frontmostApplication
    NSApp.activate()
    let answer = ask()
    if let before, before != .current {
        NSApp.yieldActivation(to: before)
        before.activate(from: .current)
    }
    return answer
}
