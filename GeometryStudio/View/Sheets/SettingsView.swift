// Settings window: General, Appearance, Units and Canvas panes, plus launch at login.

import AppKit
import Combine
import Observation
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    private enum SettingsTab: Hashable {
        case general
        case appearance
        case units
        case canvas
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

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $tab) {
                Tab("General", systemImage: "gearshape", value: SettingsTab.general) {
                    generalTab
                }
                Tab("Appearance", systemImage: "paintpalette", value: SettingsTab.appearance) {
                    appearanceTab
                }
                Tab("Units", systemImage: "ruler", value: SettingsTab.units) {
                    unitsTab
                }
                Tab("Canvas", systemImage: "squareshape.split.2x2", value: SettingsTab.canvas) {
                    canvasTab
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
            // Graph thickness and style apply to the open sketch at once; the
            // other appearance values stay defaults for newly created objects.
            if oldValue.graphLineWidth != newValue.graphLineWidth
                || oldValue.graphDash != newValue.graphDash {
                ActiveSketch.model?.applyGraphStyle(lineWidth: newValue.graphLineWidth,
                                                    dash: newValue.graphDash)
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
            keyRecorder.stop()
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
    /// options and script shortcuts, and the system language. The login item is
    /// owned by the system and is left as it is.
    private func restoreOriginalSettings() {
        // Canvas, units, canvas and tracing return to the original defaults.
        let original = CanvasSettings()
        loadedSettings = original
        settings = original
        persist(original)
        // Appearance returns to the original defaults, and graphs in the open
        // sketch follow the restored thickness and line style.
        let originalAppearance = AppearancePreferences()
        appearance = originalAppearance
        AppPreferences.saveAppearance(originalAppearance)
        ActiveSketch.model?.applyGraphStyle(lineWidth: originalAppearance.graphLineWidth,
                                            dash: originalAppearance.graphDash)
        // Files, feedback and the script options return to their original values.
        defaultFormat = .geometryStudio
        hapticsEnabled = true
        scriptingEnabled = true
        suggestionsEnabled = true
        suggestionStyle = .popup
        keyRecorder.reset()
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

    private var generalTab: some View {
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
                Toggle("Suggestions", isOn: $suggestionsEnabled)
                    .disabled(!scriptingEnabled)
                Picker("Suggestion style", selection: $suggestionStyle) {
                    ForEach(ScriptSuggestionStyle.allCases) { style in
                        Text(verbatim: style.title).tag(style)
                    }
                }
                .pickerStyle(.menu)
                .disabled(!scriptingEnabled || !suggestionsEnabled)
            } header: {
                Text("Script")
            } footer: {
                Text("Turn off scripting to hide Script View in every window. Inline ghost suggestions accept with Tab or the Right Arrow.")
            }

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

    private var appearanceTab: some View {
        Form {
            Section {
                ForEach(AppearanceFamily.allCases) { family in
                    LabeledContent(family.title) {
                        ColorPicker(family.title,
                                    selection: appearanceColorBinding(family))
                            .labelsHidden()
                            .accessibilityLabel(family.title)
                    }
                }
                LabeledContent("Point shape") {
                    Picker("Point shape", selection: $appearance.pointShape) {
                        ForEach(PointShape.allCases) { shape in
                            Text(verbatim: shape.name).tag(shape)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            } header: {
                Text("Default Object Colors")
            } footer: {
                Text("Applied to newly created objects. Existing objects keep their own colors and point shape.")
            }

            Section {
                LabeledContent("Thickness") {
                    Picker("Thickness", selection: $appearance.graphLineWidth) {
                        ForEach(LineWeight.allCases) { weight in
                            Text(verbatim: weight.title).tag(weight.width)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                LabeledContent("Style") {
                    Picker("Style", selection: $appearance.graphDash) {
                        ForEach(DashStyle.allCases) { dash in
                            Text(verbatim: dash.name).tag(dash)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            } header: {
                Text("Graphs")
            } footer: {
                Text("Applied to graphs in the open sketch and used for newly plotted ones. Each graph's own style can still be changed in the inspector.")
            }

            Section {
                Button("Restore Default Colors") {
                    appearance = AppearancePreferences()
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    /// Builds the colour picker binding for one object family.
    /// Reads the stored `RGBA` and writes the picked colour back as sRGB, falling
    /// back to black when the picker gives no sRGB form.
    private func appearanceColorBinding(_ family: AppearanceFamily) -> Binding<Color> {
        Binding(
            get: { appearance.color(for: family).color },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? .black
                var updated = appearance
                updated.setColor(RGBA(Double(ns.redComponent),
                                      Double(ns.greenComponent),
                                      Double(ns.blueComponent),
                                      Double(ns.alphaComponent)),
                                 for: family)
                appearance = updated
            }
        )
    }

    private var unitsTab: some View {
        Form {
            Section {
                Picker("Length unit", selection: $settings.lengthUnit) {
                    ForEach(LengthUnit.allCases) { unit in
                        Text(verbatim: unit.name).tag(unit)
                    }
                }
                .pickerStyle(.menu)

                Picker("Angle unit", selection: $settings.angleUnit) {
                    ForEach(AngleUnit.allCases) { unit in
                        Text(verbatim: unit.name).tag(unit)
                    }
                }
                .pickerStyle(.menu)

                Picker("Decimal places", selection: $settings.precision) {
                    ForEach(0...5, id: \.self) { places in
                        Text("\(places)").tag(places)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("Unit System")
            } footer: {
                Text("These settings apply to the active sketch and become the defaults for new sketches.")
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var canvasTab: some View {
        Form {
            Section {
                Picker("Theme", selection: themeBinding) {
                    ForEach(CanvasTheme.allCases) { theme in
                        Text(verbatim: theme.title).tag(theme)
                    }
                }
                .pickerStyle(.menu)
                backgroundControl
            } header: {
                Text("Background")
            } footer: {
                Text("A dark background switches ink, labels, cards and halos to their light tokens automatically.")
            }

            Section {
                Toggle("Show grid", isOn: $settings.grid)
                Picker("Grid style", selection: gridTypeBinding) {
                    ForEach(GridType.allCases) { type in
                        Text(verbatim: type.title).tag(type)
                    }
                }
                .pickerStyle(.menu)
                LabeledContent("Grid color") {
                    Picker("Grid color", selection: $settings.gridColor) {
                        ForEach(RGBA.gridPalette, id: \.0) { name, color in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 10, height: 10)
                                Text(verbatim: name)
                            }
                            .tag(color)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                Toggle("Bold grid", isOn: $settings.gridBold)
            } header: {
                Text("Grid")
            }

            Section {
                Toggle("Show axes", isOn: $settings.axes)
                Toggle("Axes numbers", isOn: $settings.axesLabels)
                LabeledContent("Label style") {
                    Picker("Label style", selection: $settings.axesLabelStyle) {
                        ForEach(AxisLabelStyle.presets, id: \.self) { style in
                            Text(verbatim: style.title).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            } header: {
                Text("Axes")
            }

            Section {
                Toggle("Snap to points", isOn: $settings.snapToPoints)
                Toggle("Snap to intersections", isOn: $settings.snapToIntersections)
                Toggle("Snap points to grid", isOn: $settings.snap)
                Toggle("Smart guides", isOn: $settings.smartGuides)
                LabeledContent("Angle snap") {
                    Picker("Angle snap", selection: $settings.angleSnap) {
                        ForEach(CanvasSettings.angleSnapChoices, id: \.self) { angle in
                            Text(verbatim: angleSnapTitle(angle)).tag(angle)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                Toggle("Show labels", isOn: $settings.showLabels)
                Toggle("Show lengths", isOn: $settings.showLengths)
            } header: {
                Text("Canvas")
            } footer: {
                Text("These settings apply to the active sketch and become the defaults for new sketches.")
            }

            Section {
                Toggle("Fade old samples", isOn: $settings.traceFade)
                LabeledContent("Trace length") {
                    HStack {
                        Slider(value: traceLengthBinding, in: 100...3000, step: 100)
                        Text("\(settings.traceLength)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Tracing")
            } footer: {
                Text("A trace keeps this many recent samples; with fading on, older samples fade toward the tail.")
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

    /// Choosing a style while the grid is hidden would look like a no-op, so
    /// selecting one also makes the grid visible.
    private var gridTypeBinding: Binding<GridType> {
        Binding(
            get: { settings.gridType },
            set: { newValue in
                var updated = settings
                updated.gridType = newValue
                updated.grid = true
                settings = updated
                persist(updated)
            }
        )
    }

    /// The trace-length slider works in whole samples.
    private var traceLengthBinding: Binding<Double> {
        Binding(
            get: { Double(settings.traceLength) },
            set: { settings.traceLength = Int($0.rounded()) }
        )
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

    /// Labels one angle-snap choice: zero reads as off, anything else as whole degrees.
    private func angleSnapTitle(_ value: Double) -> String {
        value == 0 ? String(localized: "Off") : "\(Int(value))°"
    }

    private var themeBinding: Binding<CanvasTheme> {
        Binding(
            get: { settings.theme },
            set: { theme in
                var updated = settings
                updated.theme = theme
                switch theme {
                case .light, .dark:
                    updated.backgroundColor = theme.background
                case .paper:
                    updated.backgroundColor = updated.paperBackground
                case .custom:
                    updated.backgroundColor = updated.customBackground
                case .automatic:
                    break
                }
                settings = updated
            }
        )
    }

    /// The background control only appears where the user can change it: a
    /// fixed preset hides it, Custom shows the colour well, Paper shows tints.
    @ViewBuilder
    private var backgroundControl: some View {
        switch settings.theme {
        case .automatic:
            Text("Follows the system appearance.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .light, .dark:
            Text("This theme has a fixed background.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .custom:
            ColorPicker("Background colour", selection: backgroundColorBinding)
        case .paper:
            LabeledContent("Paper") {
                HStack(spacing: 8) {
                    ForEach(CanvasTheme.paperTints, id: \.0) { name, colour in
                        paperSwatch(name: name, colour: colour)
                    }
                }
            }
        }
    }

    /// Draws one paper tint as a 20 pt swatch, ringed at 2 pt in the accent colour
    /// when selected and 1 pt in secondary otherwise.
    private func paperSwatch(name: String, colour: RGBA) -> some View {
        let selected = settings.backgroundColor == colour
        return Button {
            applyPaperTint(colour)
        } label: {
            Circle()
                .fill(colour.color)
                .frame(width: 20, height: 20)
                .overlay {
                    Circle()
                        .stroke(selected ? Color.accentColor
                                : Color.secondary.opacity(0.35),
                                lineWidth: selected ? 2 : 1)
                }
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(selected ? "\(name), selected" : name)
    }

    /// Switches the canvas to the paper theme with the chosen tint, stored as both
    /// the paper background and the live background colour.
    private func applyPaperTint(_ tint: RGBA) {
        var updated = settings
        updated.theme = .paper
        updated.paperBackground = tint
        updated.backgroundColor = tint
        settings = updated
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: { settings.backgroundColor.color },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? .white
                let colour = RGBA(Double(ns.redComponent),
                                  Double(ns.greenComponent),
                                  Double(ns.blueComponent),
                                  Double(ns.alphaComponent))
                var updated = settings
                updated.theme = .custom
                updated.customBackground = colour
                updated.backgroundColor = colour
                settings = updated
            }
        )
    }
}

/// Mirrors the main app's login item. The system owns the state, so the
/// toggle re-reads it instead of storing a duplicate preference.
@Observable
private final class LaunchAtLogin {
    var isEnabled = false
    var needsApproval = false
    var errorMessage: String?

    /// Creates the wrapper and reads the login item's state, which the system owns.
    init() {
        refresh()
    }

    /// Re-reads the login item from the system: enabled ticks the toggle, a pending
    /// approval shows the notice, every other status reads as off.
    func refresh() {
        switch SMAppService.mainApp.status {
        case .enabled:
            isEnabled = true
            needsApproval = false
        case .requiresApproval:
            isEnabled = false
            needsApproval = true
        default:
            isEnabled = false
            needsApproval = false
        }
    }

    /// Registers or unregisters the app as a login item, then re-reads the system's
    /// state. Enabling is skipped while approval is pending, and a thrown error
    /// becomes a short product message.
    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        // Registering again while the system waits for approval would not
        // change the state; the notice below already says what to do.
        if enabled, SMAppService.mainApp.status == .requiresApproval {
            refresh()
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // The toggle keeps the system's real state; the message explains
            // why it sprang back without exposing technical error text.
            errorMessage = enabled
                ? String(localized: "Could not add Geometry Studio to your login items. Move the app to Applications and try again.")
                : String(localized: "Could not remove Geometry Studio from your login items.")
        }
        refresh()
    }
}

/// Captures the next key event while recording a script shortcut.
@MainActor
final class ScriptKeyRecorder: ObservableObject {
    @Published var bindings: [ScriptKeyAction: [ScriptKeyChord]] = AppPreferences.scriptKeyBindings()
    @Published var recordingAction: ScriptKeyAction?
    private var monitor: Any?
    /// The Settings window that owns this recorder; keys from other windows are
    /// passed through untouched.
    private weak var recordingWindow: NSWindow?

    /// Starts recording for an action, or cancels when it is already recording.
    func toggleRecording(_ action: ScriptKeyAction) {
        if recordingAction == action {
            stop()
            return
        }
        recordingAction = action
        recordingWindow = NSApp.keyWindow
        guard monitor == nil else {
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else {
                return event
            }
            // Ignore keys aimed at another window, such as a document being edited.
            guard event.window === self.recordingWindow else {
                return event
            }
            self.capture(event)
            return nil
        }
    }

    /// Stops recording and removes the key monitor.
    func stop() {
        recordingAction = nil
        recordingWindow = nil
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// Removes one key from an action and broadcasts the change.
    func remove(_ chord: ScriptKeyChord, from action: ScriptKeyAction) {
        var updated = bindings
        updated[action]?.removeAll { $0 == chord }
        commit(updated)
    }

    /// Restores the built-in shortcut table.
    func reset() {
        commit(ScriptKeyAction.defaultBindings)
    }

    /// Captures the current key event into the recording action.
    private func capture(_ event: NSEvent) {
        guard let action = recordingAction,
              let chord = ScriptKeyChord(event: event) else {
            stop()
            return
        }
        var updated = bindings
        var chords = updated[action] ?? []
        if !chords.contains(chord) {
            chords.append(chord)
        }
        updated[action] = chords
        commit(updated)
        stop()
    }

    /// Saves and broadcasts a changed shortcut table.
    private func commit(_ updated: [ScriptKeyAction: [ScriptKeyChord]]) {
        bindings = updated
        AppPreferences.saveScriptKeyBindings(updated)
        NotificationCenter.default.post(name: .scriptKeyBindingsChanged, object: nil)
    }
}

#Preview("Settings") {
    SettingsView()
}
