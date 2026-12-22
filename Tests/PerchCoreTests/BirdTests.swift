import CoreGraphics
import Foundation
import Testing
@testable import PerchCore

private let noon = Date(timeIntervalSince1970: 1_798_027_200)
private let window = Ledge(minX: 100, maxX: 900, y: 700)
private let calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

/// Runs the bird the way the app does, and writes down what happened.
private struct Day {
    var bird = Bird(now: noon)
    var now = noon
    var ledge = window
    var cursor = CGPoint(x: 400, y: 300)
    var around = Surroundings(now: noon, lastInput: noon, frontPID: 1)
    var chirps = 0
    var moods: [Mood] = []
    var busy = true

    init() { run(1) }

    mutating func run(_ seconds: Double) {
        let end = now + seconds
        repeat {
            around.now = now
            if busy { around.lastInput = now }
            if bird.step(around, ledge: ledge, cursor: cursor, calendar: calendar) { chirps += 1 }
            if moods.last != bird.mood { moods.append(bird.mood) }
            now += bird.pause
        } while now < end
    }

    mutating func finish(_ pid: Int32?, _ title: String = "Claude finished in shop") {
        moods = []
        bird.raise(Alert(title: title, appPID: pid, raisedAt: now))
    }
}

@Test func anAlertBringsHerOverOnce() {
    var day = Day()
    day.cursor.x = 220
    day.finish(2)
    day.run(3)
    #expect(day.moods == [.fly, .hop] && day.chirps == 1)
    #expect(abs(day.bird.position.x - 220) < 60 && day.bird.position.y == 700)
    day.run(30)
    #expect(day.moods == [.fly, .hop, .holdNote] && day.chirps == 1)
    #expect(day.bird.answer()?.title == "Claude finished in shop")
    day.run(1)
    #expect(day.bird.mood == .sit && day.bird.alert == nil)
}

@Test func threeHopsAndNoMore() {
    var day = Day()
    day.finish(2)
    while day.bird.mood != .hop, day.now < noon + 5 { day.run(0.01) }
    #expect(day.bird.look(at: day.now).pose == .hop)
    var landings = 0
    var wasUp = false
    let end = day.now + 10
    while day.now < end {
        let up = day.bird.look(at: day.now).lift > 4
        if wasUp, !up { landings += 1 }
        wasUp = up
        day.run(0)
    }
    #expect(landings == 3 && day.bird.mood == .hop)
}

@Test func nothingHappensWhenYouAreAlreadyThere() {
    var day = Day()
    day.finish(1)
    day.run(5)
    #expect(day.chirps == 0 && day.bird.alert == nil && !day.moods.contains(.fly))
}

@Test func goingThereYourselfAnswersTheAlert() {
    var day = Day()
    day.finish(2)
    day.run(3)
    day.around.frontPID = 2
    day.run(1)
    #expect(day.bird.alert == nil && day.bird.mood == .sit)
}

@Test func aSecondAlertIsNotLost() {
    var day = Day()
    day.finish(2, "one")
    day.run(30)
    day.finish(3, "two")
    day.run(3)
    #expect(day.moods == [.fly, .hop] && day.chirps == 2)
    #expect(day.bird.answer()?.title == "two" && day.bird.alert?.title == "one")
    day.run(1)
    #expect(day.bird.mood == .holdNote && day.chirps == 2)
    day.finish(2, "one")
    #expect(day.bird.answer()?.title == "one" && day.bird.alert == nil)
}

@Test func presentationsAreNeverDisturbed() {
    var day = Day()
    day.around.watching = true
    day.run(1)
    day.finish(2)
    day.run(60)
    #expect(day.bird.mood == .hidden && day.chirps == 0)
    day.around.watching = false
    day.run(2)
    #expect(day.bird.mood == .holdNote && day.chirps == 0 && day.bird.position.y == 700)
}

@Test func sheComesToADragAndGoesHome() {
    var day = Day()
    let home = day.bird.position
    day.moods = []
    day.around.dragging = true
    for _ in 0..<40 { day.cursor.x += 4; day.run(0.03) }
    day.run(1)
    #expect(day.moods == [.fly, .beg] && day.chirps == 0)
    let middle = CGPoint(x: day.bird.position.x + 24, y: day.bird.position.y + 22)
    #expect(hypot(middle.x - day.cursor.x, middle.y - day.cursor.y) < 60)
    // She does not cover what is under the cursor, and does not chase you around.
    #expect(!CGRect(origin: day.bird.position, size: Bird.size).contains(day.cursor))
    let there = day.bird.position
    day.cursor = CGPoint(x: 850, y: 100)
    day.run(1)
    #expect(day.bird.position == there)
    day.around.dragging = false
    day.run(3)
    #expect(day.bird.mood == .sit && day.bird.position == home)
}

@Test func lettingGoHalfwayDoesNotMakeHerJump() {
    var day = Day()
    day.around.dragging = true
    day.run(0.3)
    let before = day.bird.position
    day.around.dragging = false
    day.run(0.03)
    #expect(hypot(day.bird.position.x - before.x, day.bird.position.y - before.y) < 60)
}

@Test func sheFollowsTheWindow() {
    var day = Day()
    let share = (day.bird.position.x - 100) / 800
    day.ledge = Ledge(minX: -1500, maxX: -1100, y: 1300)
    day.run(3)
    #expect(day.bird.position.y == 1300 && abs(day.bird.position.x - (-1500 + share * 400)) < 1)
    // A window being dragged: she keeps up instead of starting over forever.
    for _ in 0..<60 { day.ledge.y -= 5; day.run(0.05) }
    day.run(1.5)
    #expect(day.bird.position.y == 1000)
}

@Test func wanderingNeverWalksOffTheEdge() {
    var day = Day()
    day.ledge = Ledge(minX: 100, maxX: 170, y: 700)
    day.run(2)
    let start = day.bird.position.x
    var places: Set<CGFloat> = []
    for _ in 0..<600 {
        day.run(0.5)
        places.insert(day.bird.position.x)
        #expect((100...170).contains(day.bird.position.x) && day.bird.position.y == 700)
    }
    #expect(places.count > 20 && places.contains { abs($0 - start) > 20 })
}

@Test func lessMotionMeansNoFlying() {
    var day = Day()
    day.around.reduceMotion = true
    day.finish(2)
    day.run(0.1)
    #expect(day.moods == [.holdNote] && day.chirps == 1)
    #expect(day.bird.look(at: day.now).lift == 0)
    day.ledge.y = 200
    day.run(0.1)
    #expect(day.bird.position.y == 200 && day.bird.look(at: day.now).pose == .holdNote)
    _ = day.bird.answer()
    day.around.dragging = true
    day.run(0.1)
    #expect(day.bird.mood == .beg)
}

@Test func sheRestsMostOfTheTime() {
    var day = Day()
    var steps = 0
    let end = day.now + 600
    while day.now < end { day.run(0); steps += 1 }
    #expect(steps < 600 * 8)
    day.busy = false
    day.run(400)
    #expect(day.bird.mood == .nap && day.bird.pause >= 0.25)
}

@Test func inFullScreenSheDropsDownAndKeepsTrying() {
    var day = Day()
    day.ledge = Ledge(minX: 12, maxX: 1600, y: 0)
    day.around.grounded = true
    day.run(3)
    #expect(day.bird.mood == .sit && day.bird.position.y == 0)
    day.moods = []
    var tries = 0, highest: CGFloat = 0, wasUp = false
    let end = day.now + 60
    while day.now < end {
        day.run(0)
        let lift = day.bird.look(at: day.now).lift
        highest = max(highest, lift)
        if lift > 20, !wasUp { tries += 1; wasUp = true }
        if lift < 1 { wasUp = false }
        #expect(day.bird.position.y == 0 && lift >= 0 && (12...1600).contains(day.bird.position.x))
    }
    #expect(tries == 6 && (50...110).contains(highest) && Set(day.moods) == [.sit, .flutter])
}

@Test func sheStaysWhereYouPutHer() {
    var day = Day()
    day.bird.pickUp()
    #expect(day.bird.isHeld)
    day.bird.carry(to: CGPoint(x: -1200, y: 900))
    day.ledge.y = 300
    day.run(1)
    #expect(day.bird.position == CGPoint(x: -1200, y: 900) && day.bird.look(at: day.now).pose == .fly)
    day.bird.putDown(on: day.ledge, now: day.now)
    day.ledge.y = 500
    day.run(60)
    #expect(day.bird.position == CGPoint(x: -1200, y: 900) && day.bird.mood == .sit && !day.bird.isHeld)
    // News still comes to the window you are using, and then she goes back.
    day.finish(2)
    day.run(3)
    #expect(day.bird.mood == .hop && day.bird.position.y == 500 && day.chirps == 1)
    _ = day.bird.answer()
    day.run(3)
    #expect(day.bird.position == CGPoint(x: -1200, y: 900))
    day.bird.letRoam()
    day.run(3)
    #expect(day.bird.position.y == 500 && day.bird.place == nil)
}

@Test func putBackOnTheWindowSheRoamsAgain() {
    var day = Day()
    day.bird.pickUp()
    day.bird.carry(to: CGPoint(x: 300, y: 725))
    day.bird.putDown(on: day.ledge, now: day.now)
    #expect(day.bird.place == nil)
    day.run(2)
    #expect(day.bird.position.y == 700 && abs(day.bird.position.x - 300) < 1)
    day.ledge.y = 100
    day.run(3)
    #expect(day.bird.position.y == 100)
}

@Test func movedWithANoteSheKeepsItAndDoesNotStartAgain() {
    var day = Day()
    day.finish(2)
    day.run(30)
    #expect(day.bird.mood == .holdNote && day.chirps == 1)
    day.bird.pickUp()
    #expect(day.bird.pause <= 0.12)
    day.bird.carry(to: CGPoint(x: -1200, y: 900))
    day.bird.putDown(on: day.ledge, now: day.now)
    day.moods = []
    day.run(30)
    #expect(Set(day.moods).isSubset(of: [.holdNote]) && day.chirps == 1 && day.bird.position == CGPoint(x: -1200, y: 900))
    #expect(day.bird.answer() != nil)
}

@Test func inYourHandNothingElseHappens() {
    var day = Day()
    day.bird.pickUp()
    day.finish(2)
    day.around.dragging = true
    day.run(2)
    #expect(day.bird.isHeld && day.chirps == 0 && day.bird.look(at: day.now).pose == .fly)
    day.around.dragging = false
    day.bird.putDown(on: day.ledge, now: day.now)
    day.run(3)
    #expect(day.chirps == 1 && day.bird.mood == .hop)
}

@Test func sheStaysWithHerOpenPanel() {
    var day = Day()
    day.finish(2)
    day.run(0.4)
    _ = day.bird.answer()
    day.around.panelOpen = true
    let there = day.bird.position
    day.ledge.y = 200
    day.run(2)
    #expect(day.bird.position == there && day.bird.look(at: day.now).pose == .sit)
    day.around.panelOpen = false
    day.run(2)
    #expect(day.bird.position.y == 200)
}

@Test func clickingHerInTheAirStopsHerThere() {
    var day = Day()
    day.ledge.y = 100
    day.run(0.3)
    let there = day.bird.position
    day.around.panelOpen = true
    day.run(2)
    #expect(there.y > 100 && day.bird.position == there && day.bird.look(at: day.now).pose == .sit)
}
