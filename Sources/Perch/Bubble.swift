import AppKit
import SwiftUI

/// The few words she says when she comes to get you.
final class Bubble: NSPanel {
    private var words: String?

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
        if text != words {
            words = text
            let view = NSHostingView(rootView: Text(text).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 280).fixedSize().padding(.horizontal, 10).padding(.vertical, 6))
            contentView = backed(view, radius: 10)
            setContentSize(view.fittingSize)
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
        let screen = (NSScreen.screens.first { $0.frame.intersects(bird) } ?? NSScreen.screens[0]).visibleFrame
        let above = bird.maxY + 18
        // Without room above, she speaks sideways.
        let fits = above + frame.height <= screen.maxY
        let side = bird.maxX + 8 + frame.width <= screen.maxX ? bird.maxX + 8 : bird.minX - 8 - frame.width
        let x = fits ? min(max(bird.midX - frame.width / 2, screen.minX + 8), screen.maxX - frame.width - 8) : side
        setFrameOrigin(CGPoint(x: x.rounded(), y: (fits ? above : bird.midY - frame.height / 2).rounded()))
        if !isVisible { orderFrontRegardless() }
    }

    func hide() {
        guard words != nil else { return }
        words = nil
        orderOut(nil)
    }
}

/// Puts the material of a native popover behind a view.
@MainActor func backed(_ view: NSView, radius: CGFloat) -> NSView {
    let material = NSVisualEffectView()
    material.material = .popover
    material.state = .active
    let side = radius * 2 + 1
    let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) {
        NSColor.black.setFill()
        NSBezierPath(roundedRect: $0, xRadius: radius, yRadius: radius).fill()
        return true
    }
    mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
    material.maskImage = mask
    view.translatesAutoresizingMaskIntoConstraints = false
    material.addSubview(view)
    NSLayoutConstraint.activate([
        view.topAnchor.constraint(equalTo: material.topAnchor), view.bottomAnchor.constraint(equalTo: material.bottomAnchor),
        view.leadingAnchor.constraint(equalTo: material.leadingAnchor), view.trailingAnchor.constraint(equalTo: material.trailingAnchor),
    ])
    return material
}
