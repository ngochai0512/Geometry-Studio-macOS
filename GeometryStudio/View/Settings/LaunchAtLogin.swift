// Login item wrapper for the General settings pane.

import Foundation
import Observation
import ServiceManagement

/// Mirrors the main app's login item. The system owns the state, so the
/// toggle re-reads it instead of storing a duplicate preference.
@Observable
final class LaunchAtLogin {
    var isEnabled = false
    var needsApproval = false
    var errorMessage: String?

    /// Creates the wrapper and reads the login item's state, which the system owns.
    init() {
        refresh()
    }

    /// Re-reads the login item from the system: enabled ticks the toggle, a pending
    /// approval shows the notice, every other status reads as off.
    func refresh() {
        switch SMAppService.mainApp.status {
        case .enabled:
            isEnabled = true
            needsApproval = false
        case .requiresApproval:
            isEnabled = false
            needsApproval = true
        default:
            isEnabled = false
            needsApproval = false
        }
    }

    /// Registers or unregisters the app as a login item, then re-reads the system's
    /// state. Enabling is skipped while approval is pending, and a thrown error
    /// becomes a short product message.
    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        // Registering again while the system waits for approval would not
        // change the state; the notice below already says what to do.
        if enabled, SMAppService.mainApp.status == .requiresApproval {
            refresh()
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // The toggle keeps the system's real state; the message explains
            // why it sprang back without exposing technical error text.
            errorMessage = enabled
                ? String(localized: "Could not add Geometry Studio to your login items. Move the app to Applications and try again.")
                : String(localized: "Could not remove Geometry Studio from your login items.")
        }
        refresh()
    }
}
