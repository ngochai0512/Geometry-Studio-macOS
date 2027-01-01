// Toolbar, menus, palette overlay and export toast.

import SwiftUI
import AppKit
import Combine

/// Every drawing tool shown directly in the centered strip, in display order:
/// the six primary tools first, then the four that used to sit in More Tools.
private let stripTools: [SketchTool] = [
    .select,
    .pan,
    .point,
    .segment,
    .line,
    .circle,
    .ray,
    .polygon,
    .angle,
    .text
]

extension ContentView {

    @ToolbarContentBuilder
    var toolbarContent: some CustomizableToolbarContent {
        historyToolbarContent
        toolsToolbarContent

        ToolbarItem(id: "zoom", placement: .primaryAction, showsByDefault: true) {
            ZoomMenuButton(model: model)
        }

        ToolbarItem(id: "constructMeasure", placement: .primaryAction, showsByDefault: true) {
            ControlGroup {
                constructMenu
                measureMenu
            }
        }

        ToolbarItem(id: "sketchTools", placement: .primaryAction, showsByDefault: true) {
            ControlGroup {
                gridMenu
                if scriptingEnabled {
                    scriptButton
                }
                shareMenu
            }
        }

        ToolbarItem(id: "inspector", placement: .primaryAction, showsByDefault: true) {
            Toggle(isOn: $model.inspectorVisible) {
                Label("Inspector", systemImage: "sidebar.right")
            }
            .toggleStyle(.button)
            .help("Show or hide the inspector")
        }
    }

    /// Undo and redo, at the leading edge of the window toolbar.
    @ToolbarContentBuilder
    private var historyToolbarContent: some CustomizableToolbarContent {
        ToolbarItem(id: "undo", placement: .navigation, showsByDefault: true) {
            Button {
                model.undo()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .help(model.undoActionName.map { "Undo \($0)" } ?? "Undo")
            .disabled(!model.canUndo)
        }

        ToolbarItem(id: "redo", placement: .navigation, showsByDefault: true) {
            Button {
                model.redo()
            } label: {
                Label("Redo", systemImage: "arrow.uturn.forward")
            }
            .help(model.redoActionName.map { "Redo \($0)" } ?? "Redo")
            .disabled(!model.canRedo)
        }
    }

    /// The centered tool strip: one toggle per drawing tool, all inline so
    /// there is no More Tools (three-dot) menu.
    @ToolbarContentBuilder
    private var toolsToolbarContent: some CustomizableToolbarContent {
        ForEach(stripTools) { tool in
            ToolbarItem(id: "tool.\(tool.rawValue)", placement: .principal, showsByDefault: true) {
                toolToggle(tool)
            }
        }
    }

    /// Builds one tool toggle whose highlight follows the active tool.
    private func toolToggle(_ tool: SketchTool) -> some View {
        Toggle(isOn: toolBinding(tool)) {
            Label {
                Text(tool.title)
            } icon: {
                ToolIcon(tool: tool)
            }
        }
        .toggleStyle(.button)
        .help(toolHelp(tool))
        // Toolbar content caches its selected look; rebuild it when the
        // active tool or a shortcut changes.
        .id("\(model.tool.rawValue)-\(shortcutRevision)")
    }

    /// Help text naming a tool's current shortcut when it has one.
    private func toolHelp(_ tool: SketchTool) -> String {
        let _ = shortcutRevision
        let shortcut = AppPreferences.toolShortcutLabel(for: tool)
        return shortcut.isEmpty ? tool.title : "\(tool.title) (\(shortcut))"
    }

    /// The Script View button inside the grouped action cluster.
    private var scriptButton: some View {
        Button {
            openScriptWindow()
        } label: {
            Label("Script", systemImage: "chevron.left.forwardslash.chevron.right")
        }
        .help(Text(verbatim: String(localized: "Open the script view (⌥⌘S)")))
    }

    /// Builds the on/off binding behind one tool button: switching on selects the
    /// tool, switching off is ignored so exactly one tool stays active.
    func toolBinding(_ tool: SketchTool) -> Binding<Bool> {
        Binding(
            get: { model.tool == tool },
            set: { isOn in
                if isOn, model.tool != tool {
                    model.tool = tool
                }
            }
        )
    }

    /// Floating command palette, pinned near the top of the canvas.
    @ViewBuilder
    var paletteOverlay: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.12)
                .ignoresSafeArea()
                .onTapGesture { showPalette = false }
            CommandPalettePanel(commands: paletteCommands,
                                recents: $recentPalette,
                                onClose: { showPalette = false })
                .padding(.top, 64)
        }
    }

    /// Opens or focuses the standalone Script View window for this sketch.
    func openScriptWindow() {
        guard scriptingEnabled else {
            return
        }
        MainActor.assumeIsolated {
            if scriptWindow == nil {
                scriptWindow = ScriptWindowController(model: model, draftKey: scriptDraftKey)
            }
            scriptWindow?.show()
        }
    }

    /// Export result, with a path to the file in Finder. Clears itself after
    /// a few seconds or when dismissed.
    @ViewBuilder
    var exportToast: some View {
        if let notice = exportNotice {
            HStack(spacing: 10) {
                Image(systemName: notice.url == nil || notice.hasWarning
                      ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(notice.url == nil || notice.hasWarning ? .orange : .green)
                Text(verbatim: notice.message)
                    .font(.callout)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 360, alignment: .leading)
                if let url = notice.url {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(.link)
                }
                Button {
                    exportNotice = nil
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(.quaternary, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .padding(.bottom, 36)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: notice.message) {
                try? await Task.sleep(for: .seconds(5))
                if exportNotice?.message == notice.message {
                    exportNotice = nil
                }
            }
        }
    }

    /// Toolbar grid control: the current state plus the grid, axis and snap
    /// options that used to live in the inspector.
    var gridMenu: some View {
        Menu {
            Toggle("Show Grid", isOn: $model.settings.grid)

            Picker("Grid Style", selection: $model.settings.gridType) {
                ForEach(GridType.allCases) { type in
                    Text(verbatim: type.title).tag(type)
                }
            }

            Picker("Grid Color", selection: $model.settings.gridColor) {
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

            Toggle("Bold Grid", isOn: $model.settings.gridBold)

            Divider()

            Toggle("Show Axes", isOn: $model.settings.axes)
            Toggle("Axes Numbers", isOn: $model.settings.axesLabels)

            Picker("Axis Label Style", selection: $model.settings.axesLabelStyle) {
                ForEach(AxisLabelStyle.presets, id: \.self) { style in
                    Text(verbatim: style.title).tag(style)
                }
            }

            Divider()

            Toggle("Snap to Points", isOn: $model.settings.snapToPoints)
            Toggle("Snap to Intersections", isOn: $model.settings.snapToIntersections)
            Toggle("Snap to Grid", isOn: $model.settings.snap)
            Toggle("Smart Guides", isOn: $model.settings.smartGuides)

            Picker("Angle Snap", selection: $model.settings.angleSnap) {
                ForEach(CanvasSettings.angleSnapChoices, id: \.self) { angle in
                    Text(verbatim: angle == 0 ? String(localized: "Off") : "\(Int(angle))°")
                        .tag(angle)
                }
            }

            Divider()

            Button("Canvas Settings…") {
                NotificationCenter.default.post(name: .openSettingsCanvas, object: nil)
                openSettings()
            }
        } label: {
            Label(model.settings.grid ? "Grid" : "Grid Off",
                  systemImage: "squareshape.split.2x2")
                .labelStyle(.iconOnly)
        }
        .help("Grid, axes and snapping options")
    }

    /// Shares the sketch as a lazily rendered PDF, SVG or PNG.
    var shareMenu: some View {
        let name = SketchExporter.suggestedName(for: model)
        return Menu {
            ShareLink(item: SketchPDFShare(document: model.document, name: name),
                      preview: SharePreview("\(name).pdf")) {
                Label("PDF", systemImage: "doc.richtext")
            }
            ShareLink(item: SketchSVGShare(document: model.document, name: name),
                      preview: SharePreview("\(name).svg")) {
                Label("SVG", systemImage: "scribble")
            }
            ShareLink(item: SketchPNGShare(document: model.document, name: name),
                      preview: SharePreview("\(name).png")) {
                Label("PNG", systemImage: "photo")
            }
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
                .labelStyle(.iconOnly)
        }
        .help("Share the sketch as PDF, SVG or PNG")
    }

    var constructMenu: some View {
        Menu {
            constructCommandMenu(for: model)
        } label: {
            Label("Construct", systemImage: "hammer")
                .labelStyle(.iconOnly)
        }
        .help("Construct objects from the selection")
    }

    var measureMenu: some View {
        Menu {
            measureCommandMenu(for: model)
        } label: {
            Label("Measure", systemImage: "ruler")
                .labelStyle(.iconOnly)
        }
        .help("Measure the selection")
    }
}

/// The toolbar zoom menu. A view of its own so only this control re-renders
/// when the viewport is panned or zoomed; the window body no longer observes
/// the viewport.
struct ZoomMenuButton: View {
    let model: SketchModel

    var body: some View {
        // Reading zoomRevision ties this control to zoom changes only; panning
        // leaves the toolbar alone because the percentage does not change.
        let _ = model.zoomRevision
        let percent = model.viewport.scale / SketchMetrics.pixelsPerCentimetre * 100
        Menu {
            Button("Zoom In") { model.zoom(by: 1.19) }
            Button("Zoom Out") { model.zoom(by: 0.84) }
            Divider()
            ForEach(SketchMetrics.zoomPresetFactors, id: \.self) { factor in
                zoomPresetButton(factor)
            }
            Divider()
            Button("Fit Sketch") { model.fitCanvas(size: model.canvasSize) }
            Button("Zoom to Selection") { model.zoomToSelection(size: model.canvasSize) }
                .disabled(model.selection.isEmpty)
            Divider()
            Button("Center Origin") { model.centerOrigin() }
        } label: {
            Label {
                Text(verbatim: zoomPercent(percent))
            } icon: {
                Image(systemName: "magnifyingglass")
            }
            .labelStyle(.titleAndIcon)
        }
        .help("Zoom")
    }

    /// One zoom preset row: the percentage label, ticked when the view is at
    /// that zoom. The scale comes from `SketchMetrics.zoomScale(forFactor:)`,
    /// so the label and the zoom it applies always agree.
    private func zoomPresetButton(_ factor: Double) -> some View {
        let value = SketchMetrics.zoomScale(forFactor: factor)
        let title = zoomPercent(factor * 100)
        let isCurrent = abs(model.viewport.scale - value) < 0.0001
        return Button {
            model.setZoom(value)
        } label: {
            if isCurrent {
                Label {
                    Text(verbatim: title)
                } icon: {
                    Image(systemName: "checkmark")
                }
            } else {
                Text(verbatim: title)
            }
        }
    }

    /// Formats a zoom preset for the current locale, so languages that place a
    /// space before the percent sign still read correctly.
    private func zoomPercent(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(0)))
    }
}

/// Draws a tool's custom artwork when it has an asset, otherwise its SF Symbol.
struct ToolIcon: View {
    let tool: SketchTool
    /// An optional square box, in points, to fit the custom artwork into. A nil
    /// size keeps the artwork's drawn size, which is how the tool strip shows
    /// it: the point ring is drawn at 8 pt and the diagonal segment and ray at
    /// 19 pt, so scaling them all to one box would thicken the ring's stroke.
    var size: CGFloat? = nil

    var body: some View {
        if let assetName = tool.assetName {
            if let size {
                Image(assetName)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            } else {
                Image(assetName)
                    .renderingMode(.template)
                    .accessibilityHidden(true)
            }
        } else {
            Image(systemName: tool.symbol)
        }
    }
}

#Preview("Zoom menu") {
    ZoomMenuButton(model: SketchModel.sample())
        .padding(24)
}

#Preview("Toolbar menus") {
    let view = ContentView(model: SketchModel.sample())
    VStack(alignment: .leading, spacing: 16) {
        view.constructMenu
        view.measureMenu
        view.gridMenu
        view.shareMenu
    }
    .padding(24)
}
