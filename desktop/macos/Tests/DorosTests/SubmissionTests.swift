import Foundation
import Testing
import DorosCore

@MainActor
final class FakePosts: Posting {
    var user: UUID?
    var uploads = [String]()
    var rows = [Insert]()
    var uploadError: PostError?
    var insertError: PostError?
    var matches = [UUID]()
    var failLookup = false
    func verify() async throws -> UUID? { user }
    func upload(_ attachment: Attachment, owner: UUID) async throws {
        uploads.append(attachment.path(for: owner))
        if let uploadError { throw uploadError }
    }
    func insert(_ row: Insert) async throws {
        rows.append(row)
        if let insertError { throw insertError }
    }
    func lookup(_ row: Insert) async throws -> [UUID] {
        if failLookup { throw PostError.network }
        return matches
    }
}

@MainActor
struct SubmissionTests {
    let owner = UUID()
    let api = FakePosts()
    let submit = Submission()
    func finished() -> Draft {
        var timer = FocusTimer()
        let now = Date()
        timer.apply(.start("Write"), at: now, owner: owner)
        timer.apply(.tick, at: now + 1600, owner: owner)
        var draft = timer.draft!
        draft.attachment = Attachment(format: .jpeg, still: false)
        api.user = owner
        return draft
    }

    @Test func fixture() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/pomodoro.json")
        let data = try Data(contentsOf: file)
        struct Fixture: Decodable {
            let id, owner, attachment: UUID
            let timestamp: Double
            let task, notes, webPath, nativePath: String
        }
        let f = try JSONDecoder().decode(Fixture.self, from: data)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var draft = Draft(id: f.id, owner: f.owner, started: Date(timeIntervalSince1970: f.timestamp/1000),
                          task: " " + f.task, phase: .finished)
        for key in ["withoutPhoto", "withPhoto"] {
            if key == "withPhoto" {
                draft.notes = f.notes
                draft.attachment = Attachment(id: f.attachment, format: .jpeg, still: false)
            }
            let payload = try JSONEncoder().encode(Insert(draft))
            let actual = try #require(JSONSerialization.jsonObject(with: payload) as? NSDictionary)
            #expect(actual == json[key] as? NSDictionary)
        }
        #expect(f.webPath == "\(f.owner.uuidString.lowercased())/\(Int(f.timestamp)).jpg")
        #expect(Insert(draft).image_url == f.nativePath)
    }

    @Test func interruptedUploadAndInsert() async throws {
        var draft = finished()
        api.uploadError = .network
        await #expect(throws: PostError.network) { try await submit.send(draft, api: api) { draft = $0 } }
        #expect(draft.progress != nil)
        api.uploadError = .exists
        api.insertError = .network
        await #expect(throws: PostError.network) { try await submit.send(draft, api: api) { draft = $0 } }
        #expect(api.uploads.count == 2 && api.uploads.first == api.uploads.last)
        api.insertError = .duplicate
        api.matches = [UUID()]
        await #expect(throws: PostError.conflict) { try await submit.send(draft, api: api) { draft = $0 } }
        api.matches = [owner]
        try await submit.send(draft, api: api) { draft = $0 }
        #expect(api.uploads.count == 2)
        #expect(api.rows.allSatisfy { $0.id == draft.id.uuidString.lowercased() })
    }

    @Test func fallback() async throws {
        var draft = finished()
        api.insertError = .idRejected
        await #expect(throws: PostError.idRejected) { try await submit.send(draft, api: api) { draft = $0 } }
        api.failLookup = true
        await #expect(throws: PostError.network) { try await submit.send(draft, api: api) { draft = $0 } }
        api.failLookup = false
        api.matches = [owner, owner]
        await #expect(throws: PostError.conflict) { try await submit.send(draft, api: api) { draft = $0 } }
        #expect(api.rows.count == 1)
        api.matches = []
        api.insertError = .network
        await #expect(throws: PostError.network) { try await submit.send(draft, api: api) { draft = $0 } }
        #expect(api.rows.last?.id == nil)
        api.matches = [owner]
        try await submit.send(draft, api: api) { draft = $0 }
        #expect(api.rows.count == 2)
    }

    @Test func authorizationAndDoubleClick() async throws {
        var draft = finished()
        api.user = nil
        await #expect(throws: PostError.account) { try await submit.send(draft, api: api) { draft = $0 } }
        api.user = UUID()
        await #expect(throws: PostError.account) { try await submit.send(draft, api: api) { draft = $0 } }
        #expect(api.uploads.isEmpty)
        api.user = owner
        try await submit.send(draft, api: api) { draft = $0 }
        await #expect(throws: PostError.busy) { try await submit.send(draft, api: api) { draft = $0 } }
        #expect(api.rows.count == 1)
    }
}

@Test func onlyExplicitIDRejectionAllowsFallback() {
    #expect(PostError.classify(code: "23505", message: "") == .duplicate)
    #expect(PostError.classify(code: "42501", message: "Permission denied") == .network)
    #expect(PostError.classify(code: "428C9", message: "cannot insert a non-DEFAULT value into column \"id\"") == .idRejected)
    #expect(PostError.classify(code: "428C9", message: "cannot insert into another column") == .network)
}
