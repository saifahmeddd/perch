import CoreGraphics
import Testing
@testable import PerchCore

private let bird = CGSize(width: 48, height: 45)
// Two real screens, the second one to the left and higher. Everything counts up from the bottom of the first.
private let main = ScreenSpot(frame: CGRect(x: 0, y: 0, width: 1680, height: 1050), visible: CGRect(x: 0, y: 70, width: 1680, height: 955))
private let left = ScreenSpot(frame: CGRect(x: -1920, y: 576, width: 1920, height: 1080), visible: CGRect(x: -1920, y: 576, width: 1920, height: 1055))

private func look(_ windows: [WindowSpot], front: Int32? = 1) -> Scenery { scenery(windows: windows, screens: [main, left], front: front, bird: bird) }
private func window(_ pid: Int32 = 1, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, layer: Int = 0) -> WindowSpot {
    WindowSpot(pid: pid, layer: layer, frame: CGRect(x: x, y: y, width: width, height: height))
}

@Test func sheStandsOnTheWindowInFront() {
    let here = look([window(1, 100, 200, 800, 500), window(1, 0, 300, 900, 500), window(2, 0, 100, 1600, 600)])
    #expect(here == Scenery(ledge: Ledge(minX: 112, maxX: 840, y: 700), grounded: false, fullScreen: false))
}

@Test func withoutRoomAboveSheStandsAtTheBottom() {
    #expect(look([window(1, 200, 70, 1000, 955)]) == Scenery(ledge: Ledge(minX: 212, maxX: 1140, y: 70), grounded: true, fullScreen: false))
    #expect(look([window(1, 200, 300, 1000, 725)]).ledge.y == 300)
}

@Test func fullScreenHasOneWindowOrMany() {
    let whole = Scenery(ledge: Ledge(minX: 12, maxX: 1620, y: 0), grounded: true, fullScreen: true)
    #expect(look([window(1, 0, 0, 1680, 1050)]) == whole)
    // What Chrome really looks like in full screen: tabs, toolbar, both together, and the page.
    let chrome = [window(1, -1920, 1615, 1920, 41), window(1, -1920, 1568, 1920, 47), window(1, -1920, 1532, 1920, 124), window(1, -1920, 576, 1920, 992)]
    #expect(look(chrome) == Scenery(ledge: Ledge(minX: -1908, maxX: -60, y: 576), grounded: true, fullScreen: true))
    // Two apps side by side.
    #expect(look([window(2, 0, 0, 838, 1050), window(1, 842, 0, 838, 1050)]) == Scenery(ledge: Ledge(minX: 854, maxX: 1620, y: 0), grounded: true, fullScreen: true))
}

@Test func manyWindowsAreNotFullScreen() {
    #expect(!look([window(1, 0, -300, 800, 800), window(1, 0, 400, 800, 625)]).fullScreen)
}

@Test func everyKindOfWindowWillDo() {
    // A small dialog or a palette, when the app has nothing larger.
    #expect(look([window(1, 500, 500, 260, 90)]).ledge == Ledge(minX: 512, maxX: 700, y: 590))
    #expect(look([window(1, 500, 500, 260, 200, layer: 3)]).ledge.y == 700)
    #expect(look([window(1, 900, 900, 260, 90), window(1, 100, 200, 800, 500)]).ledge.y == 700)
    // An app without windows: whatever is behind it. No windows at all: the Dock.
    #expect(look([window(2, 100, 200, 800, 500)]).ledge.y == 700)
    #expect(look([]) == Scenery(ledge: Ledge(minX: 12, maxX: 1620, y: 70), grounded: true, fullScreen: false))
    // Strips of other apps are nothing to stand on.
    #expect(look([window(2, 0, 500, 1680, 41)]).ledge.y == 70)
}

@Test func aWindowNarrowerThanHerIsStillALedge() {
    let ledge = look([window(1, 500, 300, 80, 60)]).ledge
    #expect(ledge.minX <= ledge.maxX && (480...540).contains(ledge.minX))
}

@Test func windowsOnTheOtherScreenCount() {
    #expect(look([window(1, -1500, 700, 800, 500)]).ledge == Ledge(minX: -1488, maxX: -760, y: 1200))
    // Half off the screen: only the part you can see.
    #expect(look([window(1, 1200, 200, 800, 500)]).ledge == Ledge(minX: 1212, maxX: 1620, y: 700))
}
