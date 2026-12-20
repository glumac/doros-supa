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
    private var quitting = false
    private var readyToQuit = false
    private var routeAfterLogin: UUID?
    private var dockReopenRequested = false
    private let controls: SystemControls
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
            if storage.signedScore {
                // User-run only. Read the signed-in account, keep all posts simulated.
                session = AccountSession(client: try NativeClient())
            } else {
                session = AccountSession(client: SimulatedClient(signedIn: !storage.checkMenu))
            }
        } else {
            let client = try NativeClient()
            native = client
            session = AccountSession(client: client)
        }
        self.storage = storage
        controls = SystemControls(mode: storage.mode)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
        controls.route = { [weak self] id in
            guard let self else { return }
            if self.busy { self.routeAfterLogin = id }
            else if self.timer.routes(id) { self.showForm() }
        }
        if storage.mode == .standard {
            inside = UserDefaults.standard.object(forKey: "countdownInTomato") as? Bool ?? true
        }
        let menu = NSMenu()
        menu.delegate = self
        // The old quit path persisted "NSStatusItem Visible Item-0 = 0".
        // Give the real timer a stable name independent of measurement runs.
        item.autosaveName = storage.mode.statusItemName
        item.isVisible = true
        item.menu = menu
        item.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        render(Date())
        reconnect()
    }

    private func configureMenus() {
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "Quit Doros Native", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let doro = NSMenu(title: "Doro")
        doro.delegate = self
        bar.addItem(withTitle: "Doro", action: nil, keyEquivalent: "").submenu = doro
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
            guard !quitting else { return }
            busy = false
            let id = session.account?.id
            owner = nil
            timer = FocusTimer()
            if let id, session.canDisplayDraft(ownedBy: id) {
                do {
                    timer = try storage.load(owner: id, at: Date())
                    owner = id
                } catch {
                    failure("Could not read your saved doro. Your files have been preserved.")
                }
            }
            render(Date())
            desktopChanged()
            if let id = routeAfterLogin, timer.routes(id) {
                showForm()
            } else if (storage.mode == .standard || storage.checkMenu) && (owner == nil || dockReopenRequested) {
                presentForm(activate: !storage.checkMenu)
            }
            dockReopenRequested = false
            routeAfterLogin = nil
            if storage.baseline != nil {
                if storage.checkMenu || session.canShare { runBaseline() }
                else { NSApp.terminate(nil) }
            }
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
        if storage.mode == .standard {
            controls.profile = owner
            controls.append(to: menu)
            menu.addItem(.separator())
        }
        if menu === item.menu { _ = entry("Quit Doros Native", #selector(quit), "q") }
        else if menu.items.last?.isSeparatorItem == true { menu.removeItem(at: menu.items.count - 1) }
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menuNeedsUpdate(menu)
        return menu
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

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !quitting, storage.baseline == nil else { return false }
        if busy { dockReopenRequested = true }
        else { showForm() }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Calling terminate from a main-actor task with .terminateLater spins
        // AppKit's modal loop inside that task, starving its async reply.
        if readyToQuit { return .terminateNow }
        guard !quitting else { return .terminateCancel }
        quitting = true
        ticker?.invalidate()
        window?.orderOut(nil)
        Task {
            await controls.blocking?.stop()
            // Every network step already has an atomic checkpoint for recovery.
            for _ in 0..<80 where editor?.busy == true {
                try? await Task.sleep(for: .milliseconds(100))
            }
            readyToQuit = true
            sender.terminate(nil)
        }
        return .terminateCancel
    }

    private func desktopChanged(wake: Bool = false) {
        guard !quitting else { return }
        controls.blocking?.update(timer.draft, wake: wake)
        guard storage.mode == .standard, let owner else { return }
        let front = editor != nil && window?.isKeyWindow == true
        var next = timer
        let notice = next.takeNotice(allowed: true, front: front)
        if next.draft != timer.draft {
            do {
                try storage.save(next.draft, owner: owner)
                timer = next
                if let notice { controls.notify(notice) }
            } catch { failure("Could not save notification status.") }
        }
    }

    @objc private func wake() { tick(); desktopChanged(wake: true) }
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
        guard !quitting, let owner else { return }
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
            if changedPhase {
                window?.close()
                if case .start = action, storage.mode == .standard { controls.requestPermission() }
                desktopChanged()
            }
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
            switch NativePanel.open(owner: owner, phase: timer.draft?.phase) {
            case .account:
                let view = SignInForm(state: session.state, signIn: login, restore: restore, retry: reconnect)
                panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            case .timer:
                let view = TimerForm(timer: timer, pauseOrResume: togglePause, cancel: cancel)
                panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            case .log:
                guard let draft = timer.draft else { return }
                let posts = Posts(session: session, storage: storage, native: native)
                let model = DraftEditor(draft: draft, account: account, storage: storage, posts: posts,
                    active: { [weak self] in self?.editor?.draft.id == draft.id && self?.owner == draft.owner },
                    changed: { [weak self] saved in
                        guard let self, self.timer.draft?.id == draft.id else { return }
                        self.timer = FocusTimer(draft: saved)
                        if saved == nil { self.window?.close(); self.desktopChanged() }
                        self.render(Date())
                    })
                model.accountChanged = { [weak self] in
                    guard let self, !self.session.canDisplayDraft(ownedBy: draft.owner) else { return }
                    self.window?.close()
                    self.owner = nil
                    self.timer = FocusTimer()
                    self.render(Date())
                    self.desktopChanged()
                    Task { @MainActor in self.reconnect() }
                }
                editor = model
                let form = DraftWindow(contentViewController: NSHostingController(rootView: LogForm(editor: model)))
                form.editor = model
                panel = form
            case .start:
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
        alert.runInFront()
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
            // The login action schedules another account update. Check its result
            // on the next pass through this isolated probe before quitting.
            defer { if !storage.checkMenu || !busy { NSApp.terminate(nil) } }
            do {
                if storage.checkMenu {
                    try await Task.sleep(for: .milliseconds(800))
                    guard item.isVisible, item.button?.window?.isVisible == true,
                          item.button?.image != nil,
                          let menu = NSApp.mainMenu?.item(withTitle: "Doro")?.submenu,
                          let dock = applicationDockMenu(NSApp) else { throw PostError.invalid }
                    menuNeedsUpdate(menu)
                    if session.state == .signedOut {
                        let loginAction = #selector(login)
                        guard window?.isVisible == true,
                              [menu, dock].allSatisfy({ $0.items.contains { $0.action == loginAction } })
                            else { throw PostError.invalid }
                        login()
                        return
                    }
                    guard session.canShare, owner != nil, window == nil, timer.draft == nil,
                          let tray = item.menu else { throw PostError.account }
                    menuNeedsUpdate(tray)
                    let start = #selector(showForm)
                    guard [tray, menu, dock].allSatisfy({ $0.item(withTitle: "Start a Doro…")?.action == start })
                        else { throw PostError.invalid }
                    try record("idle-after-login")
                    return
                }
                guard let owner else { throw PostError.account }
                let source = storage.directory.appendingPathComponent("phone.heic")
                if FileManager.default.fileExists(atPath: source.path) {
                    try await measurePhoto(owner: owner, source: source, record: record)
                } else {
                    try record("idle")
                    try await Task.sleep(for: .seconds(65))
                    presentForm(activate: false)
                    try await Task.sleep(for: .seconds(1))
                    window?.close()
                    // Restore a 25-minute session with six minutes left.
                    let now = Date()
                    timer.apply(.start("Simulated focus"), at: now - 19 * 60, owner: owner)
                    try storage.save(timer.draft, owner: owner)
                    timer = try storage.load(owner: owner, at: now)
                    render(now)
                    desktopChanged()
                    try record("focus")
                    try await Task.sleep(for: .seconds(340))
                }
            } catch {
                try? record("failed")
            }
        }
    }
    private func measurePhoto(owner: UUID, source: URL, record: (String) throws -> Void) async throws {
        for cycle in 0..<10 {
            let now = Date()
            timer.apply(.start("Synthetic photo"), at: now - 1600, owner: owner)
            try storage.save(timer.draft, owner: owner)
            apply(.tick)
            presentForm(activate: false)
            guard let editor else { throw PostError.invalid }
            try await Task.sleep(for: .milliseconds(300))
            if cycle == 0 { try record("preparing") }
            await editor.prepare(.file(source))
            guard editor.thumbnail != nil else { throw PhotoError.corrupt }
            if cycle == 0 {
                try record("prepared")
                window?.close()
                try record("photo-closed")
                try await Task.sleep(for: .seconds(65))
                presentForm(activate: false)
            }
            guard let current = self.editor else { throw PostError.invalid }
            if cycle.isMultiple(of: 2) { await current.share() }
            else { current.finish() }
            guard timer.draft == nil && window == nil else { throw PostError.invalid }
        }
        try record("cycles")
        try await Task.sleep(for: .seconds(75))
    }

}

let storage = try AppStorage(arguments: CommandLine.arguments)
let app = NSApplication.shared
if !storage.showsDockIcon { app.setActivationPolicy(.accessory) }
let delegate = try AppDelegate(storage: storage)
app.delegate = delegate
app.run()
