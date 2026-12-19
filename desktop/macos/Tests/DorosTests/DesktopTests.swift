import Foundation
import Testing
import DorosCore
import DorosServices

struct DesktopTests {
    let now = Date()
    let owner = UUID()

    @Test func helperCanReportABlockBeforeAccountRestoration() {
        for preference in [true, false] {
            var rule = BlockRule(preference: preference)
            #expect(rule.delay == 15)
            #expect(!rule.wanted)
            var timer = FocusTimer()
            timer.apply(.start("Restore focus"), at: now, owner: owner)
            rule.update(timer.draft, now: now, startup: true)
            #expect(rule.wanted == preference)
            #expect(rule.delay == (preference ? 0 : 15))
            rule.setPreference(false)
            #expect(rule.delay == 0)
        }
    }

    @Test func blocking() {
        var rule = BlockRule()
        var timer = FocusTimer()
        timer.apply(.start("Test"), at: now, owner: owner)
        rule.update(timer.draft, now: now)
        #expect(rule.wanted)
        timer.apply(.pause, at: now + 1, owner: owner)
        rule.update(timer.draft, now: now + 1)
        #expect(!rule.wanted && rule.delay == 3)
        timer.apply(.resume, at: now + 5, owner: owner)
        rule.update(timer.draft, now: now + 5)
        #expect(rule.wanted)
        rule.manual(false)
        #expect(!rule.wanted && rule.delay == 0)
        timer.apply(.pause, at: now + 6, owner: owner)
        rule.update(timer.draft, now: now + 6)
        timer.apply(.resume, at: now + 8, owner: owner)
        rule.update(timer.draft, now: now + 8)
        #expect(!rule.wanted)
        timer.apply(.cancel, at: now + 9, owner: owner)
        rule.update(nil, now: now + 9)
        timer.apply(.start("New"), at: now + 10, owner: owner)
        rule.update(timer.draft, now: now + 10)
        #expect(rule.wanted)
        rule.update(timer.draft, now: now + 2000)
        #expect(!rule.wanted)
        rule.setPreference(false)
        rule.update(timer.draft, now: now + 10)
        #expect(!rule.wanted)
        rule.manual(true)
        rule.update(nil, now: now + 11)
        #expect(rule.wanted)
        rule.manual(false)
        #expect(!rule.wanted)
        rule.update(nil, now: now, startup: true)
        #expect(rule.delay == 15)
    }

    @Test func notice() throws {
        let storage = try AppStorage(arguments: ["--isolated"])
        defer { try? FileManager.default.removeItem(at: storage.directory) }
        var timer = FocusTimer()
        timer.apply(.start("Read"), at: now, owner: owner)
        try storage.save(timer.draft, owner: owner)
        var restored = try storage.load(owner: owner, at: now + 2000)
        var denied = restored
        var front = restored
        #expect(denied.takeNotice(allowed: false, front: false) == nil)
        #expect(front.takeNotice(allowed: true, front: true) == nil)
        #expect(front.takeNotice(allowed: true, front: false) == nil)
        let noticeID = restored.takeNotice(allowed: true, front: false)
        let id = try #require(noticeID)
        #expect(restored.routes(id))
        #expect(!restored.routes(UUID()))
        try storage.save(restored.draft, owner: owner)
        restored = try storage.load(owner: owner, at: now + 3000)
        #expect(restored.takeNotice(allowed: true, front: false) == nil)
        restored.apply(.discard, at: now + 4000, owner: owner)
        #expect(!restored.routes(id))
    }

    @Test func importSettings() throws {
        let valid = Preferences(data: Data(#"{"countdownInTomato":false,"blockDuringFocus":false,"unknown":true}"#.utf8))
        #expect(!valid.inside && !valid.block)
        let wrong = Preferences(data: Data(#"{"countdownInTomato":0,"blockDuringFocus":"false"}"#.utf8))
        #expect(wrong.block && wrong.inside)
    }
}

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var invocations = [[String]]()
    var calls: [[String]] { lock.withLock { invocations } }
    func run(_ tool: String, _ args: [String]) -> String {
        lock.withLock { invocations.append([tool] + args) }
        if args.last == "on" { Thread.sleep(forTimeInterval: 0.08) }
        return "off"
    }
}

struct HelperTests {
    @Test func exactInvocationAndQuit() async throws {
        let recorder = Recorder()
        let helper = SiteHelper(read: { _ in Data([1]) }, run: recorder.run)
        #expect(await helper.inspect() == .current)
        #expect(try await helper.check() == false)
        let first = Task { try await helper.set(true) }
        while recorder.calls.count < 2 { await Task.yield() }
        await helper.stop(enabled: true)
        try await first.value
        try await helper.set(true)
        #expect(recorder.calls == ["status","on","off"].map {
            ["/usr/bin/sudo", "-n", "/Library/PrivilegedHelperTools/doros-block", $0]
        })
    }

    @Test func unavailableAndDisabled() async throws {
        let recorder = Recorder()
        let missing = SiteHelper(read: { _ in nil }, run: recorder.run)
        #expect(await missing.inspect() == .missing)
        await #expect(throws: (any Error).self) { try await missing.check() }
        await missing.stop(enabled: false)
        #expect(recorder.calls.isEmpty)
        let denied = SiteHelper(read: { Data($0.path.utf8) }, run: { _,_ in throw CocoaError(.fileReadNoPermission) })
        #expect(await denied.inspect() == .outdated)
        await #expect(throws: (any Error).self) { try await denied.check() }
    }
}

@Test func cutoverImportOnlyOnce() throws {
    let suite = "com.doros.native.tests.\(UUID().uuidString)"
    let settings = try #require(UserDefaults(suiteName: suite))
    defer { settings.removePersistentDomain(forName: suite) }
    let input = Data(#"{"countdownInTomato":false,"blockDuringFocus":"false","showShortcut":true}"#.utf8)
    Preferences.importOnce(into: settings, source: { input })
    #expect(!settings.bool(forKey: "countdownInTomato"))
    #expect(settings.bool(forKey: "blockDuringFocus"))
    #expect(settings.object(forKey: "showShortcut") == nil)
    Preferences.importOnce(into: settings, source: { Issue.record("Repeated import"); return nil })
}
