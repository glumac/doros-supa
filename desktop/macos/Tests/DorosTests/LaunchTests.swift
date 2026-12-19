import Foundation
import Testing
import DorosCore
import DorosServices

@Test func integrationsRequireBothInstalledBundleAndRegularLaunch() {
    #expect(!LaunchMode.standard.permitsIntegrations(cutover: nil))
    #expect(!LaunchMode.standard.permitsIntegrations(cutover: "disabled"))
    #expect(LaunchMode.standard.permitsIntegrations(cutover: "enabled"))
    #expect(!LaunchMode.isolated.permitsIntegrations(cutover: "enabled"))
}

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

@Test func authDependencyIsPinned() throws {
    let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    struct Lock: Decodable {
        struct Pin: Decodable {
            struct State: Decodable { let version: String? }
            let identity: String
            let state: State
        }
        let pins: [Pin]
    }
    let pins = try JSONDecoder().decode(Lock.self, from: Data(contentsOf: package.appendingPathComponent("Package.resolved")))
    #expect(pins.pins.first { $0.identity == "supabase-swift" }?.state.version == "2.41.0")
}

@Test func signedScoreRequiresSeparateExplicitLaunch() throws {
    let plain = try AppStorage(arguments: ["--isolated", "--signed-in-score", UUID().uuidString])
    #expect(!plain.signedScore)
    let score = try AppStorage(arguments: ["--signed-in-score", UUID().uuidString])
    #expect(score.signedScore)
    #expect(score.mode == .isolated)
    #expect(score.baseline != nil)
}

@Test func nativeControlsAlwaysReachableWithoutTomato() {
    #expect(NativePanel.open(owner: nil, phase: nil) == .account)
    let user = UUID()
    #expect(NativePanel.open(owner: user, phase: nil) == .start)
    #expect(NativePanel.open(owner: user, phase: .running(deadline: Date())) == .timer)
    #expect(NativePanel.open(owner: user, phase: .paused(remaining: 60)) == .timer)
    #expect(NativePanel.open(owner: user, phase: .finished) == .log)
    #expect(NativePanel.open(owner: nil, phase: .finished) == .account)
}

@Test func probePresentationIsSeparateFromInstalledApp() throws {
    let user = try AppStorage(arguments: ["DorosNative"])
    let test = try AppStorage(arguments: ["DorosNative", "--isolated", "--baseline", UUID().uuidString])
    #expect(user.showsDockIcon)
    #expect(!test.showsDockIcon)
    #expect(test.mode.statusItemName != user.mode.statusItemName)
}

@Test func menuProbeIsOnlyAvailableInIsolatedMode() throws {
    let args = ["--baseline", UUID().uuidString, "--check-menu"]
    #expect(try !AppStorage(arguments: args).checkMenu)
    #expect(try AppStorage(arguments: ["--isolated"] + args).checkMenu)
    #expect(try !AppStorage(arguments: ["--signed-in-score", UUID().uuidString, "--check-menu"]).checkMenu)
}
