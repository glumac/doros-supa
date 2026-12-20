import AppKit

extension NSAlert {
    /// The app lives in the menu bar and is usually inactive, so a bare runModal can open behind
    /// other windows or on another Space while the modal session greys out the whole tomato menu.
    @MainActor @discardableResult
    func runInFront() -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        window.collectionBehavior.insert(.moveToActiveSpace)
        return runModal()
    }
}
