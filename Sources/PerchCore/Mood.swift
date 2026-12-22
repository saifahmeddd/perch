import Foundation

public enum Mood: String, CaseIterable, Sendable {
    case wander, sit, nap, fly, hop, holdNote, beg, flutter, hidden
}

/// Everything around the bird that can change its mood.
public struct Surroundings: Sendable {
    public var now: Date
    public var lastInput: Date
    public var frontPID: Int32?
    /// The window in front leaves no room above it, so she is on the ground.
    public var grounded = false
    /// A video, a call or a presentation is running, or the screen is shared.
    public var watching = false
    /// You put her somewhere yourself.
    public var placed = false
    public var panelOpen = false
    public var dragging = false
    public var reduceMotion = false

    public init(now: Date, lastInput: Date, frontPID: Int32? = nil) {
        self.now = now
        self.lastInput = lastInput
        self.frontPID = frontPID
    }
}

private let napAfter: TimeInterval = 5 * 60
private let wanderFor: TimeInterval = 4
private let sitFor: TimeInterval = 14
private let hopFor: TimeInterval = 20
/// On the ground: eight seconds of rest and two of trying to fly, so she tries every ten seconds.
private let restFor: TimeInterval = 8
let flutterFor: TimeInterval = 2

/// What the bird does next. The window that draws it moves it from `.fly` to `.hop` or `.beg` on arrival.
public func nextMood(_ current: Mood, since: Date, alert: Alert?, _ around: Surroundings, calendar: Calendar) -> Mood {
    if around.watching { return .hidden }
    if around.panelOpen { return .sit }
    if around.dragging { return current == .beg ? .beg : .fly }

    let elapsed = around.now.timeIntervalSince(since)
    if let alert, alert.appPID == nil || alert.appPID != around.frontPID {
        switch current {
        case .hidden, .holdNote: return .holdNote
        case .hop where elapsed >= hopFor: return .holdNote
        case _ where around.reduceMotion: return .holdNote
        case .hop: return .hop
        default: return .fly
        }
    }

    let hour = calendar.component(.hour, from: around.now)
    let isNight = hour >= 23 || hour < 6
    if isNight || around.now.timeIntervalSince(around.lastInput) >= napAfter { return .nap }
    if around.reduceMotion { return .sit }
    if around.grounded {
        switch current {
        case .sit: return elapsed >= restFor ? .flutter : .sit
        case .flutter: return elapsed >= flutterFor ? .sit : .flutter
        default: return .sit
        }
    }
    if around.placed { return .sit }
    switch current {
    case .sit: return elapsed >= sitFor ? .wander : .sit
    case .wander: return elapsed >= wanderFor ? .sit : .wander
    default: return .sit
    }
}
