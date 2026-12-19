import Foundation

package enum LaunchMode {
    case standard
    case isolated

    package func permitsIntegrations(cutover: String?) -> Bool {
        self == .standard && cutover == "enabled"
    }

    package var statusItemName: String {
        self == .standard ? "DorosTimer" : "DorosIsolatedTimer"
    }
}

package enum NativePanel {
    case account, start, timer, log

    package static func open(owner: UUID?, phase: Draft.Phase?) -> Self {
        guard owner != nil else { return .account }
        switch phase {
        case nil: return .start
        case .running, .paused: return .timer
        case .finished: return .log
        }
    }
}
