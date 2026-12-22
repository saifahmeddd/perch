import AppKit
import PerchCore
import SwiftUI

/// The very small window next to the bird. A click anywhere else closes it.
final class PanelWindow: NSPanel {
    var setUpAlerts: () -> Void = {}
    /// A job can outlive the panel. Then the bird brings the result.
    var finishedWhileClosed: (String, URL?) -> Void = { _, _ in }
    var name: String { get { model.birdName } set { model.birdName = newValue } }

    private let model: PanelModel
    private var bird = CGRect.zero
    private var outside: Any?

    init(nest: Nest) {
        model = PanelModel(nest: nest)
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        contentView = NSHostingView(rootView: PanelView(model: model) { [weak self] in self?.fit($0) })

        model.shut = { [weak self] in self?.shut() }
        model.setUpAlerts = { [weak self] in self?.setUpAlerts() }
        model.finished = { [weak self] title, file in
            guard let self, !isVisible else { return }
            finishedWhileClosed(title, file)
        }
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { shut() }

    func open(_ page: PanelModel.Page, saying message: String? = nil, beside bird: CGRect) {
        self.bird = bird
        model.show(page, saying: message)
        // The same page has the same size, but she may be somewhere else by now.
        fit(frame.size)
        makeKeyAndOrderFront(nil)
        guard outside == nil else { return }
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { if self?.model.isChoosing == false { self?.shut() } }
        }
    }

    func shut() {
        outside.map(NSEvent.removeMonitor)
        outside = nil
        orderOut(nil)
    }

    /// Above the bird when there is room, below when there is not.
    private func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let screen = (NSScreen.screens.first { $0.frame.intersects(bird) } ?? NSScreen.screens[0]).visibleFrame
        let above = bird.maxY + 2
        let isAbove = above + size.height <= screen.maxY
        let y = isAbove ? above : max(bird.minY - 2 - size.height, screen.minY)
        let x = min(max(bird.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
        model.tail = Tail(side: isAbove ? .bottom : .top, x: min(max(bird.midX - x, Tail.margin), size.width - Tail.margin).rounded())
        setFrame(CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: true)
        invalidateShadow()
    }
}
