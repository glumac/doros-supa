import Foundation
import Testing
import DorosCore
import DorosServices

struct TimerTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let owner = UUID()

    @Test func lifecycle() throws {
        var timer = FocusTimer()
        #expect(!timer.ticking)
        timer.apply(.start("  "), at: now, owner: owner)
        #expect(timer.draft == nil)
        timer.apply(.start(" Prepare slides "), at: now, owner: owner)
        #expect(timer.draft?.task == "Prepare slides")
        #expect(timer.ticking)
        #expect(timer.remaining(at: now) == 1500)
        timer.apply(.pause, at: now + 1.5, owner: owner)
        #expect(!timer.ticking)
        timer.apply(.tick, at: now + 86400, owner: owner)
        #expect(timer.remaining(at: now + 86400) == 1498.5)
        timer.apply(.resume, at: now + 86400, owner: owner)
        #expect(timer.ticking)
        timer.apply(.tick, at: now + 86400 + 1498.5, owner: owner)
        #expect(timer.draft?.phase == .finished)
        #expect(!timer.ticking)
        timer.apply(.start("Replace"), at: now, owner: owner)
        timer.apply(.cancel, at: now, owner: owner)
        #expect(timer.draft?.started == now)
        timer.apply(.discard, at: now, owner: owner)
        #expect(timer.draft == nil)
    }

    @Test func cancelAndSleep() {
        for pause in [false, true] {
            var timer = FocusTimer()
            timer.apply(.start("Read"), at: now, owner: owner)
            if pause { timer.apply(.pause, at: now + 1, owner: owner) }
            timer.apply(.cancel, at: now + 2, owner: owner)
            #expect(timer.draft == nil)
            timer.apply(.start("Read"), at: now, owner: owner)
            timer.apply(.pause, at: now + 3600, owner: owner)
            #expect(timer.draft?.phase == .finished)
            #expect(timer.remaining(at: now + 3600) == 0)
        }
    }

    @Test func relaunch() throws {
        let storage = try AppStorage(arguments: ["--isolated"])
        defer { try? FileManager.default.removeItem(at: storage.directory) }
        var timer = FocusTimer()
        timer.apply(.start("Read"), at: now, owner: owner)
        try storage.save(timer.draft, owner: owner)
        let running = try storage.load(owner: owner, at: now + 60)
        #expect(running.remaining(at: now + 60) == 1440)
        let expired = try storage.load(owner: owner, at: now + 7200)
        #expect(expired.draft?.phase == .finished)
        timer.apply(.pause, at: now + 100, owner: owner)
        try storage.save(timer.draft, owner: owner)
        let paused = try storage.load(owner: owner, at: now + 7200)
        #expect(paused.remaining(at: now + 7200) == 1400)
        #expect(paused.draft == timer.draft)
        try storage.save(nil, owner: owner)
        #expect(try storage.load(owner: owner, at: now).draft == nil)
    }

    @Test func countdown() {
        for (time, title, number) in [(1500.0,"25:00","25"), (1453.9,"24:13","25"),
                                       (61,"01:01","2"), (60.9,"01:00","1"), (59.99,"00:59","59"),
                                       (0.9,"00:00","0"), (0,"00:00","0"), (-5,"00:00","0")] {
            let display = Countdown(time)
            #expect(display.time == title)
            #expect(display.label == number)
        }
    }
}

@Test func displayModes() {
    var timer = FocusTimer()
    let owner = UUID(), now = Date()
    #expect(timer.display(at: now, inside: true).image == .idle)
    timer.apply(.start("Read"), at: now, owner: owner)
    let running = timer.display(at: now + 1441, inside: true)
    #expect(running.image == .tomato("59", paused: false))
    #expect(running.title.isEmpty)
    #expect(running.hint.contains("00:59"))
    timer.apply(.pause, at: now + 1441, owner: owner)
    let paused = timer.display(at: now + 1481, inside: false)
    #expect(paused.title.contains("00:59"))
    #expect(paused.image == .tomato("", paused: true))
    timer.apply(.resume, at: now + 1500, owner: owner)
    timer.apply(.tick, at: now + 1560, owner: owner)
    #expect(timer.display(at: now + 1560, inside: false).image == .done)
}
