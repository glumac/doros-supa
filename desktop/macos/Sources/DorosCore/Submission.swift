import Foundation

package struct Attachment: Codable, Equatable, Sendable {
    package enum Format: String, Codable, Sendable {
        case jpeg = "jpg", png, gif, webp
        package var mime: String { "image/" + (self == .jpeg ? "jpeg" : rawValue) }
    }
    package let id: UUID
    package let format: Format
    package let still: Bool
    package init(id: UUID = UUID(), format: Format, still: Bool) {
        self.id = id
        self.format = format
        self.still = still
    }
    package var name: String { id.uuidString.lowercased() + "." + format.rawValue }
    package func path(for owner: UUID) -> String { owner.uuidString.lowercased() + "/" + name }
}

package struct Progress: Codable, Equatable, Sendable {
    var uploaded = false
    package var attempted = false
    var serverID = false
}

package struct Insert: Encodable, Sendable {
    package let id: String?
    package let user_id: String
    package let launch_at: String
    package let task: String
    package let notes: String?
    package let image_url: String?
    package init(_ draft: Draft) {
        id = draft.progress?.serverID == true ? nil : draft.id.uuidString.lowercased()
        user_id = draft.owner.uuidString.lowercased()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        launch_at = formatter.string(from: draft.started)
        task = draft.task.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = draft.notes.isEmpty ? nil : draft.notes
        image_url = draft.attachment?.path(for: draft.owner)
    }
    private enum Keys: CodingKey { case id, user_id, launch_at, task, notes, image_url, completed }
    package func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Keys.self)
        try fields.encodeIfPresent(id, forKey: .id)
        try fields.encode(user_id, forKey: .user_id)
        try fields.encode(launch_at, forKey: .launch_at)
        try fields.encode(task, forKey: .task)
        try fields.encode(notes, forKey: .notes)
        try fields.encode(image_url, forKey: .image_url)
        try fields.encode(true, forKey: .completed)
    }
}

package enum PostError: Error, Equatable {
    case account, busy, invalid, exists, duplicate, conflict, idRejected, network
}

@MainActor
package protocol Posting {
    func verify() async throws -> UUID?
    func upload(_ attachment: Attachment, owner: UUID) async throws
    func insert(_ row: Insert) async throws
    func lookup(_ row: Insert) async throws -> [UUID]
}

@MainActor
package final class Submission {
    private var sending = false
    private var confirmed: UUID?
    package init() {}

    package func send(_ draft: Draft, api: any Posting, save: (Draft) throws -> Void) async throws {
        guard !sending, confirmed != draft.id else { throw PostError.busy }
        guard draft.phase == .finished, !Insert(draft).task.isEmpty else { throw PostError.invalid }
        sending = true
        defer { sending = false }
        var pending = draft
        var progress = draft.progress ?? Progress()
        func persist() throws {
            pending.progress = progress
            try save(pending)
        }
        try persist()
        guard try await api.verify() == draft.owner else { throw PostError.account }
        if let image = draft.attachment, !progress.uploaded {
            do { try await api.upload(image, owner: draft.owner) }
            catch PostError.exists {
                // Only the just-persisted, owner-scoped, immutable UUID path is reused.
            }
            progress.uploaded = true
            try persist()
        }
        let row = Insert(pending)
        if progress.serverID {
            let matches = try await api.lookup(row)
            if matches == [draft.owner] { confirmed = draft.id; return }
            guard matches.isEmpty else { throw PostError.conflict }
        }
        let retry = progress.attempted
        progress.attempted = true
        try persist()
        do {
            try await api.insert(row)
        } catch PostError.duplicate {
            guard retry, row.id != nil, try await api.lookup(row) == [draft.owner] else {
                throw PostError.conflict
            }
        } catch PostError.idRejected where row.id != nil {
            progress.serverID = true
            try persist()
            throw PostError.idRejected
        }
        confirmed = draft.id
    }
}

extension PostError {
    package static func classify(code: String?, message: String) -> Self {
        if code == "23505" { return .duplicate }
        if code == "428C9", message.contains("column \"id\"") { return .idRejected }
        return .network
    }
}
