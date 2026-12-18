import SwiftUI
import DorosCore

struct FocusForm: View {
    let draft: Draft?
    let account: String
    let start: (String) -> Void
    let discard: () -> Void
    @State private var task = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(draft == nil ? "Start a Doro" : "Doro complete", systemImage: draft == nil ? "timer" : "checkmark.circle.fill")
                .font(.title2.bold())
            if let draft {
                Text(draft.task).font(.headline)
                Text(draft.started.formatted())
            } else {
                TextField("What will you focus on?", text: $task)
                    .textFieldStyle(.roundedBorder).focused($focused)
                    .onAppear { focused = true }
            }
            HStack {
                Text(account).foregroundStyle(.secondary)
                Spacer()
                if draft != nil {
                    Button("Discard", role: .destructive, action: discard)
                } else {
                    Button("Start") { start(task) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(24).frame(width: 400)
    }
}
