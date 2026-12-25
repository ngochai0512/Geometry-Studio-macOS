// Key recorder for user-customizable script shortcuts.

import AppKit
import Combine
import Foundation

/// Captures the next key event while recording a script shortcut.
@MainActor
final class ScriptKeyRecorder: ObservableObject {
    @Published var bindings: [ScriptKeyAction: [ScriptKeyChord]] = AppPreferences.scriptKeyBindings()
    @Published var recordingAction: ScriptKeyAction?
    private var monitor: Any?
    /// The Settings window that owns this recorder; keys from other windows are
    /// passed through untouched.
    private weak var recordingWindow: NSWindow?

    /// Starts recording for an action, or cancels when it is already recording.
    func toggleRecording(_ action: ScriptKeyAction) {
        if recordingAction == action {
            stop()
            return
        }
        recordingAction = action
        recordingWindow = NSApp.keyWindow
        guard monitor == nil else {
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else {
                return event
            }
            // Ignore keys aimed at another window, such as a document being edited.
            guard event.window === self.recordingWindow else {
                return event
            }
            self.capture(event)
            return nil
        }
    }

    /// Stops recording and removes the key monitor.
    func stop() {
        recordingAction = nil
        recordingWindow = nil
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// Removes one key from an action and broadcasts the change.
    func remove(_ chord: ScriptKeyChord, from action: ScriptKeyAction) {
        var updated = bindings
        updated[action]?.removeAll { $0 == chord }
        commit(updated)
    }

    /// Restores the built-in shortcut table.
    func reset() {
        commit(ScriptKeyAction.defaultBindings)
    }

    /// Captures the current key event into the recording action.
    private func capture(_ event: NSEvent) {
        guard let action = recordingAction,
              let chord = ScriptKeyChord(event: event) else {
            stop()
            return
        }
        var updated = bindings
        var chords = updated[action] ?? []
        if !chords.contains(chord) {
            chords.append(chord)
        }
        updated[action] = chords
        commit(updated)
        stop()
    }

    /// Saves and broadcasts a changed shortcut table.
    private func commit(_ updated: [ScriptKeyAction: [ScriptKeyChord]]) {
        bindings = updated
        AppPreferences.saveScriptKeyBindings(updated)
        NotificationCenter.default.post(name: .scriptKeyBindingsChanged, object: nil)
    }
}
