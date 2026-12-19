import SwiftUI
import DorosCore

struct FocusForm: View {
    let account: String
    let start: (String) -> Void
    @State private var task = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Start a Doro", systemImage: "timer").font(.title2.bold())
            TextField("What will you focus on?", text: $task)
                .textFieldStyle(.roundedBorder).focused($focused)
                .onAppear { focused = true }
            HStack {
                Text(account).foregroundStyle(.secondary)
                Spacer()
                Button("Start") { start(task) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).frame(width: 440)
    }
}

struct SignInForm: View {
    let state: AccountSession.State
    let signIn: () -> Void
    let restore: () -> Void
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Doros Native", systemImage: "timer").font(.title.bold())
            if state == .deleted {
                Text("Restore your account in the browser, then check again.")
                HStack {
                    Button("Restore Account…", action: restore)
                    Button("Check Again", action: retry)
                }
            } else {
                Text(state == .failed || state == .offline
                     ? "Couldn’t connect to your account. Check your connection and try again."
                     : "After signing in, choose Start a Doro from the tomato in the menu bar or click Doros Native in the Dock.")
                Button("Sign in with Google…", action: signIn)
                    .controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 390).fixedSize(horizontal: false, vertical: true)
    }
}

struct TimerForm: View {
    let timer: FocusTimer
    let pauseOrResume: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(timer.draft?.task ?? "").font(.headline).lineLimit(3)
            Group {
                if timer.ticking {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(Countdown(timer.remaining(at: context.date)).time)
                    }
                } else {
                    Text(Countdown(timer.remaining(at: .now)).time)
                }
            }.font(.system(size: 44, weight: .medium, design: .rounded)).monospacedDigit()
            HStack {
                Button("Cancel Doro", role: .destructive, action: cancel)
                Spacer()
                Button(timer.ticking ? "Pause" : "Resume", action: pauseOrResume)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 350)
    }
}
