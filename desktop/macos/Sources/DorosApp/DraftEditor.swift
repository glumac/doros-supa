import SwiftUI
import UniformTypeIdentifiers
import DorosCore
import DorosServices

@MainActor
final class DraftEditor: ObservableObject {
    @Published private(set) var draft: Draft
    @Published var thumbnail: NSImage?
    @Published var busy = false
    @Published var message = ""
    var locked: Bool { busy || draft.progress?.attempted == true }
    let account: String
    private let storage: DorosServices.AppStorage
    private let posts: any Posting
    private let submission = Submission()
    private let changed: (Draft?) -> Void
    private let active: () -> Bool
    var accountChanged: (() -> Void)?

    init(draft: Draft, account: String, storage: DorosServices.AppStorage, posts: any Posting,
         active: @escaping () -> Bool, changed: @escaping (Draft?) -> Void) {
        self.draft = draft
        self.account = account
        self.storage = storage
        self.posts = posts
        self.active = active
        self.changed = changed
    }

    func edit(task: String, notes: String) {
        guard !locked else { return }
        var next = draft
        next.task = task
        next.notes = notes
        do { try save(next) }
        catch { message = "Could not save the edit. Check disk space." }
    }

    private func save(_ next: Draft) throws {
        try storage.save(next, owner: next.owner)
        draft = next
        changed(next)
    }

    func preview() async {
        guard let image = draft.attachment else { return }
        let url = storage.photoURL(image, draft.owner)
        let result = await Task.detached { try? Photos.preview(Data(contentsOf: url)) }.value
        guard draft.attachment == image else { return }
        if let result { thumbnail = NSImage(cgImage: result, size: .zero) }
        else { message = "Photo unavailable. Replace or remove it." }
    }

    func prepare(_ input: PhotoInput?) async {
        guard !locked else { return }
        busy = true
        message = ""
        defer { busy = false }
        do {
            let photo = try await Task.detached(priority: .userInitiated) {
                try input.map { try Photos.prepare($0) }
            }.value
            guard active() else { return }
            draft = try storage.replace(draft, photo: photo)
            changed(draft)
            thumbnail = nil
            await preview()
        } catch PhotoError.unsupported {
            message = "Choose PNG, JPEG, GIF, WebP, HEIC or HEIF."
        } catch PhotoError.tooLarge {
            message = "Could not reduce this photo to 5 MiB. Try a cropped copy."
        } catch {
            message = "Could not read or save this image. Check the file and disk space."
        }
    }

    func finish() {
        do {
            try storage.clear(draft)
            changed(nil)
        } catch { message = "Could not clear the saved draft. Check disk space." }
    }

    func share() async {
        guard !busy, active() else { return }
        busy = true
        defer { busy = false }
        do {
            try await submission.send(draft, api: posts, save: save)
            finish()
        } catch PostError.idRejected {
            message = "Server rejected the draft ID. Report this before retrying with a server ID."
        } catch PostError.conflict {
            message = "Could not verify a unique matching post. Check your feed before retrying."
        } catch PostError.account {
            message = "Check your account in the menu and sign in again. Your draft is saved."
            accountChanged?()
        } catch {
            message = "Share not confirmed. Check your connection and retry. Your draft is saved."
        }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            Task { await prepare(.file(url)) }
        }
    }

    func paste(_ board: NSPasteboard) -> Bool {
        let types = board.types ?? []
        let type = PhotoSource.pick(file: types.contains(.fileURL), text: types.contains(.string),
                                    png: types.contains(.png), tiff: types.contains(.tiff))
        guard let type, !locked else { return false }
        let input: PhotoInput?
        switch type {
        case .file: input = board.string(forType: .fileURL).flatMap(URL.init(string:)).map(PhotoInput.file)
        case .png: input = board.data(forType: .png).map(PhotoInput.bytes)
        case .tiff: input = board.data(forType: .tiff).map(PhotoInput.bitmap)
        }
        guard let input else { return false }
        Task { await prepare(input) }
        return true
    }
}

final class DraftWindow: NSWindow {
    weak var editor: DraftEditor?
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "v", editor?.paste(.general) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

struct LogForm: View {
    @ObservedObject var editor: DraftEditor
    @State private var confirmDiscard = false

    var body: some View {
        let draft = editor.draft
        VStack(alignment: .leading, spacing: 12) {
            Label("Doro complete", systemImage: "checkmark.circle.fill").font(.title2.bold())
            Text("Started \(draft.started.formatted())").foregroundStyle(.secondary)
            Group {
                TextField("Task", text: Binding(get: { editor.draft.task },
                    set: { editor.edit(task: $0, notes: editor.draft.notes) })).textFieldStyle(.roundedBorder)
                Text("Notes (public)").font(.headline)
                TextEditor(text: Binding(get: { editor.draft.notes },
                    set: { editor.edit(task: editor.draft.task, notes: $0) })).frame(height: 84)
                HStack {
                    if let image = editor.thumbnail {
                        Image(nsImage: image).resizable().scaledToFit().frame(width: 96, height: 72)
                    }
                    if draft.attachment == nil {
                        Button("Add Photo…") { editor.choose() }
                        Text("or drop here or paste with ⌘V").foregroundStyle(.secondary)
                    } else {
                        Button("Replace…") { editor.choose() }
                        Button("Remove") { Task { await editor.prepare(nil) } }
                    }
                }.frame(maxWidth: .infinity, minHeight: 76)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }.disabled(editor.locked)
            if draft.attachment?.still == true { Text("Animation converted to a still photo.") }
            Text(editor.account).font(.callout).foregroundStyle(.secondary)
            if !editor.message.isEmpty { Text(editor.message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button("Discard", role: .destructive) { confirmDiscard = true }
                    .confirmationDialog("Discard this doro and its photo?", isPresented: $confirmDiscard) {
                        Button("Discard", role: .destructive) { editor.finish() }
                    }
                Spacer()
                if editor.busy { ProgressView().controlSize(.small) }
                Button(draft.progress == nil ? "Share" : "Retry") { Task { await editor.share() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.disabled(editor.busy)
        }
        .padding(24).frame(width: 456)
        .task { await editor.preview() }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard !editor.locked, let item = providers.first else { return false }
            _ = item.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { @Sendable [editor] data, _ in
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL else { return }
                Task { @MainActor in await editor.prepare(.file(url)) }
            }
            return true
        }
    }
}
