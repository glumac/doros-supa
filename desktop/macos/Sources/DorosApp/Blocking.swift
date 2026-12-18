import AppKit
import DorosCore
import DorosServices

@MainActor
final class Blocking: NSObject {
    private let helper: SiteHelper
    private var rule = BlockRule()
    private var enabled = false
    private var ready = false
    private var outdated = false
    private var blocked = false
    private var checking = false
    private var pending: Task<Void, Never>?
    private var stopping = false
    private var startup = true
    private var error = false
    private let simulated: Bool

    init(simulated: Bool) {
        self.simulated = simulated
        helper = simulated ? .simulated() : .installedHelper()
        super.init()
        if !simulated {
            rule.setPreference(UserDefaults.standard.object(forKey: "blockDuringFocus") as? Bool ?? true)
            enabled = UserDefaults.standard.bool(forKey: "blockingEnabled")
        } else { enabled = true }
        if enabled { check() }
    }

    func update(_ draft: Draft?, wake: Bool = false) {
        rule.update(draft, now: Date(), startup: startup)
        if rule.wanted { startup = false }
        if enabled && (wake || !ready && rule.wanted) { check() }
        else { reconcile() }
    }

    @objc private func check() {
        guard !checking && !stopping else { return }
        checking = true
        Task {
            outdated = await helper.inspect() == .outdated
            do {
                blocked = try await helper.check()
                ready = true
                error = false
            } catch {
                ready = false
                self.error = true
            }
            checking = false
            reconcile()
        }
    }

    private func reconcile() {
        pending?.cancel()
        guard enabled, ready, !stopping, !checking else { return }
        let wanted = rule.wanted
        let delay = rule.delay
        pending = Task {
            if !wanted && delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled, !stopping else { return }
            startup = false
            guard blocked != wanted else { return }
            do {
                try await helper.set(wanted)
                blocked = wanted
                error = false
                if rule.wanted != wanted { reconcile() }
            } catch {
                ready = false
                self.error = true
            }
        }
    }

    @objc private func toggle() {
        rule.manual(!blocked)
        reconcile()
    }

    @objc private func togglePreference() {
        rule.setPreference(!rule.preference)
        if !simulated { UserDefaults.standard.set(rule.preference, forKey: "blockDuringFocus") }
        reconcile()
    }

    @objc private func toggleEnabled() {
        guard ready || enabled else { return }
        if enabled {
            pending?.cancel()
            checking = true
            Task {
                do {
                    try await helper.set(false)
                    blocked = false
                    enabled = false
                    UserDefaults.standard.set(false, forKey: "blockingEnabled")
                } catch { self.error = true }
                checking = false
            }
        } else {
            let alert = NSAlert()
            alert.messageText = "Enable site blocking?"
            alert.informativeText = "Quit Electron first. Both apps control the same system helper."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Electron Has Quit — Enable")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
            enabled = true
            UserDefaults.standard.set(true, forKey: "blockingEnabled")
            check()
        }
    }

    @objc private func setup() {
        let installer = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/helper/install-helper.sh")
        let alert = NSAlert()
        alert.messageText = outdated ? "Update site blocking" : "Set up site blocking"
        alert.informativeText = "Run the installer yourself in Terminal with administrator privileges, then choose Check Again. This changes the system helper and its sudoers rule. Existing connections, VPNs and custom DNS may bypass blocking."
        alert.addButton(withTitle: "Reveal Installer")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([installer])
        }
    }

    func append(to menu: NSMenu) {
        func item(_ title: String, _ action: Selector, checked: Bool = false) {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            row.target = self
            row.state = checked ? .on : .off
        }
        if checking { menu.addItem(withTitle: "Checking site blocking…", action: nil, keyEquivalent: ""); return }
        if error { menu.addItem(withTitle: "Blocking unavailable — check setup", action: nil, keyEquivalent: "") }
        if !simulated {
            if ready || enabled { item("Enable Site Blocking", #selector(toggleEnabled), checked: enabled) }
            if !ready || outdated { item(outdated ? "Update Site Blocking…" : "Set Up Site Blocking…", #selector(setup)) }
            item("Check Again", #selector(check))
        }
        if ready && enabled {
            item(blocked ? "Unblock Sites Now" : "Block Sites Now", #selector(toggle))
            item("Block Sites During Focus", #selector(togglePreference), checked: rule.preference)
        }
    }

    func stop() async {
        stopping = true
        pending?.cancel()
        await helper.stop(enabled: enabled)
    }
}
