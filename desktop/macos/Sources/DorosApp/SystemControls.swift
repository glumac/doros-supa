import AppKit
import Carbon
import ServiceManagement
import UserNotifications
import DorosCore
import DorosServices

@MainActor
final class SystemControls: NSObject, UNUserNotificationCenterDelegate {
    static let site = URL(string: "https://crush.quest/")!
    private var shortcut: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var conflict = false
    private let installed: Bool
    var profile: UUID?
    var route: ((UUID) -> Void)?
    let blocking: Blocking?

    init(mode: LaunchMode) {
        installed = mode.permitsIntegrations(cutover: Bundle.main.object(forInfoDictionaryKey: "DorosCutover") as? String)
        if installed { Preferences.cutover() }
        blocking = installed || mode == .isolated ? Blocking(simulated: mode == .isolated) : nil
        super.init()
        if mode == .standard {
            UNUserNotificationCenter.current().delegate = self
            if installed && UserDefaults.standard.bool(forKey: "showShortcut") { toggleShortcut() }
        }
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { @Sendable _, _ in }
    }

    func notify(_ id: UUID) {
        UNUserNotificationCenter.current().getNotificationSettings { @Sendable settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "Doro done 🍅"
            content.body = "Your draft is ready to log."
            content.sound = .default
            let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let id = UUID(uuidString: response.notification.request.identifier) else { return }
        await MainActor.run { route?(id) }
    }

    @objc func show() { NSWorkspace.shared.open(Self.site) }
    @objc private func stats() { NSWorkspace.shared.open(Self.site.appendingPathComponent("stats")) }
    @objc private func user() {
        if let profile { NSWorkspace.shared.open(Self.site.appendingPathComponent("user/" + profile.uuidString.lowercased())) }
    }

    @objc private func loginItem() {
        Task {
            do {
                switch SMAppService.mainApp.status {
                case .enabled: try await SMAppService.mainApp.unregister()
                case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
                default: try SMAppService.mainApp.register()
                }
            } catch {
                let alert = NSAlert()
                alert.messageText = "Could not change Launch at Login"
                alert.informativeText = "Check Doros Native in System Settings → Login Items."
                alert.runInFront()
            }
        }
    }

    @objc private func toggleShortcut() {
        if let shortcut {
            UnregisterEventHotKey(shortcut)
            self.shortcut = nil
        } else {
            if handler == nil {
                var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
                InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                    var key = EventHotKeyID()
                    guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                        EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                        key.signature == 0x444F524F else { return OSStatus(eventNotHandledErr) }
                    Task { @MainActor in NSWorkspace.shared.open(SystemControls.site) }
                    return noErr
                }, 1, &spec, nil, &handler)
            }
            let key = EventHotKeyID(signature: 0x444F524F, id: 1)
            conflict = handler == nil || RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(cmdKey | optionKey),
                key, GetApplicationEventTarget(), 0, &shortcut) != noErr
        }
        UserDefaults.standard.set(shortcut != nil, forKey: "showShortcut")
    }

    func append(to menu: NSMenu) {
        func item(_ title: String, _ action: Selector, checked: Bool = false) {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            row.target = self
            row.state = checked ? .on : .off
        }
        item("Show Doros", #selector(show))
        if profile != nil { item("My Profile", #selector(user)) }
        item("Statistics", #selector(stats))
        menu.addItem(.separator())
        let state = SMAppService.mainApp.status
        item(state == .requiresApproval ? "Approve Launch at Login…" : "Launch at Login",
             #selector(loginItem), checked: state == .enabled)
        if installed {
            item(conflict ? "⌥⌘D unavailable — Retry" : "Show Doros with ⌥⌘D", #selector(toggleShortcut),
                 checked: shortcut != nil)
            blocking?.append(to: menu)
        }
    }
}
