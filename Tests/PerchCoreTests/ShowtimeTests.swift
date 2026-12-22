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

@Test func whoeverWantsHerOnCallsCanHaveHer() {
    let zoom = Reason(pid: 40, app: "zoom.us", text: "", keepsDisplayOn: true)
    #expect(!isShowtime([call, zoom], front: 40, fullScreen: false, hidesOnCalls: false))
    #expect(isShowtime([video], front: 10, fullScreen: false, hidesOnCalls: false))
}
