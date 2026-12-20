import Testing
import DorosCore

struct BlockingMenuTests {
    @Test func installedHelperOffersEnableWithoutSetupBeforeAnyCheck() {
        let menu = BlockingMenu(installation: .current)
        #expect(menu.items == [.enable(on: false), .checkAgain])
        #expect(menu.canEnable)
    }

    @Test func unknownInstallationOffersOnlyCheckAgain() {
        let menu = BlockingMenu()
        #expect(menu.items == [.checkAgain])
        #expect(!menu.canEnable)
    }

    @Test func missingHelperOffersSetup() {
        let menu = BlockingMenu(installation: .missing)
        #expect(menu.items == [.setUp, .checkAgain])
        #expect(!menu.canEnable)
        let failed = BlockingMenu(error: true, installation: .missing)
        #expect(failed.items == [.unavailable, .setUp, .checkAgain])
    }

    @Test func outdatedHelperOffersUpdate() {
        let menu = BlockingMenu(enabled: true, ready: true, installation: .outdated)
        #expect(menu.items == [.enable(on: true), .update, .checkAgain, .block, .duringFocus(on: true)])
        #expect(BlockingMenu(installation: .outdated).items == [.update, .checkAgain])
    }

    @Test func failedCheckOnInstalledHelperOffersSetupInsteadOfEnable() {
        // A missing sudoers rule makes the status check fail while the helper file is current.
        let menu = BlockingMenu(error: true, installation: .current)
        #expect(menu.items == [.unavailable, .setUp, .checkAgain])
        #expect(!menu.canEnable)
        let enabled = BlockingMenu(error: true, enabled: true, installation: .current)
        #expect(enabled.items == [.unavailable, .enable(on: true), .setUp, .checkAgain])
    }

    @Test func readyAndEnabledOffersBlockingControls() {
        let menu = BlockingMenu(enabled: true, ready: true, blocked: true, preference: false, installation: .current)
        #expect(menu.items == [.enable(on: true), .checkAgain, .unblock, .duringFocus(on: false)])
    }

    @Test func checkingHidesEverythingElse() {
        let menu = BlockingMenu(checking: true, error: true, enabled: true, ready: true, installation: .missing)
        #expect(menu.items == [.checking])
    }

    @Test func simulatedHelperShowsOnlyBlockingControls() {
        let menu = BlockingMenu(simulated: true, enabled: true, ready: true, installation: .current)
        #expect(menu.items == [.block, .duringFocus(on: true)])
    }
}
