import AuthenticationServices
import Foundation
import Testing
import DorosCore
import DorosServices

@MainActor
struct BrowserCallbackTests {
    private let valid = URL(string: "doros://auth-callback?code=synthetic")!

    // ASWebAuthenticationSession can call back on SafariLaunchAgent's XPC queue.
    private func deliver(_ result: URL?, error: Error? = nil) async throws -> URL {
        try await OAuthCallback.receive { completion in
            DispatchQueue.global().async {
                dispatchPrecondition(condition: .notOnQueue(.main))
                completion(result, error)
            }
            return true
        }
    }

    @Test func backgroundSuccessReturnsToMainActor() async throws {
        let callback = try await deliver(valid)
        MainActor.assertIsolated()
        #expect(callback == valid)
    }

    @Test func backgroundCancellation() async {
        let cancelled = ASWebAuthenticationSessionError(.canceledLogin)
        await #expect(throws: AccountFailure.cancelled) { try await deliver(nil, error: cancelled) }
    }

    @Test func backgroundFailureOrWrongHostIsRejected() async {
        let wrong = URL(string: "doros://other?code=synthetic")!
        await #expect(throws: AccountFailure.invalidCallback) { try await deliver(wrong) }
        await #expect(throws: AccountFailure.invalidCallback) {
            try await deliver(valid, error: URLError(.badServerResponse))
        }
    }

    @Test func failedStartIgnoresLateCallback() async {
        await #expect(throws: AccountFailure.invalidCallback) {
            try await OAuthCallback.receive { completion in
                DispatchQueue.global().async { completion(nil, nil) }
                return false
            }
        }
    }

    @Test func duplicateCallbackCanOnlyFinishOnce() async throws {
        let result = try await OAuthCallback.receive { completion in
            completion(valid, nil)
            completion(nil, nil)
            return true
        }
        #expect(result == valid)
    }
}
