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
                    LabeledContent(tool.title) {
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
                        LabeledContent(action.title) {
                            Picker(action.title, selection: scriptChoiceBinding(for: action)) {
                                ForEach(ScriptKeyAction.defaultChoices, id: \.self) { chord in
                                    Text(verbatim: chord.display).tag(chord)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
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
