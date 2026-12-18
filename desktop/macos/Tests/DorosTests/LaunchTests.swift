import Foundation
import Testing
import DorosCore
import DorosServices

@Test func developmentLaunchUsesFreshTemporaryData() throws {
    let first = try AppStorage(arguments: ["DorosNative", "--isolated"])
    let second = try AppStorage(arguments: ["DorosNative", "--isolated"])
    #expect(first.mode == .isolated)
    #expect(first.directory != second.directory)
    #expect(first.directory.deletingLastPathComponent().standardizedFileURL ==
            FileManager.default.temporaryDirectory.standardizedFileURL)
}

@Test func regularLaunchUsesOnlyNativeStorage() throws {
    let storage = try AppStorage(arguments: ["DorosNative"])
    #expect(storage.mode == .standard)
    #expect(storage.directory.path.hasSuffix("/Library/Application Support/com.doros.native"))
}

@Test func bundleHasItsOwnIdentityAndLeavesOAuthRoutingAlone() throws {
    let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: package.appendingPathComponent("Resources/Info.plist"))
    let info = try PropertyListDecoder().decode([String: String].self, from: data)
    #expect(info["CFBundleIdentifier"] == "com.doros.native")
    #expect(info["CFBundleExecutable"] == "DorosNative")
    #expect(info["LSMinimumSystemVersion"] == "13.0")
    #expect(info["CFBundleIconFile"] == "icon.icns")
    #expect(info["CFBundleURLTypes"] == nil)
}

@Test func baselineRunsOnlyWithSimulatedData() throws {
    let id = UUID()
    let args = ["DorosNative", "--baseline", id.uuidString]
    let standard = try AppStorage(arguments: args)
    #expect(standard.baseline == nil)
    let isolated = try AppStorage(arguments: args + ["--isolated"])
    #expect(isolated.baseline == id)
    #expect(try AppStorage(arguments: ["--isolated", "--baseline", "../data"]).baseline == nil)
}
