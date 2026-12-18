import Foundation

package struct Account: Equatable, Sendable {
    package let id: UUID
    package let email: String
    package init(id: UUID, email: String) {
        self.id = id
        self.email = email
    }
}

package enum AccountFailure: Error { case cancelled, offline, expired, invalidCallback }

@MainActor
package protocol AccountClient {
    var cached: Account? { get }
    func authenticate() async throws -> Account
    func renewed() async throws -> Account
    func isDeleted(_ id: UUID) async throws -> Bool
    func signOut() async throws
}

@MainActor
package final class AccountSession {
    package enum State {
        case signedOut, checking, active, deleted, offline, expired, failed
    }
    package private(set) var state: State = .signedOut
    package private(set) var account: Account?
    package var canShare: Bool { state == .active && account != nil }
    private let client: any AccountClient

    package init(client: any AccountClient) { self.client = client }

    package func canDisplayDraft(ownedBy id: UUID) -> Bool {
        account?.id == id && state != .deleted && state != .checking
    }

    package func signIn() async { await resolve(interactive: true) }
    package func refresh() async { await resolve(interactive: false) }

    private func resolve(interactive: Bool) async {
        guard state != .checking else { return }
        state = .checking
        guard interactive || client.cached != nil else {
            account = nil
            state = .signedOut
            return
        }
        do {
            let user = try await (interactive ? client.authenticate() : client.renewed())
            account = user
            state = try await client.isDeleted(user.id) ? .deleted : .active
        } catch AccountFailure.cancelled {
            account = nil
            state = .signedOut
        } catch AccountFailure.expired {
            account = nil
            state = .expired
        } catch AccountFailure.offline {
            account = client.cached
            state = .offline
        } catch {
            account = client.cached
            state = .failed
        }
    }

    package func signOut() async {
        state = .checking
        account = nil
        do {
            try await client.signOut()
            state = .signedOut
        } catch {
            state = client.cached == nil ? .signedOut : .failed
        }
    }
}
