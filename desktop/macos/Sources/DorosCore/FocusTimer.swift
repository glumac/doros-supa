import Foundation

package struct Draft: Codable, Equatable, Sendable {
    package enum Phase: Codable, Equatable, Sendable {
        case running(deadline: Date)
        case paused(remaining: TimeInterval)
        case finished
    }

    package let id: UUID
    package let owner: UUID
    package let started: Date
    package var task: String
    package var notes = ""
    package var phase: Phase
    package var attachment: Attachment?
    package var progress: Progress?
    package var noticeHandled: Bool?

    package init(id: UUID, owner: UUID, started: Date, task: String, phase: Phase) {
        self.id = id
        self.owner = owner
        self.started = started
        self.task = task
        self.phase = phase
    }
}

package struct FocusTimer {
    package enum Action {
        case start(String), pause, resume, cancel, tick, discard, edit(String, String)
    }

    package private(set) var draft: Draft?
    package var ticking: Bool {
        if case .running = draft?.phase { return true }
        return false
    }

    package init(draft: Draft? = nil) {
        self.draft = draft
    }

    package func remaining(at now: Date) -> TimeInterval {
        switch draft?.phase {
        case .running(let deadline): max(0, deadline.timeIntervalSince(now))
        case .paused(let seconds): seconds
        default: 0
        }
    }

    package mutating func apply(_ action: Action, at now: Date, owner: UUID,
                                duration: TimeInterval = 25 * 60) {
        guard let current = draft else {
            guard case .start(let input) = action else { return }
            let task = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !task.isEmpty else { return }
            draft = Draft(id: UUID(), owner: owner, started: now, task: task,
                          phase: .running(deadline: now + duration))
            return
        }
        guard current.owner == owner else { return }
        // Expiry wins if a menu action arrives before the first tick after wake.
        if ticking && remaining(at: now) == 0 {
            draft?.phase = .finished
            return
        }
        switch (current.phase, action) {
        case (.running, .pause):
            let left = remaining(at: now)
            draft?.phase = .paused(remaining: left)
        case (.paused(let left), .resume):
            draft?.phase = .running(deadline: now + left)
        case (.finished, .edit(let task, let notes)):
            draft?.task = task
            draft?.notes = notes
        case (.running, .cancel), (.paused, .cancel), (.finished, .discard):
            draft = nil
        default: break
        }
    }
}

package struct Countdown {
    package let time: String
    package let label: String

    package init(_ interval: TimeInterval) {
        let seconds = Int(max(0, interval))
        time = String(format: "%02d:%02d", seconds / 60, seconds % 60)
        label = String(seconds >= 60 ? (seconds + 59) / 60 : seconds)
    }
}

extension FocusTimer {
    package mutating func takeNotice(allowed: Bool, front: Bool) -> UUID? {
        guard draft?.phase == .finished, draft?.noticeHandled != true else { return nil }
        draft?.noticeHandled = true
        return allowed && !front ? draft?.id : nil
    }

    package func routes(_ id: UUID) -> Bool {
        draft?.phase == .finished && draft?.id == id
    }
}
