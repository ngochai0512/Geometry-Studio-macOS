// Customizable tool shortcuts and their stored preference codec.

import AppKit
import Foundation

extension SketchTool {
    /// The built-in single-key shortcut for this tool.
    var defaultKeyChord: KeyChord {
        switch self {
        case .select:
            return KeyChord(keyCode: 9, modifiers: 0, label: "V")
        case .pan:
            return KeyChord(keyCode: 4, modifiers: 0, label: "H")
        case .point:
            return KeyChord(keyCode: 35, modifiers: 0, label: "P")
        case .segment:
            return KeyChord(keyCode: 1, modifiers: 0, label: "S")
        case .ray:
            return KeyChord(keyCode: 15, modifiers: 0, label: "R")
        case .line:
            return KeyChord(keyCode: 37, modifiers: 0, label: "L")
        case .circle:
            return KeyChord(keyCode: 8, modifiers: 0, label: "C")
        case .polygon:
            return KeyChord(keyCode: 5, modifiers: 0, label: "G")
        case .angle:
            return KeyChord(keyCode: 0, modifiers: 0, label: "A")
        case .text:
            return KeyChord(keyCode: 17, modifiers: 0, label: "T")
        }
    }
}

extension AppPreferences {
    /// Reads the single-key tool shortcut table, merging stored tools over the
    /// built-in defaults so a missing or damaged blob keeps working keys.
    static func toolKeyBindings(from defaults: UserDefaults = .standard) -> [SketchTool: KeyChord] {
        var result = Dictionary(uniqueKeysWithValues: SketchTool.allCases.map {
            ($0, $0.defaultKeyChord)
        })
        if let data = defaults.data(forKey: Keys.toolKeyBindings) {
            if let stored = try? JSONDecoder().decode([String: KeyChord].self, from: data) {
                for (rawTool, chord) in stored {
                    if let tool = SketchTool(rawValue: rawTool) {
                        result[tool] = chord
                    }
                }
            } else if let legacy = try? JSONDecoder().decode([String: [KeyChord]].self, from: data) {
                for (rawTool, chords) in legacy {
                    if let tool = SketchTool(rawValue: rawTool), let chord = chords.first {
                        result[tool] = chord
                    }
                }
            }
        }
        return result
    }

    /// Stores the customized single-key tool shortcut table.
    static func saveToolKeyBindings(_ bindings: [SketchTool: KeyChord],
                                    to defaults: UserDefaults = .standard) {
        var raw: [String: KeyChord] = [:]
        for (tool, chord) in bindings {
            raw[tool.rawValue] = chord
        }
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.toolKeyBindings)
        }
    }

    /// Returns the display text for a tool's shortcut.
    static func toolShortcutLabel(for tool: SketchTool,
                                  from defaults: UserDefaults = .standard) -> String {
        toolKeyBindings(from: defaults)[tool]?.display ?? ""
    }
}
