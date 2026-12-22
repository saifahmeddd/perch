import AppKit
import Observation
import PerchCore

@MainActor @Observable final class PanelModel {
    enum Page: Equatable {
        case hello, nest, ask(HeldItem), rename(HeldItem), working(HeldItem)
    }

    private(set) var page = Page.nest
    private(set) var message: String?
    private(set) var items: [HeldItem] = []
    /// True while a Save or Choose window is open, so that clicking in it does not close the panel.
    private(set) var isChoosing = false
    var birdName = ""
    var tail = Tail(side: .bottom, x: 126)

    @ObservationIgnored var shut: () -> Void = {}
    @ObservationIgnored var setUpAlerts: () -> Void = {}
    @ObservationIgnored var finished: (String, URL?) -> Void = { _, _ in }
    private let nest: Nest

    init(nest: Nest) { self.nest = nest }

    func show(_ page: Page, saying message: String? = nil) {
        items = nest.items(now: Date())
        self.message = message
        self.page = page
    }

    func file(of item: HeldItem) -> URL? { nest.resolve(item) }

    func isGone(_ item: HeldItem) -> Bool {
        if case .text = item.kind { return false }
        return file(of: item) == nil
    }

    func jobs(for item: HeldItem) -> [Job] {
        if case .text = item.kind { return textJobs }
        return file(of: item).map(PerchCore.jobs(for:)) ?? []
    }

    func letGo(_ item: HeldItem) {
        try? nest.release(item.id)
        show(.nest)
    }

    // MARK: Jobs

    func start(_ job: Job, on item: HeldItem) {
        if case .text(let text) = item.kind {
            return job == .clean ? copy(cleaned(text), saying: "All tidy! Paste it anywhere.") : save(text)
        }
        guard let file = file(of: item) else { return show(.nest, saying: "Oh no, that file flew away.") }
        guard job != .renameOrMove else { return page = .rename(item) }
        page = .working(item)
        Task {
            do {
                switch try await run(job, on: file) {
                case .file(let made):
                    try nest.hold(file: made, now: Date())
                    done("Ta-da! \(made.lastPathComponent)", made)
                case .text(let text): copy(text, saying: "Got the words! Paste them anywhere.")
                case .nothingToDo(let reason): done("\(reason).")
                }
            } catch {
                done("Oops, that didn't work. \(error.localizedDescription)")
            }
        }
    }

    func rename(_ item: HeldItem, to name: String, in folder: URL) {
        guard let file = file(of: item) else { return show(.nest, saying: "Oh no, that file flew away.") }
        do {
            let moved = try move(file, name: name, folder: folder)
            try nest.release(item.id)
            try nest.hold(file: moved, now: Date())
            show(.nest, saying: moved == file ? nil : "Now it's called \(moved.lastPathComponent)")
        } catch {
            show(.nest, saying: error.localizedDescription)
        }
    }

    func chooseFolder(startingAt folder: URL) -> URL? {
        let chooser = NSOpenPanel()
        chooser.canChooseDirectories = true
        chooser.canChooseFiles = false
        chooser.canCreateDirectories = true
        chooser.directoryURL = folder
        chooser.prompt = "Choose"
        return ask(chooser) ? chooser.url : nil
    }

    private func save(_ text: String) {
        let saver = NSSavePanel()
        saver.nameFieldStringValue = "Note.txt"
        saver.allowedContentTypes = [.plainText]
        guard ask(saver), let file = saver.url else { return }
        do {
            try Data(text.utf8).write(to: file, options: .atomic)
            show(.nest, saying: "Tucked into \(file.lastPathComponent)")
        } catch {
            show(.nest, saying: error.localizedDescription)
        }
    }

    private func ask(_ window: NSSavePanel) -> Bool {
        isChoosing = true
        defer { isChoosing = false }
        return inFront { window.runModal() } == .OK
    }

    private func copy(_ text: String, saying message: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        done(message)
    }

    private func done(_ message: String, _ file: URL? = nil) {
        show(.nest, saying: message)
        finished(message, file)
    }
}
