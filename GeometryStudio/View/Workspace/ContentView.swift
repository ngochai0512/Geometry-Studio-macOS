// The document window layout, built from small modifier groups.

import SwiftUI
import AppKit
import Combine

struct ContentView: View {
    @Bindable var model: SketchModel
    @Environment(\.controlActiveState) var controlActiveState
    @Environment(\.newDocument) var newDocument
    @Environment(\.openSettings) var openSettings
    var presentsOnboarding: Bool = true
    /// Stable document identity for persisted Script View drafts.
    var scriptDraftKey: String?

    @State var textAnchor: Vec2 = .zero
    @State var showTextSheet = false
    @State var textDraft = ""
    @State var showCircleRadius = false
    @State var showProtocol = false
    @State var showFunction = false
    @State var showCalculation = false
    @State var showWelcome = false
    @State var welcomeFirstRun = true
    @State var showPalette = false
    @State var showHistory = false
    @State var showCustomTools = false
    /// The standalone Script View window, created the first time it opens.
    @State var scriptWindow: ScriptWindowController?
    @AppStorage(AppPreferences.Keys.scriptingEnabled) var scriptingEnabled = true
    @State var recentPalette: [String] = []
    @State var exportNotice: ExportNotice?
    @State var enteredFullScreen = false
    @State var showPresentationHint = false
    @State var circleRadius: Double = 2
    @State var functionText = ""
    @State var calculationText = ""
    @State var scrollMonitor: Any?
    @State var keyMonitor: Any?
    struct ExportNotice: Equatable {
        var message: String
        var url: URL?
    }

    /// Creates the document window's content for a sketch model.
    /// `presentsOnboarding` is false for previews and the screenshot runner, so
    /// neither shows the first-run welcome sheet.
    init(model: SketchModel, presentsOnboarding: Bool = true,
         scriptDraftKey: String? = nil) {
        _model = Bindable(wrappedValue: model)
        self.presentsOnboarding = presentsOnboarding
        self.scriptDraftKey = scriptDraftKey
    }

    var body: some View {
        dialogs(
            notifications(
                interactions(
                    overlays(
                        chrome(canvas)
                    )
                )
            )
        )
    }

    // The modifier chain is split into groups: one long expression exceeded
    // the compiler's type-check budget and failed the build.
    var canvas: some View {
        SketchCanvas(model: model) { point in
            textAnchor = point
            textDraft = ""
            showTextSheet = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Wraps the canvas in the window chrome: inspector column, status bar and
    /// toolbar, with the inspector and toolbar hidden in presentation mode.
    func chrome<V: View>(_ content: V) -> some View {
        // The status bar takes its own height below the canvas instead of
        // overlaying it, so bottom axis arrows and the scale bar stay visible.
        VStack(spacing: 0) {
            content
            if !model.presentationMode {
                SketchStatusBar(model: model)
            }
        }
        .inspector(isPresented: inspectorVisibleBinding) {
            InspectorView(model: model)
                .inspectorColumnWidth(min: 280, ideal: 306, max: 380)
        }
        .toolbar(id: "sketch.v2") {
            toolbarContent
        }
        .toolbarVisibility(model.presentationMode ? .hidden : .visible,
                           for: .windowToolbar)
    }

    /// Layers the floating pieces over the canvas: the command palette at the top,
    /// the export toast at the bottom and, while presenting, the key hint.
    func overlays<V: View>(_ content: V) -> some View {
        content
            .overlay(alignment: .top) {
                if showPalette {
                    paletteOverlay
                }
            }
            .overlay(alignment: .bottom) {
                exportToast
            }
            .overlay(alignment: .bottom) {
                if model.presentationMode, showPresentationHint {
                    Text("Esc to exit   ← → switch sketches")
                        .font(.callout)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 28)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: exportNotice)
            .background(Color(nsColor: .windowBackgroundColor))
    }

    /// Hooks the view into the model and the window: state changes, focus, event
    /// monitors, Escape and the first-run welcome sheet.
    func interactions<V: View>(_ content: V) -> some View {
        content
            // Drop a half-built draft when the tool changes.
            .onChange(of: model.tool) { _, _ in
                model.draft = []
            }
            // Follow presentation mode as the model enters or leaves it.
            .onChange(of: model.presentationMode) { _, presenting in
                applyPresentationChange(presenting)
            }
            // Close Script View when scripting is turned off in Settings.
            .onChange(of: scriptingEnabled) { _, enabled in
                if !enabled {
                    MainActor.assumeIsolated {
                        scriptWindow?.close()
                        scriptWindow = nil
                    }
                }
            }
            // Hand this window's sketch to the menus while it has focus, and
            // stop Space-panning once it loses focus.
            .onChange(of: controlActiveState) { _, state in
                if state != .inactive {
                    ActiveSketch.model = model
                } else {
                    model.spacePanning = false
                }
            }
            // Install the scroll and key monitors for the view's lifetime.
            .onAppear(perform: installScrollMonitor)
            .onAppear(perform: installKeyMonitor)
            // Suspend the tool keys while the palette is open.
            .onChange(of: showPalette) { _, _ in
                applyPaletteChange()
            }
            .onAppear {
                ActiveSketch.model = model
            }
            // Remove the monitors and release the menu focus on the way out.
            .onDisappear {
                removeEventMonitors()
                MainActor.assumeIsolated {
                    scriptWindow?.close()
                    scriptWindow = nil
                }
                if ActiveSketch.model === model {
                    ActiveSketch.model = nil
                }
            }
            // Escape leaves presentation, then clears the draft or the tool.
            .onExitCommand {
                if model.presentationMode {
                    model.presentationMode = false
                } else if model.draft.isEmpty {
                    model.tool = .select
                } else {
                    model.cancelDraft()
                }
            }
            // Offer the welcome sheet once, when onboarding is unfinished.
            .onAppear {
                if presentsOnboarding, !AppPreferences.hasCompletedOnboarding() {
                    welcomeFirstRun = true
                    showWelcome = true
                }
            }
    }

    /// Opens the sheet for each app menu notification, anchors text at the canvas
    /// centre, and shows an export notice only in the window that raised it.
    func notifications<V: View>(_ content: V) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .openCircleRadius)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                showCircleRadius = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openProtocol)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                showProtocol = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .exportFinished)) { note in
                // Ignore an export reported by another window's model.
                guard note.object as? SketchModel === model else {
                    return
                }
                // A file URL wins over a plain message; both fill the toast.
                if let url = note.userInfo?["url"] as? URL {
                    // Append a skipped-object note when the export carried one.
                    var message = "Exported \(url.lastPathComponent)"
                    if let warning = note.userInfo?["warning"] as? String {
                        message += ". \(warning)"
                    }
                    exportNotice = ExportNotice(message: message, url: url)
                } else if let message = note.userInfo?["message"] as? String {
                    exportNotice = ExportNotice(message: message, url: nil)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .openTextAnnotation)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                textAnchor = model.settings.center
                textDraft = ""
                showTextSheet = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openFunction)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                // Start each plot from an empty field so a previous expression
                // is never extended by accident.
                functionText = ""
                showFunction = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openCalculation)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                calculationText = ""
                showCalculation = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openCommandPalette)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                showPalette = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openUndoHistory)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                showHistory = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openCustomTools)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                showCustomTools = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openScript)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                openScriptWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: .openTips)) { note in
                guard targetsThisWindow(note) else {
                    return
                }
                welcomeFirstRun = false
                showWelcome = true
            }
    }

    /// Whether a notification targets this window. Commands post the model they
    /// act on as the object, so other open document windows ignore the sheet
    /// they would otherwise open too; a nil object targets every window.
    func targetsThisWindow(_ note: Notification) -> Bool {
        guard let target = note.object as? SketchModel else {
            return true
        }
        return target === model
    }

    /// Presents every modal sheet the window owns; closing the welcome sheet marks
    /// onboarding complete and a caption is added as one undoable step.
    func dialogs<V: View>(_ content: V) -> some View {
        content
            .sheet(isPresented: $showTextSheet) {
                AddTextSheet(text: $textDraft,
                             insertableNames: model.hotTextNames()) { text in
                    // Add the caption silently, then select it so it can be moved.
                    model.checkpoint(String(localized: "Add Text"))
                    let id = model.add(kind: .caption(text), position: textAnchor, silent: true)
                    model.selection = [id]
                }
            }
            .sheet(isPresented: $showCircleRadius) {
                CircleRadiusSheet(radius: $circleRadius,
                                  centerName: circleCenterName(),
                                  unit: model.settings.lengthUnit.short) { radius in
                    model.constructCircleRadius(radius)
                }
            }
            .sheet(isPresented: $showProtocol) {
                ProtocolSheet(steps: model.constructionProtocol())
            }
            .sheet(isPresented: $showFunction) {
                FunctionSheet(text: $functionText) { expression in
                    model.addFunctionPlot(expression: expression)
                }
            }
            .sheet(isPresented: $showCalculation) {
                CalculationSheet(text: $calculationText, names: measurementNames()) { expression in
                    model.addCalculation(expression: expression)
                }
            }
            .sheet(isPresented: $showWelcome, onDismiss: {
                AppPreferences.markOnboardingCompleted()
            }) {
                WelcomeSheet(isFirstRun: welcomeFirstRun,
                             onTemplate: { template in
                                 openTemplate(template)
                             })
            }
            .sheet(isPresented: $showHistory) {
                UndoHistorySheet(model: model)
            }
            .sheet(isPresented: $showCustomTools) {
                CustomToolsSheet(model: model)
            }
    }

    /// Enters or leaves presentation mode, taking the window full screen.
    /// Full screen is restored only when this view turned it on, and the key hint
    /// hides after 5 seconds.
    func applyPresentationChange(_ presenting: Bool) {
        // Close the palette so nothing covers the slide.
        showPalette = false
        guard let window = NSApp.keyWindow else {
            return
        }
        let fullScreen = window.styleMask.contains(.fullScreen)
        if presenting {
            showPresentationHint = true
            // Go full screen unless the window already is.
            if !fullScreen {
                enteredFullScreen = true
                window.toggleFullScreen(nil)
            }
            Task {
                // `try?` is safe here: a cancelled sleep only means the hint stays.
                try? await Task.sleep(for: .seconds(5))
                if model.presentationMode {
                    showPresentationHint = false
                }
            }
        } else if enteredFullScreen {
            enteredFullScreen = false
            // Leave full screen only if this view entered it.
            if window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
        }
    }

    /// Suspends the tool-key monitor while the command palette owns the keyboard,
    /// since its search field needs the letters; clears Space-panning either way
    /// and restores the monitor after.
    func applyPaletteChange() {
        model.spacePanning = false
        if showPalette {
            if let monitor = keyMonitor {
                NSEvent.removeMonitor(monitor)
                keyMonitor = nil
            }
        } else {
            installKeyMonitor()
        }
    }

    /// Removes the scroll and key monitors so none outlives the view.
    func removeEventMonitors() {
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
        }
        scrollMonitor = nil
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
        }
        keyMonitor = nil
    }

    var inspectorVisibleBinding: Binding<Bool> {
        Binding(
            get: { model.presentationMode ? false : model.inspectorVisible },
            set: { model.inspectorVisible = $0 }
        )
    }

    // MARK: palette and templates

    /// Starts a new document from a template through the app's new-document action.
    /// The pending template is dropped after 2 seconds so a cancelled or failed
    /// action does not seed the next ordinary sketch.
    func openTemplate(_ template: SketchTemplate) {
        TemplateLibrary.pending = template
        newDocument(contentType: SketchFileDocument.defaultContentType)
        // A failed or abandoned new-document action must not turn the next
        // ordinary new sketch into the starter sample.
        Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                // Cancellation means the window is gone, so nothing is left to clear.
                return
            }
            if TemplateLibrary.pending != nil {
                TemplateLibrary.pending = nil
            }
        }
    }

    // MARK: selection helpers

    /// Lists the measurement labels offered as chips, with spaces turned into
    /// underscores, deduplicated and sorted for a stable order.
    func measurementNames() -> [String] {
        var out: [String] = []
        for object in model.objects {
            if case .measurement = object.kind, !object.label.isEmpty {
                out.append(object.label.replacingOccurrences(of: " ", with: "_"))
            }
        }
        return Array(Set(out)).sorted()
    }

    /// Returns the first selected object that evaluates to a point, used as the
    /// radius sheet's centre.
    func selectedPoint() -> UUID? {
        model.selection.first { id in
            guard let object = model.objectByID(id) else {
                return false
            }
            return model.evaluated(object.id).point != nil
        }
    }

    /// Names the selected point for the radius sheet, falling back to "Point" when
    /// it is unnamed and returning nil when nothing is selected.
    func circleCenterName() -> String? {
        guard let id = selectedPoint(), let object = model.objectByID(id) else {
            return nil
        }
        return object.label.isEmpty ? "Point" : object.label
    }
}

#Preview("Workspace") {
    ContentView(model: SketchModel.sample(), presentsOnboarding: false)
        .frame(width: 1100, height: 760)
}
