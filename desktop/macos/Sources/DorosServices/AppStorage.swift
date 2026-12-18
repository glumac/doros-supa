import Foundation
import DorosCore

package struct AppStorage {
    package let mode: LaunchMode
    package let directory: URL
    package let baseline: UUID?
    package let signedScore: Bool
    package let checkMenu: Bool
    package var showsDockIcon: Bool { baseline == nil }

    package init(arguments: [String]) throws {
        let files = FileManager.default
        let isolated = arguments.contains("--isolated")
        let option = isolated ? "--baseline" : "--signed-in-score"
        let probe = arguments.firstIndex(of: option).flatMap {
            arguments.dropFirst($0 + 1).first.flatMap(UUID.init(uuidString:))
        }
        checkMenu = isolated && probe != nil && arguments.contains("--check-menu")
        signedScore = !isolated && probe != nil
        if isolated || signedScore {
            mode = .isolated
            baseline = probe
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

extension Preferences {
    package static func importOnce(into defaults: UserDefaults, source: () -> Data?) {
        guard !defaults.bool(forKey: "importedDesktopPreferences") else { return }
        if let data = source() {
            let settings = Preferences(data: data)
            defaults.set(settings.inside, forKey: "countdownInTomato")
            defaults.set(settings.block, forKey: "blockDuringFocus")
        }
        defaults.set(true, forKey: "importedDesktopPreferences")
    }

    package static func cutover() {
        importOnce(into: .standard) {
            guard let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                return nil
            }
            for name in ["Doros", "doros-supa"] {
                let file = root.appendingPathComponent(name).appendingPathComponent("doros-settings.json")
                if let data = try? Data(contentsOf: file) { return data }
            }
            return nil
        }
    }
}
