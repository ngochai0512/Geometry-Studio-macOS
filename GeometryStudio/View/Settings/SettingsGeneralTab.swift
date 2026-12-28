// General settings pane: language, startup, labels, scripting, shortcuts, rendering, feedback and files.

import SwiftUI

struct SettingsGeneralTab: View {
    @Binding var language: AppLanguage
    let launchAtLogin: LaunchAtLogin
    @Binding var settings: CanvasSettings
    @Binding var scriptingEnabled: Bool
    @Binding var suggestionsEnabled: Bool
    @Binding var suggestionStyle: ScriptSuggestionStyle
    @ObservedObject var keyRecorder: ScriptKeyRecorder
    @Binding var hapticsEnabled: Bool
    @Binding var defaultFormat: DefaultDocumentFormat

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $language) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(verbatim: option.title).tag(option)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("Language")
            } footer: {
                Text("Takes effect after relaunch. System follows the Mac's language and falls back to English.")
            }

            Section {
                Toggle("Start at login", isOn: launchAtLoginBinding)

                if launchAtLogin.needsApproval {
                    Text("Approve Geometry Studio in System Settings > General > Login Items.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if let message = launchAtLogin.errorMessage {
                    Text(verbatim: message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Startup")
            }

            Section {
                Toggle("Name new points automatically", isOn: $settings.autoNamePoints)
            } header: {
                Text("Labels")
            } footer: {
                Text("Turn this off to draw unnamed points, then fill in names later from the inspector or a point's action menu.")
            }

            Section {
                Toggle("Enable Scripting", isOn: $scriptingEnabled)
                if scriptingEnabled {
                    Toggle("Suggestions", isOn: $suggestionsEnabled)
                    if suggestionsEnabled {
                        Picker("Suggestion style", selection: $suggestionStyle) {
                            ForEach(ScriptSuggestionStyle.allCases) { style in
                                Text(verbatim: style.title).tag(style)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
            } header: {
                Text("Script")
            } footer: {
                Text("Turn off scripting to hide Script View in every window. Inline ghost suggestions accept with Tab or the Right Arrow.")
            }

            if scriptingEnabled {
                Section {
                    ForEach(ScriptKeyAction.allCases) { action in
                        let chords = keyRecorder.bindings[action] ?? []
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(verbatim: action.title)
                                    .font(.callout)
                                Spacer()
                                Button(keyRecorder.recordingAction == action
                                       ? String(localized: "Press a key…")
                                       : String(localized: "Add Key")) {
                                    keyRecorder.toggleRecording(action)
                                }
                                .controlSize(.small)
                            }
                            if chords.isEmpty {
                                Text("No keys assigned")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                HStack(spacing: 6) {
                                    ForEach(chords, id: \.self) { chord in
                                        Button {
                                            keyRecorder.remove(chord, from: action)
                                        } label: {
                                            Text(verbatim: chord.display)
                                                .font(.system(.caption, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                        .help(Text(verbatim: String(localized: "Remove Key")))
                                    }
                                }
                            }
                            if keyRecorder.recordingAction == action {
                                Text("Press the key combination to assign. Click Add Key again to cancel.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    Button("Reset Shortcuts") {
                        keyRecorder.reset()
                    }
                } header: {
                    Text("Script Shortcuts")
                } footer: {
                    Text("Shortcuts apply to Script View immediately. Click a key chip to remove it.")
                }
            }

            Section {
                Toggle("GPU rendering", isOn: $settings.useMetalRenderer)
                    .disabled(!MetalCanvas.isSupported)
                    .help(MetalCanvas.isSupported
                          ? "Draw sketch geometry with Metal; the grid uses Core Graphics"
                          : "Metal is not available on this Mac")
            } header: {
                Text("Rendering")
            } footer: {
                Text("These settings apply to the active sketch and become the defaults for new sketches.")
            }

            Section {
                Toggle("Play haptic feedback", isOn: $hapticsEnabled)
            } header: {
                Text("Feedback")
            } footer: {
                Text("Ticks when a point snaps to a guide, an intersection or the grid.")
            }

            Section {
                Picker("Default format", selection: $defaultFormat) {
                    ForEach(DefaultDocumentFormat.allCases) { format in
                        Text(verbatim: format.title).tag(format)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("Files")
            } footer: {
                Text("\(defaultFormat.detail) New sketches and Save As use this format.")
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin.isEnabled },
            set: { launchAtLogin.setEnabled($0) }
        )
    }
}

#Preview("General settings") {
    GeneralSettingsPreview()
}

/// Hosts the General pane with its own state so the preview stays interactive.
@MainActor
private struct GeneralSettingsPreview: View {
    @State private var language = AppLanguage.system
    @State private var launchAtLogin = LaunchAtLogin()
    @State private var settings = CanvasSettings()
    @State private var scriptingEnabled = true
    @State private var suggestionsEnabled = true
    @State private var suggestionStyle = ScriptSuggestionStyle.popup
    @StateObject private var keyRecorder = ScriptKeyRecorder()
    @State private var hapticsEnabled = true
    @State private var defaultFormat = DefaultDocumentFormat.geometryStudio

    var body: some View {
        SettingsGeneralTab(language: $language,
                           launchAtLogin: launchAtLogin,
                           settings: $settings,
                           scriptingEnabled: $scriptingEnabled,
                           suggestionsEnabled: $suggestionsEnabled,
                           suggestionStyle: $suggestionStyle,
                           keyRecorder: keyRecorder,
                           hapticsEnabled: $hapticsEnabled,
                           defaultFormat: $defaultFormat)
            .frame(width: 500, height: 640)
    }
}
