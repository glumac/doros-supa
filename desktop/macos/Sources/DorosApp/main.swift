import AppKit
import class SwiftUI.NSHostingController
import DorosCore
import DorosServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let storage: AppStorage
    private let session: AccountSession
    private let native: NativeClient?
    private var owner: UUID?
    private var busy = false
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var window: NSWindow?
    private var editor: DraftEditor?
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

    init(storage: AppStorage) throws {
        if storage.mode == .isolated {
            native = nil
            session = AccountSession(client: SimulatedClient())
        } else {
            let client = try NativeClient()
            native = client
            session = AccountSession(client: client)
        }
        self.storage = storage
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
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
        reconnect()
    }

    private func configureMenus() {
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "Quit Doros Native", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (name, action, key) in [("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
                                    ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }

    @objc private func reconnect() { updateAccount { await self.session.refresh() } }
    @objc private func login() { updateAccount { await self.session.signIn() } }
    @objc private func logout() { updateAccount { await self.session.signOut() } }
    @objc private func restore() { NSWorkspace.shared.open(URL(string: "https://crush.quest/restore-account")!) }

    private func updateAccount(_ operation: @escaping @MainActor () async -> Void) {
        guard !busy, editor?.busy != true else { return }
        busy = true
        window?.close()
        Task {
            await operation()
            busy = false
            let id = session.account?.id
            owner = nil
            timer = FocusTimer()
            if let id, session.state != .deleted {
                do {
                    timer = try storage.load(owner: id, at: Date())
                    owner = id
                } catch {
                    failure("Could not read your saved doro. Your files have been preserved.")
                }
            }
            render(Date())
            if storage.baseline != nil { runBaseline() }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func entry(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            row.target = self
            return row
        }
        if busy || editor?.busy == true {
            menu.addItem(withTitle: "Working…", action: nil, keyEquivalent: "")
        } else {
            if let account = session.account {
                menu.addItem(withTitle: account.email, action: nil, keyEquivalent: "")
            }
            switch session.state {
            case .deleted:
                _ = entry("Restore Account in Browser…", #selector(restore))
                _ = entry("Check Again", #selector(reconnect))
            case .expired, .signedOut:
                _ = entry("Sign in with Google…", #selector(login))
            case .offline, .failed:
                _ = entry("Account unavailable — Retry", #selector(reconnect))
                _ = entry("Sign in with Google…", #selector(login))
            case .checking, .active: break
            }
            if owner != nil { addTimerItems(menu, entry) }
            if session.account != nil && storage.mode == .standard {
                _ = entry("Sign Out", #selector(logout))
            }
        }
        menu.addItem(.separator())
        entry("Countdown in Tomato", #selector(toggleStyle), "").state = inside ? .on : .off
        menu.addItem(.separator())
        _ = entry("Quit Doros Native", #selector(quit), "q")
    }

    private func addTimerItems(_ menu: NSMenu, _ entry: (String, Selector, String) -> NSMenuItem) {
        if let draft = timer.draft {
            menu.addItem(withTitle: String(draft.task.prefix(45)), action: nil, keyEquivalent: "")
            switch draft.phase {
            case .finished: _ = entry("Log Doro…", #selector(showForm), "")
            case .running, .paused:
                _ = entry(timer.ticking ? "Pause" : "Resume", #selector(togglePause), "")
                _ = entry("Cancel Doro", #selector(cancel), "")
            }
        } else {
            _ = entry("Start a Doro…", #selector(showForm), "")
        }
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
        guard let owner else { return }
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
            let changedPhase = timer.draft?.phase != next.draft?.phase
            timer = next
            if changedPhase { window?.close() }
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
            let panel: NSWindow
            let account = session.account?.email ?? ""
            if let draft = timer.draft, draft.phase == .finished {
                let posts = Posts(session: session, storage: storage, native: native)
                let model = DraftEditor(draft: draft, account: account, storage: storage, posts: posts,
                    active: { [weak self] in self?.editor?.draft.id == draft.id && self?.owner == draft.owner },
                    changed: { [weak self] saved in
                        guard let self, self.timer.draft?.id == draft.id else { return }
                        self.timer = FocusTimer(draft: saved)
                        if saved == nil { self.window?.close() }
                        self.render(Date())
                    })
                editor = model
                let form = DraftWindow(contentViewController: NSHostingController(rootView: LogForm(editor: model)))
                form.editor = model
                panel = form
            } else {
                guard timer.draft == nil else { return }
                let view = FocusForm(account: account, start: { [weak self] in self?.apply(.start($0)) })
                panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            }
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

    func windowShouldClose(_ sender: NSWindow) -> Bool { editor?.busy != true }

    func windowWillClose(_ notification: Notification) {
        editor = nil
        window = nil
    }

    private func failure(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }
}

extension AppDelegate {
    // Only the isolated scorecard launcher supplies a temporary UUID directory.
    private func runBaseline() {
        guard let owner else { return }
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
