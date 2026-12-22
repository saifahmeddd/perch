import Foundation

/// A reason some program gave macOS to stay awake.
public struct Reason: Equatable, Sendable {
    public var pid: Int32
    public var app: String
    public var text: String
    public var keepsDisplayOn: Bool
    public var onBehalfOf: Int32?

    public init(pid: Int32, app: String, text: String, keepsDisplayOn: Bool, onBehalfOf: Int32? = nil) {
        (self.pid, self.app, self.text, self.keepsDisplayOn, self.onBehalfOf) = (pid, app, text, keepsDisplayOn, onBehalfOf)
    }
}

private let callApps: Set = ["zoom.us", "MSTeams", "Microsoft Teams", "Webex", "FaceTime", "avconferenced"]
/// These keep the display on because you asked them to, not because there is something to watch.
private let awakeApps: Set = ["caffeinate", "Amphetamine", "KeepingYouAwake", "Lungo"]

/// Whether you are in a call, watching a video or giving a presentation. She stays out of all three,
/// unless you want her on your calls.
public func isShowtime(_ reasons: [Reason], front: Int32?, fullScreen: Bool, hidesOnCalls: Bool = true) -> Bool {
    reasons.contains { reason in
        // What Chrome, Edge, Slack, Discord and other apps built on Chromium say during a call.
        if reason.text.contains("WebRTC has active PeerConnections") { return hidesOnCalls }
        guard reason.keepsDisplayOn, !awakeApps.contains(reason.app) else { return false }
        if callApps.contains(reason.app) { return hidesOnCalls }
        return fullScreen || reason.pid == front || (front != nil && reason.onBehalfOf == front)
    }
}
