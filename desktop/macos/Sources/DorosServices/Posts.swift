import Foundation
import Supabase
import DorosCore

@MainActor
package final class Posts: Posting {
    private let session: AccountSession
    private let storage: AppStorage
    private let client: SupabaseClient?

    package init(session: AccountSession, storage: AppStorage, native: NativeClient?) {
        precondition((storage.mode == .isolated) == (native == nil))
        self.client = native?.client
        self.session = session
        self.storage = storage
    }

    package func verify() async throws -> UUID? {
        await session.refresh()
        return session.canShare ? session.account?.id : nil
    }

    nonisolated package func upload(_ attachment: Attachment, owner: UUID) async throws {
        let url = storage.photoURL(attachment, owner)
        guard let client else {
            _ = try Data(contentsOf: url)
            return
        }
        guard client.auth.currentUser?.id == owner else { throw PostError.account }
        do {
            _ = try await client.storage.from("pomodoro-images").upload(
                attachment.path(for: owner), fileURL: url,
                options: FileOptions(contentType: attachment.format.mime, upsert: false))
        } catch let error as StorageError where error.statusCode == "409" {
            throw PostError.exists
        }
    }

    nonisolated package func insert(_ row: Insert) async throws {
        guard let client else {
            _ = try JSONEncoder().encode(row)
            return
        }
        guard client.auth.currentUser?.id == UUID(uuidString: row.user_id) else { throw PostError.account }
        do {
            try await client.from("pomodoros").insert(row, returning: .minimal).execute()
        } catch let error as PostgrestError {
            throw PostError.classify(code: error.code, message: error.message)
        }
    }

    nonisolated package func lookup(_ row: Insert) async throws -> [UUID] {
        struct Match: Decodable { let user_id: UUID }
        guard let client else { return [] }
        guard client.auth.currentUser?.id == UUID(uuidString: row.user_id) else { throw PostError.account }
        let query = client.from("pomodoros").select("user_id")
        if let id = row.id {
            _ = query.eq("id", value: id)
        } else {
            _ = query.eq("user_id", value: row.user_id)
                .eq("launch_at", value: row.launch_at).eq("task", value: row.task)
        }
        let matches: [Match] = try await query.limit(2).execute().value
        return matches.map(\.user_id)
    }
}
