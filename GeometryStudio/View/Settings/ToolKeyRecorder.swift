// Key recorder for user-customizable single-key tool shortcuts.

import AppKit
import Combine
import Foundation

/// Captures the next single key event while recording a tool shortcut.
@MainActor
final class ToolKeyRecorder: ObservableObject {
    @Published var bindings: [SketchTool: KeyChord] = AppPreferences.toolKeyBindings()
    @Published var recordingTool: SketchTool?
    private var monitor: Any?
    /// The Settings window that owns this recorder; keys from other windows are
    /// passed through untouched.
    private weak var recordingWindow: NSWindow?

    /// Starts recording for a tool, or cancels when it is already recording.
    func toggleRecording(_ tool: SketchTool) {
        if recordingTool == tool {
            stop()
            return
        }
        recordingTool = tool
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
        recordingTool = nil
        recordingWindow = nil
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// Restores one tool's built-in shortcut without touching the others.
    func reset(_ tool: SketchTool) {
        var updated = bindings
        updated[tool] = tool.defaultKeyChord
        commit(updated)
    }

    /// Restores the built-in tool shortcut table.
    func reset() {
        commit(Dictionary(uniqueKeysWithValues: SketchTool.allCases.map {
            ($0, $0.defaultKeyChord)
        }))
    }

    /// Captures the current key event as a single key with no modifiers.
    private func capture(_ event: NSEvent) {
        guard let tool = recordingTool,
              let chord = KeyChord(singleKey: event) else {
            stop()
            return
        }
        var updated = bindings
        updated[tool] = chord
        commit(updated)
        stop()
    }

    /// Saves and broadcasts a changed shortcut table.
    private func commit(_ updated: [SketchTool: KeyChord]) {
        bindings = updated
        AppPreferences.saveToolKeyBindings(updated)
        NotificationCenter.default.post(name: .toolKeyBindingsChanged, object: nil)
    }
}
