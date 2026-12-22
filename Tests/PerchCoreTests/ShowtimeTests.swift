import Foundation
import Testing
@testable import PerchCore

// The first three are what macOS really reported while Chrome played a video, was in a call, and Claude was open.
private let video = Reason(pid: 10, app: "Google Chrome", text: "Video Wake Lock", keepsDisplayOn: true)
private let call = Reason(pid: 10, app: "Google Chrome", text: "WebRTC has active PeerConnections", keepsDisplayOn: false)
private let claude = Reason(pid: 20, app: "Claude", text: "Electron", keepsDisplayOn: false)

@Test func aVideoInFrontIsShowtime() {
    #expect(isShowtime([video], front: 10, fullScreen: false))
    #expect(isShowtime([video], front: 20, fullScreen: true))
    // Music videos on the side while you work do not send her away.
    #expect(!isShowtime([video], front: 20, fullScreen: false))
    #expect(isShowtime([Reason(pid: 5, app: "helper", text: "", keepsDisplayOn: true, onBehalfOf: 30)], front: 30, fullScreen: false))
}

@Test func anyCallIsShowtimeBecauseYouMayBeSharing() {
    #expect(isShowtime([call], front: 20, fullScreen: false))
    #expect(isShowtime([Reason(pid: 40, app: "zoom.us", text: "", keepsDisplayOn: true)], front: 20, fullScreen: false))
    #expect(!isShowtime([Reason(pid: 40, app: "zoom.us", text: "", keepsDisplayOn: false)], front: 20, fullScreen: false))
}

@Test func workingIsNotShowtime() {
    #expect(!isShowtime([], front: 20, fullScreen: true))
    #expect(!isShowtime([claude], front: 20, fullScreen: true))
    #expect(!isShowtime([Reason(pid: 50, app: "caffeinate", text: "", keepsDisplayOn: true)], front: 20, fullScreen: true))
}

/// Asks every half second and returns how often she would have disappeared.
private func disappearances(in seconds: Double, while signal: (Double) -> Bool) -> Int {
    var showtime = Steady(), before = false, count = 0
    for step in 0..<Int(seconds * 2) {
        let time = Double(step) / 2, isShowtime = showtime.see(signal(time), at: Date(timeIntervalSince1970: time))
        if isShowtime, !before { count += 1 }
        before = isShowtime
    }
    return count
}

@Test func aQuickLookAtTheScreenDoesNotChaseHerAway() {
    // The Claude app did this on 22 December 2026: a capture of less than a second, every five and a half seconds.
    #expect(disappearances(in: 120) { $0.truncatingRemainder(dividingBy: 5.5) < 1 } == 0)
    #expect(disappearances(in: 120) { $0.truncatingRemainder(dividingBy: 5.5) < 3 } == 0)
}

@Test func aRealShareSendsHerAwayOnce() {
    #expect(disappearances(in: 120) { $0 > 10 } == 1)
    // A video that stops for a moment to load does not bring her back in between.
    #expect(disappearances(in: 120) { $0 > 10 && $0.truncatingRemainder(dividingBy: 20) > 2 } == 1)
}

@Test func sheComesBackAfterwards() {
    var showtime = Steady()
    func see(_ signal: Bool, _ time: Double) -> Bool { showtime.see(signal, at: Date(timeIntervalSince1970: time)) }
    #expect(!see(true, 0) && !see(true, 3.5) && see(true, 4) && see(false, 5) && see(false, 8.5) && !see(false, 9))
}
