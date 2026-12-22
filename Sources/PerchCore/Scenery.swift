import CoreGraphics

/// A window: whose it is, how high it floats, and where it is. Windows come from front to back.
public struct WindowSpot: Sendable {
    public var pid: Int32
    public var layer: Int
    public var frame: CGRect

    public init(pid: Int32, layer: Int, frame: CGRect) { (self.pid, self.layer, self.frame) = (pid, layer, frame) }
}

public struct ScreenSpot: Sendable {
    public var frame: CGRect
    /// Without the menu bar and the Dock.
    public var visible: CGRect
    /// The height of the camera notch.
    public var notch: CGFloat

    public init(frame: CGRect, visible: CGRect, notch: CGFloat = 0) { (self.frame, self.visible, self.notch) = (frame, visible, notch) }
}

/// Where she can stand.
public struct Scenery: Equatable, Sendable {
    public var ledge: Ledge
    /// The window leaves no room above it, so she stands at its bottom.
    public var grounded: Bool
    /// The window has a whole screen to itself.
    public var fullScreen: Bool

    public init(ledge: Ledge, grounded: Bool, fullScreen: Bool) { (self.ledge, self.grounded, self.fullScreen) = (ledge, grounded, fullScreen) }
}

/// The first screen is the main one.
public func scenery(windows: [WindowSpot], screens: [ScreenSpot], front: Int32?, bird: CGSize) -> Scenery {
    func screen(of window: WindowSpot) -> ScreenSpot? {
        screens.filter { overlap($0.frame, window.frame) > 0 }.max { overlap($0.frame, window.frame) < overlap($1.frame, window.frame) }
    }
    // The front app's real windows come first, then its dialogs and palettes, then any other app.
    func rank(_ window: WindowSpot) -> Int? {
        let isReal = window.layer == 0 && window.frame.width >= 200 && window.frame.height >= 120
        if window.pid == front { return isReal ? 0 : window.frame.width >= 80 && window.frame.height >= 40 ? 1 : nil }
        return isReal ? 2 : nil
    }
    let found = (0...2).lazy.compactMap { wanted in windows.first { rank($0) == wanted && screen(of: $0) != nil } }.first
    guard let window = found, let screen = screen(of: window) else {
        let floor = screens.first?.visible ?? .zero
        return Scenery(ledge: ledge(floor, y: floor.minY, bird), grounded: true, fullScreen: false)
    }

    // A full-screen app can be several windows: a browser has one for its tabs, one for its toolbar and one for the page.
    // Only in full screen do they reach from top to bottom, because the menu bar is in the way otherwise.
    let whole = windows.filter { $0.pid == window.pid && $0.layer == 0 }.map { $0.frame.intersection(screen.frame) }.filter { !$0.isEmpty }
        .reduce(CGRect.null) { $0.union($1) }
    if whole.height >= screen.frame.height - screen.notch {
        return Scenery(ledge: ledge(whole, y: screen.frame.minY, bird), grounded: true, fullScreen: true)
    }
    let shown = window.frame.intersection(screen.frame), roof = window.frame.maxY
    if roof + bird.height <= screen.visible.maxY, roof > screen.visible.minY {
        return Scenery(ledge: ledge(shown, y: roof, bird), grounded: false, fullScreen: false)
    }
    return Scenery(ledge: ledge(shown, y: max(window.frame.minY, screen.visible.minY), bird), grounded: true, fullScreen: false)
}

private func ledge(_ frame: CGRect, y: CGFloat, _ bird: CGSize) -> Ledge {
    let margin = min(12, max(0, (frame.width - bird.width) / 2))
    return Ledge(minX: frame.minX + margin, maxX: max(frame.maxX - bird.width - margin, frame.minX + margin), y: y)
}

private func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
    let both = a.intersection(b)
    return both.isNull ? 0 : both.width * both.height
}
