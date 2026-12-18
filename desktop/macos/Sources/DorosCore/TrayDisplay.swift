import Foundation

package struct TrayDisplay: Equatable {
    package enum Image: Equatable {
        case idle, tomato(String, paused: Bool), done
    }
    package let image: Image
    package let title: String
    package let hint: String
}

extension FocusTimer {
    package func display(at now: Date, inside: Bool) -> TrayDisplay {
        guard let draft else { return TrayDisplay(image: .idle, title: "", hint: "Doros") }
        if draft.phase == .finished {
            return TrayDisplay(image: .done, title: "", hint: "Doros: doro done, log it")
        }
        let countdown = Countdown(remaining(at: now))
        let paused = !ticking
        let image: TrayDisplay.Image = inside || paused
            ? .tomato(inside ? countdown.label : "", paused: paused) : .idle
        return TrayDisplay(image: image, title: inside ? "" : (paused ? "⏸ " : "") + countdown.time,
                           hint: "Doros: " + countdown.time + " left" + (paused ? " (paused)" : ""))
    }
}
