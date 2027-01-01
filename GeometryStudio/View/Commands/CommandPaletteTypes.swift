// Command palette value types shared by the command tables.

import SwiftUI

/// A keyboard shortcut shown beside a command: the key and its modifiers.
struct CommandShortcut: Equatable {
    /// The character the shortcut is bound to, lowercase for letters.
    let key: Character
    /// The modifier keys held with `key`.
    let modifiers: EventModifiers

    /// The glyph string the palette and help show, e.g. "⇧⌘Z".
    var display: String {
        var text = ""
        if modifiers.contains(.control) {
            text += "⌃"
        }
        if modifiers.contains(.option) {
            text += "⌥"
        }
        if modifiers.contains(.shift) {
            text += "⇧"
        }
        if modifiers.contains(.command) {
            text += "⌘"
        }
        return text + String(key).uppercased()
    }
}

/// The palette groups, in the order they read in the command palette.
enum CommandCategory: String, CaseIterable, Identifiable {
    case edit
    case construct
    case measure
    case graph
    case view

    var id: String {
        rawValue
    }

    /// The localized heading shown as the group's title.
    var title: String {
        switch self {
        case .edit:
            return String(localized: "Edit")
        case .construct:
            return String(localized: "Construct")
        case .measure:
            return String(localized: "Measure")
        case .graph:
            return String(localized: "Graph")
        case .view:
            return String(localized: "View")
        }
    }
}

/// One command palette entry. `id` is the stable command id used for recents;
/// `title`, `category` and `shortcut` are already localized display text.
struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let category: String
    let symbol: String
    var shortcut: String = ""
    var isEnabled: Bool = true
    var action: () -> Void
}

/// The SF Symbol shown beside one measurement kind in the command palette.
extension MeasureKind {
    var symbol: String {
        switch self {
        case .distance, .length, .perimeter, .circumference:
            return "ruler"
        case .angle, .arcAngle, .polarDirection:
            return "angle"
        case .arcLength:
            return "circle.dotted"
        case .area:
            return "square.dashed"
        case .radius:
            return "circle"
        case .ratio:
            return "divide"
        case .coordinates, .abscissa, .ordinate, .polarDistance, .coordinateDistance:
            return "location"
        case .equation:
            return "function"
        case .slope:
            return "line.diagonal"
        }
    }
}
