import Foundation

package struct BlockRule {
    private var running = false
    private var force = false
    private var session: UUID?
    private var skipped: UUID?
    private static let startupDelay = 15
    package private(set) var preference: Bool
    // The helper can finish its status check before the account loads its timer.
    package private(set) var delay = Self.startupDelay
    package var wanted: Bool { force || (preference && running && skipped != session) }

    package init(preference: Bool = true) {
        self.preference = preference
    }

    package mutating func update(_ draft: Draft?, now: Date, startup: Bool = false) {
        switch draft?.phase {
        case .running(let deadline) where deadline > now:
            running = true
            session = draft?.id
        case .paused:
            running = false
            session = draft?.id
        default:
            running = false
            session = nil
        }
        if skipped != session { skipped = nil }
        delay = wanted ? 0 : (startup ? Self.startupDelay : 3)
    }

    package mutating func manual(_ on: Bool) {
        let automatic = running && preference
        force = on && !automatic
        skipped = !on && automatic ? session : nil
        delay = 0
    }

    package mutating func setPreference(_ on: Bool) {
        preference = on
        delay = 0
    }
}

package struct Preferences {
    package let inside: Bool
    package let block: Bool
    package init(data: Data) {
        let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        func boolean(_ key: String) -> Bool {
            guard let n = fields?[key] as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return true }
            return n.boolValue
        }
        inside = boolean("countdownInTomato")
        block = boolean("blockDuringFocus")
    }
}
