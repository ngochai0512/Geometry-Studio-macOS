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
    /// Identifies this workspace in `OpenWorkspaces` for as long as its window
    /// or tab is open.
    @State private var workspaceToken = UUID()
    /// The window hosting this workspace, so Discard can clear its edited state.
    @State private var hostWindow: NSWindow?

    /// Creates the workspace for one document, building the model once from
    /// `document.sketch` and keeping it in `@State` for the window's lifetime.
    init(document: SketchFileDocument) {
        self.document = document
        let model = SketchModel(document: document.sketch)
        model.appearanceProvider = { AppPreferences.appearance() }
        _model = State(initialValue: model)
    }

    var body: some View {
        ContentView(model: model, scriptDraftKey: identity.key)
            .frame(minWidth: 1080, minHeight: 620)
            .focusedSceneValue(\.sketchModel, model)
            .background {
                HostingWindowReader { window in
                    hostWindow = window
                }
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onAppear {
                // The window's undo manager is the only undo stack; Edit > Undo
                // and the document's edited state both read it.
                model.undoManager = windowUndoManager
                // Scene storage carries the panel state across launches.
                model.inspectorVisible = storedInspectorVisible
                OpenWorkspaces.register(workspaceToken)
            }
            .onDisappear {
                OpenWorkspaces.unregister(workspaceToken)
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
    /// sketch, but only for the window that appeared as part of app launch.
    @MainActor
    private func prepareWorkspace() async {
        // Decide once, at the top, whether this window is the launch window. The
        // claim is spent even when a recovery prompt takes over, so a document
        // the user creates later with ⌘N can never reopen the old file or be
        // closed as if it were the placeholder.
        let isLaunchWindow = LaunchReopen.claimForLaunch()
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
                if configuration?.fileURL != nil {
                    discardRestoredFile()
                } else {
                    // Keep the recovered window but replace its contents with a
                    // clean blank sketch.
                    let blank = SketchModel.blankDocument(settings: AppPreferences.canvasSettings())
                    model.adopt(blank)
                    if document.sketch != blank {
                        document.sketch = blank
                    }
                }
                clearEditedStateAfterDiscard()
            }
            pendingRecovery = nil
            return
        }
        if isLaunchWindow {
            await reopenLastDocumentIfAppropriate()
        }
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

    /// Reloads a saved sketch from disk when Discard is chosen, throwing away any
    /// unsaved content the system restored for its window. Reloading is
    /// best-effort: an unreadable file leaves the window alone.
    @MainActor
    private func discardRestoredFile() {
        guard let url = configuration?.fileURL,
              let data = try? Data(contentsOf: url),
              let snapshot = try? SketchSnapshot.decode(from: data) else {
            return
        }
        model.adopt(snapshot.sketch)
        if document.sketch != snapshot.sketch {
            document.sketch = snapshot.sketch
        }
    }

    /// Clears the window's edited state after a discarded recovery. Writing the
    /// replacement document marks it edited, and removing the undo actions does
    /// not update SwiftUI's edited flag by itself, so clear it once the change
    /// has settled too.
    @MainActor
    private func clearEditedStateAfterDiscard() {
        if let windowUndoManager {
            MainActor.assumeIsolated {
                windowUndoManager.removeAllActions()
            }
        }
        let window = hostWindow
            ?? NSApp.keyWindow
            ?? NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) })
        window?.isDocumentEdited = false
        Task { @MainActor [weak window] in
            // Let SwiftUI finish observing the replacement, then keep the
            // edited flag off as its own updates settle.
            for delay in [50, 200, 500] {
                // Cancellation simply stops the remaining clears.
                try? await Task.sleep(for: .milliseconds(delay))
                window?.isDocumentEdited = false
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
        // Remember when this edit's quiet period began so a later file save can
        // suppress the duplicate checkpoint.
        let editStartedAt = Date()
        do {
            try await Task.sleep(for: .seconds(5))
        } catch {
            // Cancelled by a newer edit, which starts a fresh timer.
            return
        }
        guard !Task.isCancelled else {
            return
        }
        // Drop a checkpoint when the file already changed after the last edit,
        // because the system saved those edits to disk.
        if let modified = fileModifiedDate(), modified >= editStartedAt {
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

    /// Reopens the last file-backed sketch for the window that appeared at app
    /// launch (`prepareWorkspace` already claimed the launch reopen for it).
    /// The reopen is skipped when the placeholder is no longer the only open
    /// workspace, so a document the user created in the meantime — a new window
    /// or a new tab of the same window — is never replaced. The placeholder
    /// window closes only after the reopened document exists.
    @MainActor
    private func reopenLastDocumentIfAppropriate() async {
        guard configuration?.fileURL == nil,
              model.document.objects.isEmpty,
              model.document.customTools.isEmpty else {
            return
        }
        guard let path = AppPreferences.lastDocumentPath(),
              !AppPreferences.isInTrash(path),
              FileManager.default.fileExists(atPath: path) else {
            // A record for a deleted or trashed sketch must not be retried on
            // every launch: a file in the Trash still exists at its old path.
            AppPreferences.recordLastDocument(path: nil)
            return
        }
        // Let window restoration finish before checking for other documents.
        try? await Task.sleep(for: .seconds(1))  // A cancelled wait just skips the reopen.
        guard !Task.isCancelled else {
            return
        }
        guard OpenWorkspaces.count <= 1 else {
            return
        }
        do {
            try await openDocument(at: URL(filePath: path))
        } catch {
            // Leave the blank sketch open; the file may have moved or the system
            // may have refused it, and File > Open still works.
            return
        }
        // The reopened document has its own window or tab, so this placeholder
        // goes; it is still the only workspace that existed at launch.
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

/// Decides whether a workspace may reopen the last sketch as the app-launch
/// placeholder. The app delegate stamps the launch time; only one workspace,
/// appearing within `launchWindow` of that stamp, can claim the reopen, so a
/// document the user creates later with ⌘N or File > New is never mistaken for
/// the placeholder.
@MainActor
enum LaunchReopen {
    /// How long after the process starts a workspace still counts as the one
    /// macOS created for the launch.
    private static let launchWindow: TimeInterval = 2
    private static var launchedAt: Date?
    private static var claimed = false

    /// Records the start of launch; called once from the app delegate. `at`
    /// defaults to the current time and can be fixed in tests.
    static func beginLaunch(at date: Date = Date()) {
        launchedAt = date
        claimed = false
    }

    /// Claims the launch reopen for the workspace that appeared at launch.
    /// Returns true at most once per launch and only within `launchWindow` of
    /// the launch stamp; when no launch was stamped it is always false. `now`
    /// defaults to the current time and can be fixed in tests.
    static func claimForLaunch(now: Date = Date()) -> Bool {
        guard !claimed, let launchedAt else {
            return false
        }
        claimed = true
        return now.timeIntervalSince(launchedAt) < launchWindow
    }

    /// Clears the launch state so tests start from "no launch recorded".
    static func reset() {
        launchedAt = nil
        claimed = false
    }
}

/// The document workspaces currently on screen, one token per window or tab.
/// The launch reopen checks this rather than counting NSWindows, so a new
/// document opened as a tab of the same window still counts as the user's own.
@MainActor
enum OpenWorkspaces {
    private static var tokens: Set<UUID> = []

    /// Registers one workspace for as long as its window or tab is open.
    static func register(_ token: UUID) {
        tokens.insert(token)
    }

    /// Removes a workspace when its window or tab closes.
    static func unregister(_ token: UUID) {
        tokens.remove(token)
    }

    /// The number of open workspaces, including the launch placeholder.
    static var count: Int {
        tokens.count
    }
}

#Preview("Document") {
    DocumentWorkspace(document: SketchFileDocument(sketch: SketchModel.sample().document))
        .frame(width: 1100, height: 760)
}
