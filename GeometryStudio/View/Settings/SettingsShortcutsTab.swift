// Shortcuts settings pane: one-key tool shortcuts and script shortcut pickers.

import SwiftUI

struct SettingsShortcutsTab: View {
    @Binding var scriptingEnabled: Bool
    @ObservedObject var scriptRecorder: ScriptKeyRecorder
    @ObservedObject var toolRecorder: ToolKeyRecorder

    var body: some View {
        Form {
            Section {
                ForEach(SketchTool.allCases) { tool in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(tool.title) {
                            HStack(spacing: 6) {
                                Button {
                                    toolRecorder.toggleRecording(tool)
                                } label: {
                                    Text(verbatim: toolRecorder.recordingTool == tool
                                         ? "…"
                                         : toolRecorder.bindings[tool]?.display ?? "")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .accessibilityLabel(Text(verbatim: tool.title))
                                if toolRecorder.bindings[tool] != tool.defaultKeyChord {
                                    Button {
                                        toolRecorder.reset(tool)
                                    } label: {
                                        Image(systemName: "arrow.counterclockwise")
                                    }
                                    .buttonStyle(.borderless)
                                    .controlSize(.small)
                                    .help("Reset this shortcut")
                                }
                            }
                        }
                        if duplicateToolTools(tool).count > 1 {
                            Text("Duplicate shortcut: \(duplicateToolTools(tool).map(\.title).joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Button("Reset Shortcuts") {
                    toolRecorder.reset()
                }
            } header: {
                Text("Tool Shortcuts")
            }

            if scriptingEnabled {
                Section {
                    ForEach(ScriptKeyAction.allCases) { action in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(action.title) {
                                Picker(action.title, selection: scriptChoiceBinding(for: action)) {
                                ForEach(ScriptKeyAction.defaultChoices, id: \.self) { chord in
                                    Text(verbatim: chord.display).tag(chord)
                                }
                            }
                                .labelsHidden()
                                .pickerStyle(.menu)
                            }
                            if scriptBindingsDuplicated(action) {
                                Text("Duplicate shortcut")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    Button("Reset Shortcuts") {
                        scriptRecorder.reset()
                    }
                } header: {
                    Text("Script Shortcuts")
                } footer: {
                    Text("One default key per script action. Changes apply to Script View immediately.")
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    /// All tools sharing the same chord with `tool`.
    private func duplicateToolTools(_ tool: SketchTool) -> [SketchTool] {
        guard let chord = toolRecorder.bindings[tool] else {
            return []
        }
        return SketchTool.allCases.filter { toolRecorder.bindings[$0] == chord }
    }

    /// True when another script action uses the same chord.
    private func scriptBindingsDuplicated(_ action: ScriptKeyAction) -> Bool {
        guard let chord = scriptRecorder.bindings[action]?.first else {
            return false
        }
        return ScriptKeyAction.allCases.contains { other in
            other != action && scriptRecorder.bindings[other]?.first == chord
        }
    }

    /// Reads the current single key for an action and writes the chosen default key.
    private func scriptChoiceBinding(for action: ScriptKeyAction) -> Binding<KeyChord> {
        Binding(
            get: { scriptRecorder.bindings[action]?.first ?? action.defaultChoice },
            set: { scriptRecorder.setKey($0, for: action) }
        )
    }
}

#Preview("Shortcuts settings") {
    @Previewable @State var scriptingEnabled = true
    @Previewable @State var scriptRecorder = ScriptKeyRecorder()
    @Previewable @State var toolRecorder = ToolKeyRecorder()

    SettingsShortcutsTab(scriptingEnabled: $scriptingEnabled,
                         scriptRecorder: scriptRecorder,
                         toolRecorder: toolRecorder)
        .frame(width: 500, height: 640)
}
