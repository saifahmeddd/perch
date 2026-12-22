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

/// Whether you are in a call, watching a video or giving a presentation. She stays out of all three.
public func isShowtime(_ reasons: [Reason], front: Int32?, fullScreen: Bool) -> Bool {
    reasons.contains { reason in
        // What Chrome, Edge, Slack, Discord and other apps built on Chromium say during a call.
        if reason.text.contains("WebRTC has active PeerConnections") { return true }
        guard reason.keepsDisplayOn, !awakeApps.contains(reason.app) else { return false }
        return callApps.contains(reason.app) || fullScreen || reason.pid == front || (front != nil && reason.onBehalfOf == front)
    }
}

/// Believes a change only when it has lasted four seconds. Apps take quick pictures of the screen all the time,
/// and videos stop for a moment to load. Without this she would come and go with each of them.
public struct Steady: Sendable {
    public private(set) var value = false
    /// Since when the answer has been different.
    private var differentSince: Date?

    public init() {}

    public var isInDoubt: Bool { differentSince != nil }

    public mutating func see(_ new: Bool, at now: Date) -> Bool {
        guard new != value else {
            differentSince = nil
            return value
        }
        let since = differentSince ?? now
        differentSince = since
        if now.timeIntervalSince(since) >= 4 { (value, differentSince) = (new, nil) }
        return value
    }
}
