import Foundation
import Testing
@testable import PerchCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: hour, minute: minute))!
}

/// The mood that follows `current`, by default at noon with someone at the keyboard.
private func after(
    _ current: Mood, for seconds: Double = 0, at now: Date = at(12), idle: Double = 0, alert: Alert? = nil,
    front: Int32? = nil, change: (inout Surroundings) -> Void = { _ in }
) -> Mood {
    var around = Surroundings(now: now, lastInput: now - idle, frontPID: front)
    change(&around)
    return nextMood(current, since: now - seconds, alert: alert, around, calendar: calendar)
}

private let done = Alert(title: "Claude finished", appPID: 7, raisedAt: at(12))

@Test func fiveMinutesWithoutInputIsANap() {
    #expect(after(.sit, idle: 299) == .sit)
    #expect(after(.sit, idle: 300) == .nap)
    #expect(after(.wander, idle: 300) == .nap)
}

@Test func itSleepsAtNight() {
    #expect(after(.sit, at: at(22, 59)) == .sit)
    #expect(after(.sit, at: at(23)) == .nap)
    #expect(after(.sit, at: at(5, 59)) == .nap)
    #expect(after(.sit, at: at(6)) == .sit)
}

@Test func itWakesUp() {
    #expect(after(.nap, for: 900) == .sit)
}

@Test func itWandersNowAndThen() {
    #expect(after(.sit, for: 13) == .sit)
    #expect(after(.sit, for: 14) == .wander)
    #expect(after(.wander, for: 3) == .wander)
    #expect(after(.wander, for: 4) == .sit)
}

@Test func finishedWorkFetchesYou() {
    #expect(after(.sit, alert: done) == .fly)
    #expect(after(.wander, alert: done) == .fly)
    #expect(after(.nap, at: at(3), idle: 900, alert: done) == .fly)
    #expect(after(.fly, for: 2, alert: done) == .fly)
}

@Test func anIgnoredBirdSettlesWithANote() {
    #expect(after(.hop, for: 19, alert: done) == .hop)
    #expect(after(.hop, for: 20, alert: done) == .holdNote)
    #expect(after(.holdNote, for: 9_000, idle: 9_000, alert: done) == .holdNote)
}

@Test func onceAnsweredItSitsDown() {
    #expect(after(.holdNote) == .sit)
    #expect(after(.hop, for: 1) == .sit)
    #expect(after(.fly) == .sit)
}

@Test func itStaysQuietWhenYouAreAlreadyThere() {
    for mood in [Mood.sit, .wander, .nap] {
        #expect(after(mood, alert: done, front: 7) == after(mood, front: 7))
    }
    #expect(after(.sit, alert: done, front: 8) == .fly)
}

@Test func aVideoHidesItAndTheAlertWaits() {
    for mood in Mood.allCases {
        #expect(after(mood, alert: done) { $0.watching = true } == .hidden)
    }
    #expect(after(.hidden, alert: done) == .holdNote)
    #expect(after(.hidden) == .sit)
}

@Test func inFullScreenItOnlyComesWhenNeeded() {
    for mood in [Mood.sit, .wander, .nap, .hidden, .holdNote] {
        #expect(after(mood) { $0.fullScreen = true } == .hidden)
    }
    #expect(after(.hidden, alert: done) { $0.fullScreen = true } == .fly)
    #expect(after(.hop, alert: done) { $0.fullScreen = true } == .hop)
    #expect(after(.hidden) { $0.fullScreen = true; $0.dragging = true } == .fly)
}

@Test func anOpenPanelKeepsItStill() {
    for mood in [Mood.wander, .nap, .hop, .holdNote, .sit] {
        #expect(after(mood, for: 60, idle: 600, alert: done) { $0.panelOpen = true } == .sit)
    }
}

@Test func aDragBringsItOver() {
    #expect(after(.sit) { $0.dragging = true } == .fly)
    #expect(after(.nap, idle: 600) { $0.dragging = true } == .fly)
    #expect(after(.fly, for: 9) { $0.dragging = true } == .fly)
    #expect(after(.beg, for: 9) { $0.dragging = true } == .beg)
    #expect(after(.beg) == .sit)
}

@Test func lessMotionMeansNoWanderingOrHopping() {
    for mood in Mood.allCases {
        for alert in [nil, done] {
            for seconds in [0.0, 10, 100] {
                let next = after(mood, for: seconds, alert: alert) { $0.reduceMotion = true }
                #expect(next != .wander && next != .hop)
            }
        }
    }
    #expect(after(.sit, alert: done) { $0.reduceMotion = true } == .holdNote)
}
