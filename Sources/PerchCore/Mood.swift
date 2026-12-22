import Foundation

public enum Mood: String, CaseIterable, Sendable {
    case wander, sit, nap, fly, hop, holdNote, beg, hidden
}

/// Everything around the bird that can change its mood.
public struct Surroundings: Sendable {
    public var now: Date
    public var lastInput: Date
    public var frontPID: Int32?
    public var fullScreen = false
    public var panelOpen = false
    public var dragging = false
    public var reduceMotion = false

    public init(now: Date, lastInput: Date, frontPID: Int32? = nil) {
        self.now = now
        self.lastInput = lastInput
        self.frontPID = frontPID
    }
}

public func nextMood(_ current: Mood, since: Date, alert: Alert?, _ around: Surroundings, calendar: Calendar) -> Mood {
    current
}
