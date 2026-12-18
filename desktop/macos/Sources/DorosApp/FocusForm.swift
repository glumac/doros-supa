import SwiftUI
import DorosCore

struct FocusForm: View {
    let draft: Draft?
    let account: String
    let edit: (String, String) -> Void
    let start: (String) -> Void
    let discard: () -> Void
    @State private var task = ""
    @State private var notes = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(draft == nil ? "Start a Doro" : "Doro complete", systemImage: draft == nil ? "timer" : "checkmark.circle.fill")
                .font(.title2.bold())
            if let draft {
                Text("Started \(draft.started.formatted())").foregroundStyle(.secondary)
                TextField("Task", text: $task).textFieldStyle(.roundedBorder)
                    .onChange(of: task) { edit($0, notes) }
                Text("Notes (public)").font(.headline)
                TextEditor(text: $notes).frame(height: 90)
                    .onChange(of: notes) { edit(task, $0) }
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
        .padding(24).frame(width: 440)
        .onAppear { task = draft?.task ?? ""; notes = draft?.notes ?? "" }
    }
}
