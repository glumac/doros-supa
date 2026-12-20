import DorosCore
import Foundation

package actor SiteHelper {
    package typealias Installation = HelperInstallation
    private enum Action: String { case status, on, off }
    private static let installed = "/Library/PrivilegedHelperTools/doros-block"
    private let read: @Sendable (URL) -> Data?
    private let run: @Sendable (String, [String]) throws -> String
    private var stopped = false

    package init(read: @escaping @Sendable (URL) -> Data?,
                 run: @escaping @Sendable (String, [String]) throws -> String) {
        self.read = read
        self.run = run
    }

    package static func installedHelper() -> SiteHelper {
        SiteHelper(read: { try? Data(contentsOf: $0) }, run: execute)
    }

    package static func simulated() -> SiteHelper {
        SiteHelper(read: { _ in Data() }, run: { _,_ in "off" })
    }

    package func inspect() -> Installation {
        guard let installed = read(URL(fileURLWithPath: Self.installed)) else { return .missing }
        let resource = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/helper/doros-block.sh")
        return read(resource) == installed ? .current : .outdated
    }

    private func invoke(_ action: Action) throws -> String {
        try run("/usr/bin/sudo", ["-n", Self.installed, action.rawValue])
    }

    package func check() throws -> Bool {
        guard !stopped, inspect() != .missing else { throw CocoaError(.fileNoSuchFile) }
        switch try invoke(.status).trimmingCharacters(in: .whitespacesAndNewlines) {
        case "on": return true
        case "off": return false
        default: throw CocoaError(.fileReadCorruptFile)
        }
    }

    package func set(_ on: Bool) throws {
        guard !stopped else { return }
        _ = try invoke(on ? .on : .off)
    }

    package func stop(enabled: Bool) {
        guard !stopped else { return }
        stopped = true
        if enabled && inspect() != .missing { _ = try? invoke(.off) }
    }

    // Synchronous inside this actor to keep on/off/status strictly serial.
    private static func execute(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        let pipe = Pipe()
        let finished = DispatchSemaphore(value: 0)
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = pipe
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        guard finished.wait(timeout: .now() + 4) == .success else {
            if process.isRunning { process.terminate() }
            throw URLError(.timedOut)
        }
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteNoPermission) }
        return String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
    }
}
