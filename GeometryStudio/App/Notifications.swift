// Notification names posted by menu commands and received by the workspace.

import Foundation

extension Notification.Name {
    static let openFunction = Notification.Name("openFunction")
    static let openCalculation = Notification.Name("openCalculation")
}

extension Notification.Name {
    static let openCircleRadius = Notification.Name("openCircleRadius")
    static let openProtocol = Notification.Name("openProtocol")
    static let openCommandPalette = Notification.Name("openCommandPalette")
    static let openUndoHistory = Notification.Name("openUndoHistory")
    static let openTextAnnotation = Notification.Name("openTextAnnotation")
    static let openScript = Notification.Name("openScript")
    static let exportFinished = Notification.Name("exportFinished")
    static let openCustomTools = Notification.Name("openCustomTools")
    static let scriptKeyBindingsChanged = Notification.Name("scriptKeyBindingsChanged")
    static let toolKeyBindingsChanged = Notification.Name("toolKeyBindingsChanged")
    /// Posted when the key document window changes, so Settings can follow it.
    static let openSettingsCanvas = Notification.Name("openSettingsCanvas")
    static let activeSketchChanged = Notification.Name("activeSketchChanged")
    /// Posted when the app could not open a fresh copy of itself after a
    /// language change, so Settings can tell the user to relaunch by hand.
    static let relaunchFailed = Notification.Name("relaunchFailed")
}
