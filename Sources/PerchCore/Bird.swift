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
    private var isPlaced = false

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
            return CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased + arc)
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

    // MARK: Moving

    /// Moves her on to `around.now`. Returns true when she should chirp.
    @discardableResult public mutating func step(_ around: Surroundings, ledge: Ledge, cursor: CGPoint, calendar: Calendar = .current) -> Bool {
        let now = around.now
        let passed = min(now.timeIntervalSince(lastStep), 0.5)
        lastStep = now
        waiting.removeAll { $0.appPID != nil && $0.appPID == around.frontPID }

        let next = nextMood(mood, since: since, alert: alert, around, calendar: calendar)
        if next != mood {
            change(to: next, at: now)
            if next == .fly, !around.dragging { spot = share(of: cursor.x - Self.size.width / 2, on: ledge) }
            if next == .wander { facingRight = spot > 0.8 ? false : spot < 0.2 ? true : Int(now.timeIntervalSinceReferenceDate) % 2 == 0 }
        }
        if around.watching { owesChirp = false }
        if mood == .hidden {
            isPlaced = false
            return false
        }
        if mood == .wander, flight == nil { walk(for: passed, on: ledge) }

        // Her panel is next to her, so she stays put while it is open.
        if around.panelOpen, isPlaced {
            flight = nil
            return false
        }

        let goal = switch mood {
        case .fly where around.dragging: beside(cursor)
        case .beg: position
        default: CGPoint(x: ledge.minX + spot * (ledge.maxX - ledge.minX), y: ledge.y)
        }
        if !isPlaced, mood == .fly {
            // Comes in from outside the screen.
            isPlaced = true
            position = CGPoint(x: ledge.maxX + Self.size.width + 12, y: ledge.y + 260)
        }
        if !isPlaced || around.reduceMotion {
            isPlaced = true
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
        spot = share(of: x, on: ledge)
        position = CGPoint(x: ledge.minX + spot * (ledge.maxX - ledge.minX), y: position.y)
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
        if flight != nil { return Look(pose: .fly, tick: Int(now.timeIntervalSinceReferenceDate * 9)) }
        switch mood {
        case .hop where time < Self.hopLength * Self.hops:
            let lift = abs(sin(.pi * time / Self.hopLength)) * 14
            return Look(pose: .hop, tick: lift > 3 ? 0 : 1, lift: lift)
        case .hop: return Look(pose: .hop, tick: 1)
        case .wander: return Look(pose: .wander, tick: Int(time / 0.14))
        case .nap: return Look(pose: .nap, tick: Int(time / 1.5))
        case .sit: return Look(pose: .sit, tick: 0, blink: now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4.5) < 0.25)
        default: return Look(pose: mood, tick: 0)
        }
    }

    /// How long nothing will change. She is only drawn again after this.
    public var pause: TimeInterval {
        if flight != nil || mood == .fly { return 1 / 30 }
        switch mood {
        case .hop: return lastStep.timeIntervalSince(since) < Self.hopLength * Self.hops ? 1 / 30 : 0.25
        case .wander: return 0.14
        case .nap: return 0.5
        default: return 0.25
        }
    }
}
