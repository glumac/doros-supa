import Foundation
import DorosCore

package struct AppStorage {
    package let mode: LaunchMode
    package let directory: URL
    package let baseline: UUID?

    package init(arguments: [String]) throws {
        let files = FileManager.default
        if arguments.contains("--isolated") {
            mode = .isolated
            baseline = arguments.firstIndex(of: "--baseline").flatMap {
                arguments.dropFirst($0 + 1).first.flatMap(UUID.init(uuidString:))
            }
            directory = files.temporaryDirectory
                .appendingPathComponent("com.doros.native-\((baseline ?? UUID()).uuidString)", isDirectory: true)
        } else {
            mode = .standard
            baseline = nil
            let support = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                        appropriateFor: nil, create: false)
            directory = support.appendingPathComponent("com.doros.native", isDirectory: true)
        }
    }
}

extension AppStorage {
    package func folder(_ owner: UUID) -> URL {
        directory.appendingPathComponent(owner.uuidString, isDirectory: true)
    }

    package func save(_ draft: Draft?, owner: UUID) throws {
        let file = folder(owner).appendingPathComponent("draft.json")
        let files = FileManager.default
        guard let draft else {
            if files.fileExists(atPath: file.path) { try files.removeItem(at: file) }
            return
        }
        guard draft.owner == owner else { throw CocoaError(.fileWriteNoPermission) }
        try files.createDirectory(at: folder(owner), withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(draft).write(to: file, options: .atomic)
    }

    package func load(owner: UUID, at now: Date) throws -> FocusTimer {
        let file = folder(owner).appendingPathComponent("draft.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return FocusTimer() }
        let draft = try JSONDecoder().decode(Draft.self, from: Data(contentsOf: file))
        guard draft.owner == owner else { throw CocoaError(.fileReadCorruptFile) }
        var timer = FocusTimer(draft: draft)
        timer.apply(.tick, at: now, owner: owner)
        if timer.draft != draft { try save(timer.draft, owner: owner) }
        return timer
    }
}
