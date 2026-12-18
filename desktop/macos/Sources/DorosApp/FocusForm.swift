import SwiftUI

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
