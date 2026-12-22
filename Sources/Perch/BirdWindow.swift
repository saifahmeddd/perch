import AppKit
import PerchCore

/// Draws the bird. Never takes the keyboard away from what you are doing.
final class BirdWindow: NSPanel {
    let bird = BirdView(frame: CGRect(origin: .zero, size: Bird.size))

    init() {
        super.init(contentRect: bird.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = bird
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
}

final class BirdView: NSView, NSDraggingSource {
    var clicked: () -> Void = {}
    var rightClicked: (NSEvent) -> Void = { _ in }
    var dropped: (NSPasteboard) -> Bool = { _ in false }
    /// You take her along: the cursor's place on screen, then nil when you let go.
    var carriedAlong: (NSPoint?) -> Void = { _ in }
    /// A finished download that can be dragged straight off the bird.
    var carried: URL?

    private let picture = CALayer()
    private var pressed: NSPoint?
    private var isMoving = false
    private(set) var isGivingAway = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        picture.frame = bounds
        picture.magnificationFilter = .nearest
        picture.actions = ["contents": NSNull(), "transform": NSNull()]
        layer?.addSublayer(picture)
        registerForDraggedTypes([.fileURL, .URL, .string, .png, .tiff] + NSFilePromiseReceiver.readableDraggedTypes.map { .init($0) })
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Perch")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Birds are drawn facing left.
    func show(_ frame: CGImage, facingRight: Bool) {
        if picture.contents as! CGImage? !== frame { picture.contents = frame }
        let flip = CATransform3DMakeScale(facingRight ? -1 : 1, 1, 1)
        if !CATransform3DEqualToTransform(picture.transform, flip) { picture.transform = flip }
    }

    /// While you carry something, the whole square around the bird catches it, not only her pixels.
    var catching = false {
        didSet { if catching != oldValue { layer?.backgroundColor = catching ? NSColor.black.withAlphaComponent(0.01).cgColor : nil } }
    }

    // MARK: Clicks

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pressed = event.locationInWindow }
    override func rightMouseDown(with event: NSEvent) { rightClicked(event) }
    override func accessibilityPerformPress() -> Bool { clicked(); return true }

    override func mouseUp(with event: NSEvent) {
        if isMoving {
            isMoving = false
            return carriedAlong(nil)
        }
        if pressed != nil { event.modifierFlags.contains(.control) ? rightClicked(event) : clicked() }
        pressed = nil
    }

    override func mouseDragged(with event: NSEvent) {
        if isMoving { return carriedAlong(NSEvent.mouseLocation) }
        guard let pressed, hypot(event.locationInWindow.x - pressed.x, event.locationInWindow.y - pressed.y) > 4 else { return }
        guard let file = carried else {
            isMoving = true
            self.pressed = nil
            return carriedAlong(NSEvent.mouseLocation)
        }
        self.pressed = nil
        let item = NSDraggingItem(pasteboardWriter: file as NSURL)
        item.setDraggingFrame(CGRect(x: 8, y: 6, width: 32, height: 32), contents: NSWorkspace.shared.icon(forFile: file.path))
        isGivingAway = true
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isGivingAway = false
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .move, .generic, .link]
    }

    // MARK: Drops

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        sender.draggingSource as? BirdView === self ? [] : [.copy, .generic, .link]
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool { dropped(sender.draggingPasteboard) }
}
