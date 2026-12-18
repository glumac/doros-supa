import AuthenticationServices
import Foundation
import Supabase
import DorosCore

package enum OAuthCallback {
    static let url = URL(string: "doros://auth-callback")!
    package static func accepts(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == self.url.scheme, components.host == self.url.host,
              components.user == nil, components.password == nil, components.port == nil,
              components.path.isEmpty || components.path == "/", components.fragment == nil,
              let query = components.queryItems, !query.contains(where: { $0.name == "error" }) else { return false }
        let codes = query.filter { $0.name == "code" }
        return codes.count == 1 && codes[0].value?.isEmpty == false
    }
}

@MainActor
private final class BrowserSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let anchor = ASPresentationAnchor()
    private var session: ASWebAuthenticationSession?
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { anchor }

    func authenticate(_ url: URL) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let browser = ASWebAuthenticationSession(url: url, callbackURLScheme: "doros") { result, error in
                if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                    continuation.resume(throwing: AccountFailure.cancelled)
                } else if let result, OAuthCallback.accepts(result) {
                    continuation.resume(returning: result)
                } else {
                    continuation.resume(throwing: AccountFailure.invalidCallback)
                }
            }
            session = browser
            browser.presentationContextProvider = self
            if !browser.start() { continuation.resume(throwing: AccountFailure.invalidCallback) }
        }
    }
}

@MainActor
package final class NativeClient: AccountClient {
    private struct Config: Decodable { let url: String; let key: String }
    let client: SupabaseClient

    package init() throws {
        guard let file = Bundle.main.url(forResource: "PublicConfig", withExtension: "plist")
            else { throw CocoaError(.fileNoSuchFile) }
        let config = try PropertyListDecoder().decode(Config.self, from: Data(contentsOf: file))
        guard let url = URL(string: config.url) else { throw CocoaError(.fileReadCorruptFile) }
        client = SupabaseClient(supabaseURL: url, supabaseKey: config.key,
            options: .init(auth: .init(storage: KeychainLocalStorage(service: "com.doros.native"),
                redirectToURL: OAuthCallback.url, flowType: .pkce, emitLocalSessionAsInitialSession: true)))
    }

    private func identity(_ session: Session) -> Account {
        Account(id: session.user.id, email: session.user.email ?? session.user.id.uuidString)
    }

    package var cached: Account? { client.auth.currentSession.map(identity) }

    package func authenticate() async throws -> Account {
        let session = try await client.auth.signInWithOAuth(provider: .google,
            redirectTo: OAuthCallback.url, launchFlow: { url in
                try await BrowserSignIn().authenticate(url)
            })
        return identity(session)
    }

    package func renewed() async throws -> Account {
        do { return identity(try await client.auth.session) }
        catch is URLError { throw AccountFailure.offline }
        catch let error as AuthError {
            if [.sessionNotFound, .refreshTokenNotFound, .refreshTokenAlreadyUsed].contains(error.errorCode) {
                throw AccountFailure.expired
            }
            throw error
        }
    }

    nonisolated package func isDeleted(_ id: UUID) async throws -> Bool {
        struct Profile: Decodable { let deleted_at: String? }
        do {
            let profile: Profile = try await client.from("users").select("deleted_at")
                .eq("id", value: id).single().execute().value
            return profile.deleted_at != nil
        } catch is URLError { throw AccountFailure.offline }
    }

    package func signOut() async throws { try await client.auth.signOut(scope: .local) }
}

@MainActor
package final class SimulatedClient: AccountClient {
    private let user = Account(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!,
                               email: "Local test account")
    private var signedIn: Bool
    package init(signedIn: Bool = true) { self.signedIn = signedIn }
    package var cached: Account? { signedIn ? user : nil }
    package func authenticate() async throws -> Account {
        signedIn = true
        return user
    }
    package func renewed() async throws -> Account { user }
    nonisolated package func isDeleted(_ id: UUID) async throws -> Bool { false }
    package func signOut() async throws { signedIn = false }
}
