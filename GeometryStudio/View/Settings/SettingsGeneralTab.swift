// General settings pane: language, startup, labels, scripting, feedback and files.

import SwiftUI

struct SettingsGeneralTab: View {
    @Binding var language: AppLanguage
    let launchAtLogin: LaunchAtLogin
    @Binding var settings: CanvasSettings
    @Binding var scriptingEnabled: Bool
    @Binding var suggestionsEnabled: Bool
    @Binding var suggestionStyle: ScriptSuggestionStyle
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
    @Previewable @State var language = AppLanguage.system
    @Previewable @State var launchAtLogin = LaunchAtLogin()
    @Previewable @State var settings = CanvasSettings()
    @Previewable @State var scriptingEnabled = true
    @Previewable @State var suggestionsEnabled = true
    @Previewable @State var suggestionStyle = ScriptSuggestionStyle.popup
    @Previewable @State var hapticsEnabled = true
    @Previewable @State var defaultFormat = DefaultDocumentFormat.geometryStudio

    SettingsGeneralTab(language: $language,
                       launchAtLogin: launchAtLogin,
                       settings: $settings,
                       scriptingEnabled: $scriptingEnabled,
                       suggestionsEnabled: $suggestionsEnabled,
                       suggestionStyle: $suggestionStyle,
                       hapticsEnabled: $hapticsEnabled,
                       defaultFormat: $defaultFormat)
        .frame(width: 500, height: 640)
}
