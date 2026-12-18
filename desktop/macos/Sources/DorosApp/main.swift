import AppKit
import class SwiftUI.NSHostingController
import DorosCore
import DorosServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let storage: AppStorage
    let owner = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var window: NSWindow?
    private var timer = FocusTimer()
    private var ticker: Timer?
    private var lastDisplay: TrayDisplay?
    private var inside = true
    private var duration: TimeInterval {
        #if DEBUG
        if storage.mode == .isolated { return 15 }
        #endif
        return 1500
    }

    init(storage: AppStorage) {
        self.storage = storage
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            timer = try storage.load(owner: owner, at: Date())
        } catch {
            failure("Could not read your saved doro. Your files have been preserved.")
            NSApp.terminate(nil)
            return
        }
        if storage.mode == .standard {
            inside = UserDefaults.standard.object(forKey: "countdownInTomato") as? Bool ?? true
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(tick),
            name: NSWorkspace.didWakeNotification, object: nil)
        render(Date())
        if storage.baseline != nil { runBaseline() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func entry(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            row.target = self
            return row
        }
        if let draft = timer.draft {
            menu.addItem(withTitle: String(draft.task.prefix(45)), action: nil, keyEquivalent: "")
            switch draft.phase {
            case .finished: _ = entry("Log Doro…", #selector(showForm))
            case .running, .paused:
                _ = entry(timer.ticking ? "Pause" : "Resume", #selector(togglePause))
                _ = entry("Cancel Doro", #selector(cancel))
            }
        } else {
            _ = entry("Start a Doro…", #selector(showForm))
        }
        menu.addItem(.separator())
        entry("Countdown in Tomato", #selector(toggleStyle)).state = inside ? .on : .off
        menu.addItem(.separator())
        _ = entry("Quit Doros Native", #selector(quit), "q")
    }

    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func tick() { apply(.tick) }
    @objc private func togglePause() { apply(timer.ticking ? .pause : .resume) }
    @objc private func cancel() { apply(.cancel) }
    @objc private func toggleStyle() {
        inside.toggle()
        if storage.mode == .standard { UserDefaults.standard.set(inside, forKey: "countdownInTomato") }
        render(Date())
    }

    private func apply(_ action: FocusTimer.Action) {
        let now = Date()
        var next = timer
        next.apply(action, at: now, owner: owner, duration: duration)
        if next.draft != timer.draft {
            do {
                try storage.save(next.draft, owner: owner)
            } catch {
                failure("Could not save this change. Check your available disk space and try again.")
                return
            }
            timer = next
            window?.close()
        }
        render(now)
    }

    private func render(_ now: Date) {
        if timer.ticking && ticker == nil {
            let pulse = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            RunLoop.main.add(pulse, forMode: .common)
            ticker = pulse
        } else if !timer.ticking {
            ticker?.invalidate()
            ticker = nil
        }
        let display = timer.display(at: now, inside: inside)
        // Retain just the current drawing. Most ticks only change the tooltip.
        if lastDisplay?.image != display.image { item.button?.image = Tomato.draw(display.image) }
        if lastDisplay?.title != display.title { item.button?.title = display.title }
        if lastDisplay?.hint != display.hint { item.button?.toolTip = display.hint }
        lastDisplay = display
    }

    @objc private func showForm() { presentForm(activate: true) }

    private func presentForm(activate: Bool) {
        if window == nil {
            let view = FocusForm(draft: timer.draft, account: "Local test account",
                start: { [weak self] in self?.apply(.start($0)) },
                discard: { [weak self] in self?.apply(.discard) })
            let panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            panel.title = "Doros Native"
            panel.styleMask = [.titled, .closable, .miniaturizable]
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.center()
            window = panel
        }
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            window?.makeKeyAndOrderFront(nil)
        } else {
            window?.orderBack(nil)
        }
    }

    func windowWillClose(_ notification: Notification) { window = nil }

    private func failure(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }
}

extension AppDelegate {
    // Only the isolated scorecard launcher supplies a temporary UUID directory.
    private func runBaseline() {
        func record(_ stage: String) throws {
            let marker = storage.directory.appendingPathComponent(stage)
            let line = "\(ProcessInfo.processInfo.processIdentifier) \(Date().timeIntervalSince1970)"
            try Data(line.utf8).write(to: marker, options: .atomic)
        }
        Task {
            defer { NSApp.terminate(nil) }
            do {
                try record("idle")
                try await Task.sleep(for: .seconds(65))
                for _ in 0..<5 {
                    presentForm(activate: false)
                    try await Task.sleep(for: .milliseconds(600))
                    guard window?.isVisible == true else { return }
                    window?.close()
                    try await Task.sleep(for: .milliseconds(400))
                }
                try record("closed")
                try await Task.sleep(for: .seconds(65))
                // Restore a 25-minute session with six minutes left. Measure it
                // after five minutes hidden and again with 30 seconds left.
                let now = Date()
                timer.apply(.start("Simulated focus"), at: now - 19 * 60, owner: owner)
                try storage.save(timer.draft, owner: owner)
                timer = try storage.load(owner: owner, at: now)
                render(now)
                try record("focus")
                try await Task.sleep(for: .seconds(340))
            } catch {
                try? record("failed")
            }
        }
    }
}

let app = NSApplication.shared
let delegate = try AppDelegate(storage: AppStorage(arguments: CommandLine.arguments))
app.delegate = delegate
app.run()
