import Foundation
import Testing
import DorosCore
import DorosServices

@MainActor
final class FakeAccount: AccountClient {
    var cached: Account?
    var result: Result<Account, AccountFailure>
    var deleted = false
    var renewals = 0

    init(_ account: Account) {
        cached = account
        result = .success(account)
    }

    func authenticate() async throws -> Account { try result.get() }
    func renewed() async throws -> Account {
        renewals += 1
        return try result.get()
    }
    func isDeleted(_ id: UUID) async throws -> Bool { deleted }
    func signOut() async throws { cached = nil }
}

@MainActor
struct AccountTests {
    let user = Account(id: UUID(), email: "test@example.invalid")

    @Test func callbacks() {
        for invalid in ["doros://other?code=abc", "https://auth-callback?code=abc",
                        "doros://auth-callback", "doros://auth-callback.evil?code=x",
                        "doros://auth-callback?error=denied&code=x"] {
            #expect(!OAuthCallback.accepts(URL(string: invalid)!))
        }
        #expect(OAuthCallback.accepts(URL(string: "doros://auth-callback?code=abc")!))
    }

    @Test func signInStartsAtSite() {
        let supabase = URL(string: "https://project.supabase.co")!
        let query = "provider=google&code_challenge=a%2Bb&code_challenge_method=s256&redirect_to=doros%3A%2F%2Fauth-callback"
        let authorize = URL(string: "https://project.supabase.co/auth/v1/authorize?\(query)")!
        #expect(SignInEntry.url(for: authorize, supabase: supabase)
                == URL(string: "https://crush.quest/auth/v1/authorize?\(query)")!)
        // Anything the site does not forward opens unchanged, so sign-in still works.
        for other in ["https://evil.example/auth/v1/authorize?provider=google",
                      "http://project.supabase.co/auth/v1/authorize?provider=google",
                      "https://project.supabase.co/auth/v1/token?provider=google",
                      "https://project.supabase.co:8443/auth/v1/authorize?provider=google",
                      "https://user@project.supabase.co/auth/v1/authorize?provider=google",
                      "https://project.supabase.co/auth/v1/authorize?provider=google#frag"] {
            let url = URL(string: other)!
            #expect(SignInEntry.url(for: url, supabase: supabase) == url)
        }
    }

    @Test func session() async {
        let service = FakeAccount(user)
        let session = AccountSession(client: service)
        #expect(!session.canShare)
        service.result = .failure(.offline)
        await session.refresh()
        #expect(session.account == user)
        #expect(!session.canShare)
        service.result = .failure(.expired)
        await session.refresh()
        #expect(session.account == nil)
        service.result = .failure(.cancelled)
        await session.signIn()
        #expect(session.account == nil)
        service.result = .success(user)
        service.deleted = true
        await session.signIn()
        #expect(session.state == .deleted)
        #expect(!session.canShare)
        service.deleted = false
        await session.refresh()
        #expect(session.canShare)
        #expect(service.renewals == 3)
        await session.signOut()
        #expect(service.cached == nil)
        #expect(session.account == nil)
    }

    @Test func preserveEditsOnlyForOwner() throws {
        let storage = try AppStorage(arguments: ["--isolated"])
        defer { try? FileManager.default.removeItem(at: storage.directory) }
        let other = UUID()
        var timer = FocusTimer()
        let now = Date()
        timer.apply(.start("Read"), at: now, owner: user.id)
        timer.apply(.tick, at: now + 1600, owner: user.id)
        timer.apply(.edit("New", "Notes"), at: now, owner: user.id)
        try storage.save(timer.draft, owner: user.id)
        #expect(throws: (any Error).self) { try storage.save(timer.draft, owner: other) }
        #expect(try storage.load(owner: other, at: now).draft == nil)
        let recovered = try storage.load(owner: user.id, at: now)
        #expect(recovered.draft?.id == timer.draft?.id)
        #expect(recovered.draft?.task == "New")
        #expect(recovered.draft?.notes == "Notes")
        timer.apply(.discard, at: now, owner: other)
        #expect(timer.draft != nil)
        timer.apply(.discard, at: now, owner: user.id)
        try storage.save(timer.draft, owner: user.id)
        #expect(try storage.load(owner: user.id, at: now).draft == nil)
    }
}

extension AccountTests {
    @Test func refreshCannotExposeAnotherAccountsDraft() async {
        let service = FakeAccount(user)
        let session = AccountSession(client: service)
        await session.refresh()
        #expect(session.canDisplayDraft(ownedBy: user.id))
        service.result = .success(Account(id: UUID(), email: "second@example.invalid"))
        await session.refresh()
        #expect(!session.canDisplayDraft(ownedBy: user.id))
        service.deleted = true
        service.result = .success(user)
        await session.refresh()
        #expect(!session.canDisplayDraft(ownedBy: user.id))
    }
}
