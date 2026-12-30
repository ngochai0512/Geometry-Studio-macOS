// The standalone Script View window controller.

import AppKit
import SwiftUI

/// Owns the standalone Script View window for one sketch. The window uses the
/// standard macOS title bar with close, minimize and zoom buttons, tears its
/// editor down when closed, and restores the in-memory draft when reopened.
@MainActor
final class ScriptWindowController: NSObject, NSWindowDelegate {
    private let model: SketchModel
    private let draftKey: String?
    private var window: NSWindow?
    private var draft: String?
    /// The draft last written to UserDefaults, so closing an unchanged editor
    /// does not write the same text again.
    private var savedDraft: String?
    private var hasContent = false
    /// Debounces draft persistence while the user types instead of writing to
    /// UserDefaults on every keystroke.
    private var draftSaveTask: Task<Void, Never>?

    /// Creates a controller for one sketch model and optional document
    /// identity used to restore the saved draft across launches.
    init(model: SketchModel, draftKey: String? = nil) {
        self.model = model
        self.draftKey = draftKey
        if let draftKey {
            draft = AppPreferences.scriptDraft(for: draftKey)
            savedDraft = draft
        }
        super.init()
    }

    /// Shows the window, focusing an open one or restoring a closed draft.
    func show() {
        let window = self.window ?? makeWindow()
        if window.isVisible || window.isMiniaturized {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
            return
        }
        if !hasContent {
            let binding = Binding<String>(
                get: { [weak self] in self?.draft ?? "" },
                set: { [weak self] in
                    self?.draft = $0
                    self?.scheduleDraftSave()
                }
            )
            let content = ScriptSheet(
                model: model,
                text: binding,
                startsLoaded: draft != nil
            ) { [weak self] in
                self?.window?.close()
            }
            window.contentView = NSHostingView(rootView: content)
            hasContent = true
        }
        window.makeKeyAndOrderFront(nil)
    }

    /// Closes the window if it exists.
    func close() {
        window?.close()
    }

    /// Releases the hosting view and editor resources when the window closes,
    /// flushing any debounced draft first so reopening restores the latest text.
    func windowWillClose(_ notification: Notification) {
        flushDraft()
        window?.contentView = nil
        hasContent = false
    }

    /// Schedules a draft write after a short pause so keystrokes coalesce into
    /// one UserDefaults write; a newer edit cancels the previous wait.
    private func scheduleDraftSave() {
        draftSaveTask?.cancel()
        draftSaveTask = Task { @MainActor [weak self] in
            // A cancelled wait means a newer edit owns the next save.
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, !Task.isCancelled else {
                return
            }
            self.saveDraftNow()
        }
    }

    /// Writes the current draft immediately and clears any pending debounce.
    private func flushDraft() {
        draftSaveTask?.cancel()
        draftSaveTask = nil
        saveDraftNow()
    }

    /// Writes the draft when it differs from the last saved text.
    private func saveDraftNow() {
        guard let draftKey, let draft, draft != savedDraft else {
            return
        }
        AppPreferences.saveScriptDraft(draft, for: draftKey)
        savedDraft = draft
    }

    /// Builds the standard titled window the first time it is needed.
    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "Script View")
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 640, height: 520)
        window.tabbingMode = .disallowed
        window.delegate = self
        window.center()
        _ = window.setFrameAutosaveName("ScriptViewWindow")
        self.window = window
        return window
    }
}
