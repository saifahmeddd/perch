import CoreGraphics
import Foundation

/// Where the bird can stand: a stretch of floor somewhere on screen.
public struct Ledge: Equatable, Sendable {
    public var minX: CGFloat
    public var maxX: CGFloat
    public var y: CGFloat

    public init(minX: CGFloat, maxX: CGFloat, y: CGFloat) {
        self.minX = minX
        self.maxX = max(minX, maxX)
        self.y = y
    }
}

/// What to draw right now.
public struct Look: Equatable, Sendable {
    public var pose: Mood
    public var tick: Int
    public var blink = false
    /// How far off the ground she is.
    public var lift: CGFloat = 0
}

/// Everything the bird does, without a single window. The app calls `step` whenever `pause` has passed and draws `look`.
public struct Bird {
    public static let size = CGSize(width: 48, height: 45)

    public private(set) var mood = Mood.sit
    /// The bottom left corner of the bird.
    public private(set) var position = CGPoint.zero
    public private(set) var facingRight = false

    private var since: Date
    private var lastStep: Date
    private var waiting: [Alert] = []
    /// She chirps once for every alert, and never about one that came during a presentation.
    private var owesChirp = false
    /// How far along the ledge she likes to be, from 0 to 1.
    private var spot: CGFloat = 0.75
    private var flight: Flight?
    private var hasLanded = false
    /// Where a flutter began and where it ends, along the ledge.
    private var flutter: (from: CGFloat, to: CGFloat) = (0, 0)

    private static let walkSpeed: CGFloat = 14
    private static let hopLength = 0.4
    private static let hops = 3.0

    private struct Flight {
        var from: CGPoint
        var to: CGPoint
        let start: Date
        let duration: TimeInterval

        init(from: CGPoint, to: CGPoint, start: Date) {
            (self.from, self.to, self.start) = (from, to, start)
            duration = min(max(hypot(to.x - from.x, to.y - from.y) / 1000, 0.45), 1.3)
        }

        func place(at now: Date) -> CGPoint {
            let time = min(max(now.timeIntervalSince(start) / duration, 0), 1)
            guard time < 1 else { return to }
            let eased = time * time * (3 - 2 * time)
            let arc = sin(.pi * time) * min(max(hypot(to.x - from.x, to.y - from.y) * 0.15, 24), 90)
            // A long way down is a drop, not a glide.
            let fall = from.y - to.y > 150
            return CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * (fall ? time * time : eased) + (fall ? arc / 4 : arc))
        }
    }

    public init(now: Date) { (since, lastStep) = (now, now) }

    // MARK: Alerts

    /// The newest thing you were waiting for.
    public var alert: Alert? { waiting.last }

    public mutating func raise(_ alert: Alert) {
        waiting.removeAll { $0.title == alert.title && $0.appPID == alert.appPID }
        waiting.append(alert)
        owesChirp = true
        // Whatever she was doing, she sets off again.
        if mood == .hop || mood == .holdNote { change(to: .sit, at: alert.raisedAt) }
    }

    /// You clicked her.
    @discardableResult public mutating func answer() -> Alert? {
        let answered = waiting.popLast()
        if !waiting.isEmpty { change(to: .holdNote, at: lastStep) }
        return answered
    }

    // MARK: In your hand

    public private(set) var isHeld = false
    /// Where you put her. She stays there, and comes back to it after bringing you news.
    public private(set) var place: CGPoint?

    public mutating func pickUp() {
        isHeld = true
        flight = nil
    }

    public mutating func carry(to point: CGPoint) {
        if abs(point.x - position.x) > 1 { facingRight = point.x > position.x }
        position = point
    }

    /// Put down on the window in front, she walks around again. Anywhere else, she stays.
    public mutating func putDown(on ledge: Ledge, now: Date) {
        isHeld = false
        let isOnLedge = abs(position.y - ledge.y) < 40 && position.x > ledge.minX - 40 && position.x < ledge.maxX + 40
        settle(at: isOnLedge ? nil : position, now: now)
        if isOnLedge { spot = share(of: position.x, on: ledge) }
    }

    /// Also used to put her back where she was before Perch was closed.
    public mutating func settle(at place: CGPoint?, now: Date) {
        self.place = place
        // News she already told you stays a note.
        change(to: mood == .hop || mood == .holdNote ? .holdNote : .sit, at: now)
    }

    public mutating func letRoam() { place = nil }

    // MARK: Moving

    /// Moves her on to `around.now`. Returns true when she should chirp.
    @discardableResult public mutating func step(_ around: Surroundings, ledge: Ledge, cursor: CGPoint, calendar: Calendar = .current) -> Bool {
        let now = around.now
        let passed = min(now.timeIntervalSince(lastStep), 0.5)
        lastStep = now
        if isHeld { return false }
        var around = around
        around.placed = place != nil
        waiting.removeAll { $0.appPID != nil && $0.appPID == around.frontPID }

        let next = nextMood(mood, since: since, alert: alert, around, calendar: calendar)
        let before = mood
        if next != mood {
            change(to: next, at: now)
            if next == .fly, !around.dragging { spot = share(of: cursor.x - Self.size.width / 2, on: ledge) }
            if next == .wander { facingRight = spot > 0.8 ? false : spot < 0.2 ? true : Int(now.timeIntervalSinceReferenceDate) % 2 == 0 }
        }
        if next == .flutter, next != before {
            facingRight = place != nil ? facingRight : spot > 0.95 ? false : spot < 0.05 ? true : Int(now.timeIntervalSinceReferenceDate / 10) % 3 != 0
            flutter = (position.x, position.x + (place != nil ? 0 : facingRight ? 40 : -40))
        }
        if around.watching { owesChirp = false }
        if mood == .hidden {
            hasLanded = false
            return false
        }
        if mood == .wander, flight == nil { walk(for: passed, on: ledge) }
        if mood == .flutter, flight == nil, place == nil {
            let share = min(now.timeIntervalSince(since) / flutterFor, 1)
            move(to: flutter.from + (flutter.to - flutter.from) * share, on: ledge)
        }

        // Her panel is next to her, so she stays put while it is open.
        if around.panelOpen, hasLanded {
            flight = nil
            return false
        }

        let onLedge = CGPoint(x: ledge.minX + spot * (ledge.maxX - ledge.minX), y: ledge.y)
        let goal = switch mood {
        case .fly where around.dragging: beside(cursor)
        case .beg: position
        case .fly, .hop: onLedge
        default: place ?? onLedge
        }
        if !hasLanded || around.reduceMotion {
            hasLanded = true
            flight = nil
            position = goal
        } else if mood == .fly || flight != nil || goal != position {
            fly(to: goal, at: now)
        }
        if flight == nil, mood == .fly { change(to: around.dragging ? .beg : .hop, at: now) }

        guard owesChirp, mood == .hop || mood == .holdNote else { return false }
        owesChirp = false
        return true
    }

    private mutating func change(to next: Mood, at now: Date) {
        mood = next
        since = now
        flight = nil
    }

    private mutating func walk(for seconds: TimeInterval, on ledge: Ledge) {
        let x = position.x + (facingRight ? 1 : -1) * Self.walkSpeed * seconds
        if x <= ledge.minX || x >= ledge.maxX { facingRight.toggle() }
        move(to: x, on: ledge)
    }

    private mutating func move(to x: CGFloat, on ledge: Ledge) {
        spot = share(of: x, on: ledge)
        position.x = ledge.minX + spot * (ledge.maxX - ledge.minX)
    }

    private mutating func fly(to goal: CGPoint, at now: Date) {
        var current = flight ?? Flight(from: position, to: goal, start: now)
        let moved = hypot(goal.x - current.to.x, goal.y - current.to.y)
        // Keeps up with something that moves a little; sets off again when the goal is somewhere else entirely.
        if moved > 120 { current = Flight(from: position, to: goal, start: now) } else { current.to = goal }
        if abs(goal.x - position.x) > 1 { facingRight = goal.x > position.x }
        position = current.place(at: now)
        flight = now.timeIntervalSince(current.start) >= current.duration ? nil : current
    }

    private func share(of x: CGFloat, on ledge: Ledge) -> CGFloat {
        ledge.maxX > ledge.minX ? min(max((x - ledge.minX) / (ledge.maxX - ledge.minX), 0), 1) : 0
    }

    /// Next to the cursor, never under it.
    private func beside(_ cursor: CGPoint) -> CGPoint {
        CGPoint(x: position.x + Self.size.width / 2 < cursor.x ? cursor.x - 18 - Self.size.width : cursor.x + 18, y: cursor.y - 8)
    }

    // MARK: Drawing

    public func look(at now: Date) -> Look {
        let time = now.timeIntervalSince(since)
        if flight != nil || isHeld { return Look(pose: .fly, tick: Int(now.timeIntervalSinceReferenceDate * 9)) }
        switch mood {
        case .hop where time < Self.hopLength * Self.hops:
            let lift = abs(sin(.pi * time / Self.hopLength)) * 14
            return Look(pose: .hop, tick: lift > 3 ? 0 : 1, lift: lift)
        case .hop: return Look(pose: .hop, tick: 1)
        case .flutter:
            let share = min(time / flutterFor, 1)
            // Up in little strokes, almost there, and down again.
            let lift = sin(.pi * pow(share, 0.8)) * (72 + 7 * sin(time * 2 * .pi * 3))
            return Look(pose: .flutter, tick: Int(time * 12), lift: max(lift, 0))
        case .wander: return Look(pose: .wander, tick: Int(time / 0.14))
        case .nap: return Look(pose: .nap, tick: Int(time / 1.5))
        case .sit: return Look(pose: .sit, tick: 0, blink: now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4.5) < 0.25)
        default: return Look(pose: mood, tick: 0)
        }
    }

    /// How long nothing will change. She is only drawn again after this.
    public var pause: TimeInterval {
        if isHeld { return 0.11 }
        if flight != nil || mood == .fly { return 1 / 30 }
        switch mood {
        case .hop: return lastStep.timeIntervalSince(since) < Self.hopLength * Self.hops ? 1 / 30 : 0.25
        case .flutter: return 1 / 15
        case .wander: return 0.14
        case .nap: return 0.5
        default: return 0.25
        }
    }
}
