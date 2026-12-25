// Connects a document to its model and focused values.

import AppKit
import SwiftUI

struct DocumentWorkspace: View {
    var document: SketchFileDocument
    @State private var model: SketchModel
    @SceneStorage("inspectorVisible") private var storedInspectorVisible = true
    @Environment(\.undoManager) private var windowUndoManager
    @Environment(\.documentConfiguration) private var configuration
    @Environment(\.openDocument) private var openDocument
    @Environment(\.dismiss) private var dismiss
    /// A checkpoint awaiting the user's decision.
    @State private var pendingRecovery: RecoveryCheckpoint?
    /// This untitled window's own recovery identity; SceneStorage restores it
    /// after a relaunch so the window finds its checkpoint and no other
    /// window's.
    @State private var untitledID = UUID()
    @SceneStorage("untitledCheckpointID") private var storedUntitledID = ""

    /// Creates the workspace for one document, building the model once from
    /// `document.sketch` and keeping it in `@State` for the window's lifetime.
    init(document: SketchFileDocument) {
        self.document = document
        _model = State(initialValue: SketchModel(document: document.sketch))
    }

    var body: some View {
        ContentView(model: model, scriptDraftKey: identity.key)
            .frame(minWidth: 900, minHeight: 620)
            .focusedSceneValue(\.sketchModel, model)
            .onAppear {
                // The window's undo manager is the only undo stack; Edit > Undo
                // and the document's edited state both read it.
                model.undoManager = windowUndoManager
                // Scene storage carries the panel state across launches.
                model.inspectorVisible = storedInspectorVisible
            }
            .onChange(of: model.inspectorVisible) { _, visible in
                storedInspectorVisible = visible
            }
            .onChange(of: model.document) { _, newValue in
                if document.sketch != newValue {
                    document.sketch = newValue
                }
            }
            .onChange(of: document.sketch) { _, newValue in
                if model.document != newValue {
                    model.adopt(newValue)
                }
            }
            .task {
                restoreUntitledIdentityIfNeeded()
                await prepareWorkspace()
            }
            .onChange(of: configuration?.fileURL) { _, url in
                // A Save As gives the window a new path; remember it so the next
                // launch reopens the file the sketch now lives in.
                if let url {
                    AppPreferences.recordLastDocument(path: url.path)
                }
            }
            .task(id: model.document) {
                await checkpointAfterEdits()
            }
            .alert(
                "Recovered Damaged Sketch",
                isPresented: recoveryNotePresented,
                presenting: document.recoveryNote
            ) { _ in
                Button("OK", role: .cancel) {
                    document.recoveryNote = nil
                }
            } message: { note in
                Text(verbatim: note)
            }
            .alert(
                "Imported Sketch",
                isPresented: importNotePresented,
                presenting: document.importNote
            ) { _ in
                Button("OK", role: .cancel) {
                    document.importNote = nil
                }
            } message: { note in
                Text(verbatim: note)
            }
            .alert(
                "Sketch Checked",
                isPresented: repairNotePresented,
                presenting: document.repairNote
            ) { _ in
                Button("OK", role: .cancel) {
                    document.repairNote = nil
                }
            } message: { note in
                Text(verbatim: note)
            }
    }

    /// The checkpoint identity for this window: its file, or this window's own
    /// untitled id while it has never been saved.
    @MainActor
    private var identity: DocumentIdentity {
        DocumentIdentity(fileURL: configuration?.fileURL, untitledID: untitledID)
    }

    /// Adopts the untitled identity remembered across launches, or records the
    /// fresh one so the next launch can find this window's checkpoint.
    @MainActor
    private func restoreUntitledIdentityIfNeeded() {
        if let stored = UUID(uuidString: storedUntitledID) {
            untitledID = stored
        } else {
            storedUntitledID = untitledID.uuidString
        }
    }

    /// Remembers this file for the next launch, offers a recovery checkpoint
    /// when one is newer than the file on disk, and otherwise reopens the last
    /// sketch when this is the launch's first window.
    @MainActor
    private func prepareWorkspace() async {
        // Remember the file so the next launch can reopen it; an untitled
        // window keeps the previous record rather than clearing it.
        if let url = configuration?.fileURL {
            AppPreferences.recordLastDocument(path: url.path)
        }
        let checkpoint = RecoveryStore.load(for: identity)
        if let checkpoint,
           RecoveryStore.shouldOffer(checkpoint,
                                     fileModified: fileModifiedDate(),
                                     current: model.document) {
            pendingRecovery = checkpoint
            let response = await presentRecoveryPrompt(for: checkpoint)
            if response == .alertSecondButtonReturn {
                model.adopt(checkpoint.sketch)
                RecoveryStore.discard(for: identity)
            } else if response == .alertFirstButtonReturn {
                RecoveryStore.discard(for: identity)
            }
            pendingRecovery = nil
            return
        }
        await reopenLastDocumentIfAppropriate()
    }

    /// Presents the recovery checkpoint as a native sheet alert with only
    /// Recover and Discard, so the system does not append an implicit Cancel.
    @MainActor
    private func presentRecoveryPrompt(for checkpoint: RecoveryCheckpoint)
        async -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Recover Unsaved Changes?")
        alert.informativeText = String(
            format: String(localized: "Geometry Studio closed before saving “%@” at %@."),
            checkpoint.title,
            checkpoint.savedAt.formatted(date: .abbreviated, time: .shortened)
        )
        // NSAlert lays buttons out right to left, so Discard is added first to
        // read "Recover, Discard"; Recover takes Return as the default button.
        let discard = alert.addButton(withTitle: String(localized: "Discard"))
        discard.hasDestructiveAction = true
        discard.keyEquivalent = ""
        let recover = alert.addButton(withTitle: String(localized: "Recover"))
        recover.keyEquivalent = "\r"
        guard let window = NSApp.keyWindow
            ?? NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) }) else {
            return alert.runModal()
        }
        return await withCheckedContinuation { continuation in
            alert.beginSheetModal(for: window) { response in
                continuation.resume(returning: response)
            }
        }
    }

    /// Writes a recovery checkpoint five seconds after the last edit, so a crash
    /// loses at most that much. Each edit cancels the previous timer; the open
    /// prompt and an empty untitled sketch suppress writing.
    @MainActor
    private func checkpointAfterEdits() async {
        guard pendingRecovery == nil else {
            return
        }
        // An empty untitled sketch has nothing worth recovering.
        guard !model.document.objects.isEmpty || configuration?.fileURL != nil else {
            return
        }
        do {
            try await Task.sleep(for: .seconds(5))
        } catch {
            // Cancelled by a newer edit, which starts a fresh timer.
            return
        }
        guard !Task.isCancelled else {
            return
        }
        let checkpoint = RecoveryCheckpoint(savedAt: Date(),
                                            title: model.document.title,
                                            sketch: model.documentWithViewport)
        do {
            try RecoveryStore.save(checkpoint, for: identity)
        } catch {
            // A failed checkpoint must not interrupt editing; the next edit retries.
        }
    }

    /// Reopens the last file-backed sketch when this is the launch's first window
    /// and nothing was restored. A second titled window means the session already
    /// reopened something, so the launch is left alone.
    @MainActor
    private func reopenLastDocumentIfAppropriate() async {
        guard LaunchReopen.consume() else {
            return
        }
        guard configuration?.fileURL == nil,
              model.document.objects.isEmpty,
              model.document.customTools.isEmpty,
              let path = AppPreferences.lastDocumentPath(),
              FileManager.default.fileExists(atPath: path) else {
            return
        }
        // Let window restoration finish before counting windows.
        try? await Task.sleep(for: .seconds(1))  // A cancelled wait just skips the reopen.
        let titled = NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
        guard titled.count <= 1 else {
            return
        }
        do {
            try await openDocument(at: URL(filePath: path))
        } catch {
            // Leave the blank sketch open; the file may have moved or the system
            // may have refused it, and File > Open still works.
            return
        }
        // The reopened document has its own window, so this placeholder closes.
        dismiss()
    }

    /// The file's modification date, or nil for an untitled window.
    @MainActor
    private func fileModifiedDate() -> Date? {
        guard let url = configuration?.fileURL else {
            return nil
        }
        return try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    private var recoveryNotePresented: Binding<Bool> {
        Binding(
            get: {
                document.recoveryNote != nil
            },
            set: { value in
                if !value {
                    document.recoveryNote = nil
                }
            }
        )
    }

    private var importNotePresented: Binding<Bool> {
        Binding(
            get: {
                document.importNote != nil
            },
            set: { value in
                if !value {
                    document.importNote = nil
                }
            }
        )
    }

    private var repairNotePresented: Binding<Bool> {
        Binding(
            get: {
                document.repairNote != nil
            },
            set: { value in
                if !value {
                    document.repairNote = nil
                }
            }
        )
    }
}

/// A one-shot flag for the launch's first workspace, so reopening the last
/// sketch happens at most once even as windows come and go.
@MainActor
private enum LaunchReopen {
    private static var consumed = false

    /// Returns true for the first caller only, then stays false.
    static func consume() -> Bool {
        defer {
            consumed = true
        }
        return !consumed
    }
}

#Preview("Document") {
    DocumentWorkspace(document: SketchFileDocument(sketch: SketchModel.sample().document))
        .frame(width: 1100, height: 760)
}
