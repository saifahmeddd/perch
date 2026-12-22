import AppKit
import PerchCore

/// Looks at where windows are. macOS allows this without any permission; what is inside them stays hidden.
@MainActor func scenery(front: Int32?, bird: CGSize) -> Scenery? {
    guard let main = NSScreen.screens.first else { return nil }
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
    let windows: [WindowSpot] = list.compactMap { window in
        // Above 8 are the Dock, the menu bar and things that float over everything.
        guard let pid = window[kCGWindowOwnerPID] as? Int32, pid != ProcessInfo.processInfo.processIdentifier,
              let layer = window[kCGWindowLayer] as? Int, 0...8 ~= layer, window[kCGWindowAlpha] as? Double ?? 1 > 0.1,
              let bounds = window[kCGWindowBounds], let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary)
        else { return nil }
        // Window positions count down from the top of the main display; everything else counts up from its bottom.
        return WindowSpot(pid: pid, layer: layer, frame: CGRect(x: frame.minX, y: main.frame.maxY - frame.maxY, width: frame.width, height: frame.height))
    }
    let screens = NSScreen.screens.map { ScreenSpot(frame: $0.frame, visible: $0.visibleFrame, notch: $0.safeAreaInsets.top) }
    return PerchCore.scenery(windows: windows, screens: screens, front: front, bird: bird)
}
