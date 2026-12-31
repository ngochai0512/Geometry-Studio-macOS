// Script shortcut chords, remappable actions and their stored preference codec.

import AppKit
import Foundation

/// One key combination in a user-customizable script shortcut.
struct KeyChord: Codable, Equatable, Hashable, Sendable {
    let keyCode: UInt16
    /// Raw value of the command, option, control and shift flags only.
    let modifiers: UInt
    /// Readable key name captured when the binding was assigned.
    let label: String

    /// Creates a chord from a key code, filtered modifiers and display name.
    init(keyCode: UInt16, modifiers: UInt, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    /// Captures a single key event with no modifiers, for tool shortcuts.
    init?(singleKey event: NSEvent) {
        guard event.type == .keyDown else {
            return nil
        }
        keyCode = event.keyCode
        modifiers = 0
        label = Self.label(for: event)
    }

    /// Captures the key and modifiers of an AppKit key event.
    init?(event: NSEvent) {
        guard event.type == .keyDown else {
            return nil
        }
        keyCode = event.keyCode
        modifiers = Self.meaningfulModifiers(event.modifierFlags).rawValue
        label = Self.label(for: event)
    }

    /// Reports whether a key event matches this chord.
    func matches(_ event: NSEvent) -> Bool {
        event.keyCode == keyCode
            && Self.meaningfulModifiers(event.modifierFlags).rawValue == modifiers
    }

    /// Only command, option, control and shift participate in matching.
    static func meaningfulModifiers(_ flags: NSEvent.ModifierFlags) -> NSEvent.ModifierFlags {
        flags.intersection([.command, .option, .control, .shift])
    }

    /// Readable shortcut text, with modifiers before the key name.
    var display: String {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        var text = ""
        if flags.contains(.control) {
            text += "⌃"
        }
        if flags.contains(.option) {
            text += "⌥"
        }
        if flags.contains(.shift) {
            text += "⇧"
        }
        if flags.contains(.command) {
            text += "⌘"
        }
        return text + label
    }

    /// Returns a readable key name for a captured key event.
    private static func label(for event: NSEvent) -> String {
        switch event.keyCode {
        case 36:
            return "↩"
        case 48:
            return "⇥"
        case 49:
            return "Space"
        case 51:
            return "⌫"
        case 53:
            return "⎋"
        case 76:
            return "⌤"
        case 96:
            return "F5"
        case 97:
            return "F6"
        case 98:
            return "F7"
        case 99:
            return "F3"
        case 100:
            return "F8"
        case 101:
            return "F9"
        case 103:
            return "F11"
        case 109:
            return "F10"
        case 111:
            return "F12"
        case 115:
            return "↖"
        case 116:
            return "⇞"
        case 117:
            return "⌦"
        case 118:
            return "F4"
        case 119:
            return "↘"
        case 120:
            return "F2"
        case 121:
            return "⇟"
        case 122:
            return "F1"
        case 123:
            return "←"
        case 124:
            return "→"
        case 125:
            return "↓"
        case 126:
            return "↑"
        default:
            let characters = event.charactersIgnoringModifiers ?? ""
            return characters.isEmpty ? "Key \(event.keyCode)" : characters.uppercased()
        }
    }
}

/// Completion and snippet actions whose keys the user can remap.
enum ScriptKeyAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case triggerSuggestions
    case acceptList
    case acceptGhost
    case nextPlaceholder
    case previousPlaceholder
    case dismiss

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .triggerSuggestions:
            return String(localized: "Show suggestions")
        case .acceptList:
            return String(localized: "Accept in list")
        case .acceptGhost:
            return String(localized: "Accept ghost")
        case .nextPlaceholder:
            return String(localized: "Next placeholder")
        case .previousPlaceholder:
            return String(localized: "Previous placeholder")
        case .dismiss:
            return String(localized: "Dismiss or finish snippet")
        }
    }

    /// The built-in key for each action. One key is assigned per action.
    static let defaultBindings: [ScriptKeyAction: [KeyChord]] = {
        Dictionary(uniqueKeysWithValues: allCases.map { action in
            (action, [action.defaultChoice])
        })
    }()

    /// Every built-in key offered as a choice in the Script shortcut pickers.
    static let defaultChoices: [KeyChord] = {
        let control = NSEvent.ModifierFlags.control.rawValue
        let shift = NSEvent.ModifierFlags.shift.rawValue
        return [
            KeyChord(keyCode: 49, modifiers: control, label: "Space"),
            KeyChord(keyCode: 96, modifiers: 0, label: "F5"),
            KeyChord(keyCode: 36, modifiers: 0, label: "↩"),
            KeyChord(keyCode: 48, modifiers: 0, label: "⇥"),
            KeyChord(keyCode: 124, modifiers: 0, label: "→"),
            KeyChord(keyCode: 48, modifiers: shift, label: "⇥"),
            KeyChord(keyCode: 53, modifiers: 0, label: "⎋")
        ]
    }()

    /// The default key shown first for this action.
    var defaultChoice: KeyChord {
        switch self {
        case .triggerSuggestions:
            return Self.defaultChoices[0]
        case .acceptList:
            return Self.defaultChoices[2]
        case .acceptGhost, .nextPlaceholder:
            return Self.defaultChoices[3]
        case .previousPlaceholder:
            return Self.defaultChoices[5]
        case .dismiss:
            return Self.defaultChoices[6]
        }
    }
}

extension AppPreferences {

    /// Reads the custom script shortcut table, merging stored actions over the
    /// built-in defaults so a missing or damaged blob keeps working keys.
    static func scriptKeyBindings(from defaults: UserDefaults = .standard) -> [ScriptKeyAction: [KeyChord]] {
        var result = ScriptKeyAction.defaultBindings
        guard let data = defaults.data(forKey: Keys.scriptKeyBindings),
              let stored = try? JSONDecoder().decode([String: [KeyChord]].self, from: data) else {
            return result
        }
        for (rawAction, chords) in stored {
            if let action = ScriptKeyAction(rawValue: rawAction), let first = chords.first {
                result[action] = [first]
            }
        }
        return result
    }

    /// Stores the custom script shortcut table.
    static func saveScriptKeyBindings(_ bindings: [ScriptKeyAction: [KeyChord]],
                                      to defaults: UserDefaults = .standard) {
        var raw: [String: [KeyChord]] = [:]
        for (action, chords) in bindings {
            raw[action.rawValue] = chords
        }
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.scriptKeyBindings)
        }
    }

}
