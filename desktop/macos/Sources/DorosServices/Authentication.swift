import AuthenticationServices
import Foundation
import Supabase
import DorosCore

package enum OAuthCallback {
    static let url = URL(string: "doros://auth-callback")!

    // AuthenticationServices can deliver the result on Safari's XPC queue.
    // Only the sendable stream continuation crosses that boundary. Consuming
    // one buffered result also tolerates a late callback after a failed start.
    @MainActor
    package static func receive(
        start: (@escaping @Sendable (URL?, Error?) -> Void) -> Bool
    ) async throws -> URL {
        let (results, sink) = AsyncStream.makeStream(
            of: (URL?, Error?).self, bufferingPolicy: .bufferingOldest(1))
        defer { sink.finish() }
        let started = start { @Sendable url, error in
            sink.yield((url, error))
        }
        guard started else { throw AccountFailure.invalidCallback }
        var iterator = results.makeAsyncIterator()
        guard let (result, error) = await iterator.next() else { throw AccountFailure.cancelled }
        if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
            throw AccountFailure.cancelled
        }
        guard error == nil, let result, accepts(result) else { throw AccountFailure.invalidCallback }
        return result
    }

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

/// macOS names the first host it opens in its "Wants to Use … to Sign In" prompt.
/// crush.quest forwards /auth/v1/authorize to Supabase with the query intact
/// (public/_redirects), so the prompt says crush.quest instead of the project host.
package enum SignInEntry {
    static let site = "crush.quest"
    static let path = "/auth/v1/authorize"

    package static func url(for authorize: URL, supabase: URL) -> URL {
        guard var components = URLComponents(url: authorize, resolvingAgainstBaseURL: false),
              components.scheme == "https", supabase.scheme == "https",
              let host = components.host, host == supabase.host,
              components.port == nil, components.user == nil, components.password == nil,
              components.path == path, components.fragment == nil,
              components.percentEncodedQuery?.isEmpty == false else { return authorize }
        components.host = site
        return components.url ?? authorize
    }
}

@MainActor
private final class BrowserSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let anchor = ASPresentationAnchor()
    private var session: ASWebAuthenticationSession?
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { anchor }

    func authenticate(_ url: URL) async throws -> URL {
        defer { session = nil }
        return try await OAuthCallback.receive { completion in
            let browser = ASWebAuthenticationSession(url: url, callbackURLScheme: OAuthCallback.url.scheme,
                                                     completionHandler: completion)
            session = browser
            browser.presentationContextProvider = self
            return browser.start()
        }
    }
}

@MainActor
package final class NativeClient: AccountClient {
    private struct Config: Decodable { let url: String; let key: String }
    let client: SupabaseClient
    private let supabase: URL

    package init() throws {
        guard let file = Bundle.main.url(forResource: "PublicConfig", withExtension: "plist")
            else { throw CocoaError(.fileNoSuchFile) }
        let config = try PropertyListDecoder().decode(Config.self, from: Data(contentsOf: file))
        guard let url = URL(string: config.url) else { throw CocoaError(.fileReadCorruptFile) }
        supabase = url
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
            redirectTo: OAuthCallback.url, launchFlow: { [supabase] url in
                try await BrowserSignIn().authenticate(SignInEntry.url(for: url, supabase: supabase))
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
        // Exercise the same callback boundary in isolated, signed app tests.
        _ = try await OAuthCallback.receive { completion in
            DispatchQueue.global().async {
                completion(OAuthCallback.url.appending(queryItems: [.init(name: "code", value: "synthetic")]), nil)
            }
            return true
        }
        signedIn = true
        return user
    }
    package func renewed() async throws -> Account { user }
    nonisolated package func isDeleted(_ id: UUID) async throws -> Bool { false }
    package func signOut() async throws { signedIn = false }
}
