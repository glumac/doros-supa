package enum HelperInstallation: Sendable {
    case missing, outdated, current
}

/// Which site-blocking rows the tomato menu shows. `installation` is nil until the helper
/// file has been inspected; setup is only offered once that inspection or a check says so.
package struct BlockingMenu: Equatable {
    package enum Item: Equatable {
        case checking, unavailable, setUp, update, checkAgain, block, unblock
        case enable(on: Bool)
        case duringFocus(on: Bool)
    }

    package var simulated: Bool
    package var checking: Bool
    package var error: Bool
    package var enabled: Bool
    package var ready: Bool
    package var blocked: Bool
    package var preference: Bool
    package var installation: HelperInstallation?

    package init(simulated: Bool = false, checking: Bool = false, error: Bool = false, enabled: Bool = false,
                 ready: Bool = false, blocked: Bool = false, preference: Bool = true,
                 installation: HelperInstallation? = nil) {
        self.simulated = simulated
        self.checking = checking
        self.error = error
        self.enabled = enabled
        self.ready = ready
        self.blocked = blocked
        self.preference = preference
        self.installation = installation
    }

    package var canEnable: Bool { ready || enabled || (installation == .current && !error) }

    private var needsSetup: Bool {
        installation == .missing || installation == .outdated || (error && !ready)
    }

    package var items: [Item] {
        if checking { return [.checking] }
        var items = [Item]()
        if error { items.append(.unavailable) }
        if !simulated {
            if canEnable { items.append(.enable(on: enabled)) }
            if needsSetup { items.append(installation == .outdated ? .update : .setUp) }
            items.append(.checkAgain)
        }
        if ready && enabled {
            items.append(blocked ? .unblock : .block)
            items.append(.duringFocus(on: preference))
        }
        return items
    }
}
