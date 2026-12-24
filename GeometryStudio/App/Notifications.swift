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
    static let openTips = Notification.Name("openTips")
    static let openTextAnnotation = Notification.Name("openTextAnnotation")
    static let openScript = Notification.Name("openScript")
    static let exportFinished = Notification.Name("exportFinished")
    static let openCustomTools = Notification.Name("openCustomTools")
    static let scriptKeyBindingsChanged = Notification.Name("scriptKeyBindingsChanged")
}
