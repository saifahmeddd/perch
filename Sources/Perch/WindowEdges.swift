import AppKit
import PerchCore

struct Scenery {
    var ledge: Ledge
    var fullScreen: Bool
}

/// Looks at where windows are. macOS allows this without any permission; what is inside them stays hidden.
@MainActor func scenery(frontPID: Int32?, bird: CGSize) -> Scenery? {
    guard let main = NSScreen.screens.first else { return nil }
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
    let frames: [CGRect] = list.compactMap { window in
        guard window[kCGWindowOwnerPID] as? Int32 == frontPID, window[kCGWindowLayer] as? Int == 0,
              window[kCGWindowAlpha] as? Double ?? 1 > 0.1,
              let bounds = window[kCGWindowBounds], let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary),
              frame.width >= 200, frame.height >= 120
        else { return nil }
        // Window positions count down from the top of the main display; everything else counts up from its bottom.
        return CGRect(x: frame.minX, y: main.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
    }
    guard let window = frames.first else { return Scenery(ledge: floor(of: main, bird), fullScreen: false) }

    let screen = NSScreen.screens.max { overlap($0.frame, window) < overlap($1.frame, window) } ?? main
    let covers = window.width >= screen.frame.width && window.height >= screen.frame.height - screen.safeAreaInsets.top
    let roof = Ledge(minX: max(window.minX, screen.frame.minX) + 12, maxX: min(window.maxX, screen.frame.maxX) - bird.width - 12, y: window.maxY)
    let fits = window.maxY + bird.height <= screen.visibleFrame.maxY && window.maxY > screen.visibleFrame.minY && roof.maxX - roof.minX > 60
    return Scenery(ledge: fits ? roof : floor(of: screen, bird), fullScreen: covers)
}

/// When a window fills the screen there is no room above it, so the bird stands on the Dock.
@MainActor private func floor(of screen: NSScreen, _ bird: CGSize) -> Ledge {
    Ledge(minX: screen.visibleFrame.minX + 12, maxX: screen.visibleFrame.maxX - bird.width - 12, y: screen.visibleFrame.minY)
}

private func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
    let both = a.intersection(b)
    return both.isNull ? 0 : both.width * both.height
}
