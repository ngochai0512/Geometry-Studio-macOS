// Key selection state for user-customizable script shortcuts.

import Foundation
import Combine

/// Holds the one-key script shortcut table shown in the Shortcuts settings pane.
@MainActor
final class ScriptKeyRecorder: ObservableObject {
    @Published var bindings: [ScriptKeyAction: [KeyChord]] = AppPreferences.scriptKeyBindings()

    /// Assigns one key to an action and broadcasts the change.
    func setKey(_ chord: KeyChord, for action: ScriptKeyAction) {
        var updated = bindings
        updated[action] = [chord]
        commit(updated)
    }

    /// Restores the built-in single-key shortcut table.
    func reset() {
        commit(ScriptKeyAction.defaultBindings)
    }

    /// Saves and broadcasts a changed shortcut table.
    private func commit(_ updated: [ScriptKeyAction: [KeyChord]]) {
        bindings = updated
        AppPreferences.saveScriptKeyBindings(updated)
        NotificationCenter.default.post(name: .scriptKeyBindingsChanged, object: nil)
    }
}
