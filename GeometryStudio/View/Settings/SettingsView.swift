// Settings window: General, Appearance, Units, Canvas and Shortcuts panes.

import AppKit
import Combine
import SwiftUI

struct SettingsView: View {
    private enum SettingsTab: Hashable {
        case general
        case appearance
        case units
        case canvas
        case shortcuts
    }

    /// Size of the Settings window, identical on every tab: the width fits the
    /// settings rows comfortably and the height keeps the window compact while
    /// showing a full block. A pane with more options than fit scrolls.
    private enum PaneSize {
        static let width: CGFloat = 500
        static let height: CGFloat = 430
    }

    @State private var settings = AppPreferences.canvasSettings()
    /// The canvas settings last loaded from, or saved for, the active sketch.
    /// A programmatic reload after switching windows equals this value, so it
    /// is never mistaken for an edit and never written back as defaults.
    @State private var loadedSettings = AppPreferences.canvasSettings()
    @State private var appearance = AppPreferences.appearance()
    @State private var launchAtLogin = LaunchAtLogin()
    @State private var defaultFormat = AppPreferences.defaultDocumentFormat()
    @State private var language = AppPreferences.language()
    @State private var showsLanguageRestart = false
    @State private var showsRestoreConfirm = false
    @State private var relaunchNotice: String?
    @State private var tab: SettingsTab = .general
    @AppStorage(AppPreferences.Keys.haptics) private var hapticsEnabled = true
    @AppStorage(AppPreferences.Keys.scriptingEnabled) private var scriptingEnabled = true
    @AppStorage(AppPreferences.Keys.scriptSuggestionsEnabled) private var suggestionsEnabled = true
    @AppStorage(AppPreferences.Keys.scriptSuggestionStyle) private var suggestionStyle: ScriptSuggestionStyle = .popup
    @StateObject private var keyRecorder = ScriptKeyRecorder()
    @StateObject private var toolKeyRecorder = ToolKeyRecorder()

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $tab) {
                Tab("General", systemImage: "gearshape", value: SettingsTab.general) {
                    SettingsGeneralTab(language: $language,
                                       launchAtLogin: launchAtLogin,
                                       settings: $settings,
                                       scriptingEnabled: $scriptingEnabled,
                                       suggestionsEnabled: $suggestionsEnabled,
                                       suggestionStyle: $suggestionStyle,
                                       hapticsEnabled: $hapticsEnabled,
                                       defaultFormat: $defaultFormat)
                }
                Tab("Appearance", systemImage: "paintpalette", value: SettingsTab.appearance) {
                    SettingsAppearanceTab(appearance: $appearance)
                }
                Tab("Units", systemImage: "ruler", value: SettingsTab.units) {
                    SettingsUnitsTab(settings: $settings)
                }
                Tab("Canvas", systemImage: "squareshape.split.2x2", value: SettingsTab.canvas) {
                    SettingsCanvasTab(settings: $settings)
                }
                Tab("Shortcuts", systemImage: "keyboard", value: SettingsTab.shortcuts) {
                    SettingsShortcutsTab(scriptingEnabled: $scriptingEnabled,
                                         scriptRecorder: keyRecorder,
                                         toolRecorder: toolKeyRecorder)
                }
            }
            // One height for every tab, so the window keeps the same size when
            // the selection changes; longer panes scroll inside.
            .frame(height: PaneSize.height)

            Divider()

            HStack(spacing: 10) {
                Button("Restore Original Settings…") {
                    showsRestoreConfirm = true
                }
                Spacer()
            }
            .padding(12)
        }
        .frame(width: PaneSize.width)
        .onAppear {
            reloadAll()
        }
        // Settings follows the key document window, rather than keeping the
        // settings of whichever sketch happened to be active when it opened.
        .onReceive(NotificationCenter.default.publisher(for: .openSettingsCanvas)) { _ in
            tab = .canvas
        }
        .onReceive(NotificationCenter.default.publisher(for: .activeSketchChanged)) { _ in
            // The notification can be posted while another view is updating, so
            // the reload waits for the next main-actor turn.
            Task { @MainActor in
                loadActiveSketchSettings()
            }
        }
        .onChange(of: settings) { _, newValue in
            // Reloading another sketch's settings is not an edit of this sketch.
            guard newValue != loadedSettings else {
                return
            }
            loadedSettings = newValue
            persist(newValue)
        }
        .onChange(of: appearance) { oldValue, newValue in
            AppPreferences.saveAppearance(newValue)
            // Appearance defaults are app-wide: apply them to every open sketch
            // at once, and keep them for newly created objects.
            for model in ActiveSketch.allModels {
                if oldValue.graphLineWidth != newValue.graphLineWidth
                    || oldValue.graphDash != newValue.graphDash {
                    model.applyGraphStyle(lineWidth: newValue.graphLineWidth,
                                          dash: newValue.graphDash)
                }
                if oldValue.pointShape != newValue.pointShape {
                    model.applyPointShape(newValue.pointShape)
                }
                for family in AppearanceFamily.allCases
                where oldValue.color(for: family) != newValue.color(for: family) {
                    model.applyFamilyColor(newValue.color(for: family), for: family)
                }
            }
        }
        .onChange(of: defaultFormat) { _, newValue in
            AppPreferences.saveDefaultDocumentFormat(newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: .relaunchFailed)) { _ in
            relaunchNotice = String(localized: "Geometry Studio could not relaunch automatically. Quit and reopen it to apply the new language.")
        }
        .onChange(of: language) { _, newValue in
            AppPreferences.saveLanguage(newValue)
            // Wait a turn so a confirmation dialog that triggered the change
            // finishes closing before the relaunch alert asks for attention.
            Task { @MainActor in
                promptLanguageRelaunch()
            }
        }
        .onDisappear {
            AppPreferences.saveAppearance(appearance)
            toolKeyRecorder.stop()
        }
        .alert("Relaunch to Change Language", isPresented: $showsLanguageRestart) {
            Button("Relaunch") {
                relaunch()
            }
            Button("Later", role: .cancel) {}
        } message: {
            Text("Geometry Studio needs to relaunch to apply the language.")
        }
        .alert("Relaunch Required", isPresented: relaunchNoticePresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: relaunchNotice ?? "")
        }
        .confirmationDialog("Return every setting to its original value?",
                            isPresented: $showsRestoreConfirm, titleVisibility: .visible) {
            Button("Reset Settings", role: .destructive) {
                restoreOriginalSettings()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every setting in this window returns to its original value, except Start at login, which macOS manages. Canvas, unit and appearance defaults apply to the open sketch and to new sketches; language, file, feedback and script options reset for the whole app.")
        }
    }

    /// Re-reads every preference from its source: the active sketch for canvas
    /// settings, stored preferences for the rest, and the system for the login item.
    private func reloadAll() {
        loadActiveSketchSettings()
        appearance = AppPreferences.appearance()
        defaultFormat = AppPreferences.defaultDocumentFormat()
        language = AppPreferences.language()
        launchAtLogin.refresh()
    }

    /// Shows the active sketch's canvas settings, or the new-sketch defaults when
    /// no document window is open. Storing the value as `loadedSettings` marks it
    /// as a reload, so `onChange` does not save it as an edit.
    private func loadActiveSketchSettings() {
        let active = ActiveSketch.model?.settings ?? AppPreferences.canvasSettings()
        loadedSettings = active
        if settings != active {
            settings = active
        }
    }

    /// Puts every setting this window controls back to its original value: the
    /// canvas and unit defaults (also applied to the open sketch), appearance
    /// defaults and graph style, the default file format, feedback, scripting
    /// options, script and tool shortcuts, and the system language. The login item is
    /// owned by the system and is left as it is.
    private func restoreOriginalSettings() {
        // Canvas, units, canvas and tracing return to the original defaults.
        let original = CanvasSettings()
        loadedSettings = original
        settings = original
        persist(original)
        // Appearance returns to the original defaults; the appearance observer
        // applies the restored colours, point shape and graph style to the open
        // sketch.
        let originalAppearance = AppearancePreferences()
        appearance = originalAppearance
        AppPreferences.saveAppearance(originalAppearance)
        // Files, feedback and the script options return to their original values.
        defaultFormat = .geometryStudio
        hapticsEnabled = true
        scriptingEnabled = true
        suggestionsEnabled = true
        suggestionStyle = .popup
        keyRecorder.reset()
        toolKeyRecorder.reset()
        // The language follows the system again; `onChange` saves it and asks
        // for the relaunch when it actually changed.
        language = .system
    }

    /// Whether the relaunch notice alert is showing, as a settable binding.
    private var relaunchNoticePresented: Binding<Bool> {
        Binding(
            get: { relaunchNotice != nil },
            set: { showing in
                if !showing {
                    relaunchNotice = nil
                }
            }
        )
    }

    /// Offers the relaunch alert for a bundled app, or explains how to apply the
    /// language when running as a bare executable (where there is no bundle to
    /// reopen).
    private func promptLanguageRelaunch() {
        if Bundle.main.bundleURL.pathExtension == "app" {
            showsLanguageRestart = true
        } else {
            relaunchNotice = String(localized: "Quit and reopen Geometry Studio to apply the new language.")
        }
    }

    /// Opens a fresh copy of the app and quits this one, so the `AppleLanguages`
    /// override chosen in Settings is read at launch. Only a bundled app can
    /// reopen itself; anything else, or a failed open, tells the user how to
    /// apply the language instead of failing silently.
    private func relaunch() {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            promptLanguageRelaunch()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL,
                                           configuration: configuration) { _, error in
            // Carry only a plain flag across the callback; the window reacts to
            // the notification on the main actor.
            let failed = error != nil
            Task { @MainActor in
                if failed {
                    NotificationCenter.default.post(name: .relaunchFailed, object: nil)
                } else {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    /// Saves canvas settings as the default for new sketches and applies them to
    /// the active sketch, so the open canvas follows at once.
    private func persist(_ value: CanvasSettings) {
        AppPreferences.save(value)
        ActiveSketch.model?.applyCanvasDefaults(value)
    }

}

#Preview("Settings") {
    SettingsView()
}
