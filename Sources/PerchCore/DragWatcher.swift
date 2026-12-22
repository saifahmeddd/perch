import Foundation

/// Tells a file being dragged from every other use of the mouse button, without any permission.
/// An app that starts a drag puts it on the drag clipboard, so its count goes up while the button is down.
public struct DragWatcher {
    private var countBefore = 0
    private var noticed: Date?

    public init() {}

    public mutating func look(buttonDown: Bool, clipboardCount: Int, holdsFile: Bool, now: Date) -> Bool {
        guard buttonDown else {
            countBefore = clipboardCount
            noticed = nil
            return false
        }
        guard clipboardCount != countBefore, holdsFile else { return false }
        let start = noticed ?? now
        noticed = start
        return now.timeIntervalSince(start) >= 0.4
    }
}
