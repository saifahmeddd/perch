import AppKit
import SwiftUI

/// The few words she says when she comes to get you.
final class Bubble: NSPanel {
    private var words: Words?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }

    func say(_ text: String, above bird: CGRect) {
        let size = NSHostingView(rootView: Words(text: text, tail: Tail(side: .bottom))).fittingSize
        let screen = (NSScreen.screens.first { $0.frame.intersects(bird) } ?? NSScreen.screens[0]).visibleFrame
        let above = bird.maxY + 12
        // Without room above, she speaks sideways.
        let fits = above + size.height <= screen.maxY
        let side = bird.maxX + 8 + size.width <= screen.maxX ? bird.maxX + 8 : bird.minX - 8 - size.width
        let x = (fits ? min(max(bird.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8) : side).rounded()
        let shown = Words(text: text, tail: fits ? Tail(side: .bottom, x: min(max(bird.midX - x, Tail.margin), size.width - Tail.margin).rounded()) : Tail(side: .none))
        if shown != words {
            if words?.text != text {
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
            }
            words = shown
            let view = NSHostingView(rootView: shown)
            contentView = view
            setContentSize(view.fittingSize)
        }
        setFrameOrigin(CGPoint(x: x, y: (fits ? above : bird.midY - frame.height / 2).rounded()))
        if !isVisible { orderFrontRegardless() }
    }

    func hide() {
        guard words != nil else { return }
        words = nil
        orderOut(nil)
    }
}

private struct Words: View, Equatable {
    let text: String
    let tail: Tail

    var body: some View {
        Text(text).font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
            .frame(maxWidth: 280).fixedSize().padding(.horizontal, 14).padding(.vertical, 8)
            .spoken(tail)
    }
}
