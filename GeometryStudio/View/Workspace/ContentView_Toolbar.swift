// Toolbar, menus, palette overlay and export toast.

import SwiftUI
import AppKit
import Combine

/// The six high-frequency tools shown in the centered default strip.
private let primaryTools: [SketchTool] = [.select, .pan, .point, .segment, .line, .circle]
/// Secondary tools in the More Tools menu, and hidden individually
/// customizable items so Customize Toolbar can add them back.
private let overflowTools: [SketchTool] = [.ray, .polygon, .angle, .text]

extension ContentView {

    @ToolbarContentBuilder
    var toolbarContent: some CustomizableToolbarContent {
        historyToolbarContent
        toolsToolbarContent

        ToolbarItem(id: "zoom", placement: .primaryAction, showsByDefault: true) {
            zoomMenu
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

    /// The centered tool strip: six primary toggles, the More Tools menu and
    /// hidden individual items for the secondary tools so Customize Toolbar can
    /// restore any of them.
    @ToolbarContentBuilder
    private var toolsToolbarContent: some CustomizableToolbarContent {
        ForEach(primaryTools) { tool in
            ToolbarItem(id: "tool.\(tool.rawValue)", placement: .principal, showsByDefault: true) {
                toolToggle(tool)
            }
        }

        ToolbarItem(id: "moreTools", placement: .principal, showsByDefault: true) {
            moreToolsMenu
        }
    }

    /// Builds one tool toggle whose highlight follows the active tool.
    private func toolToggle(_ tool: SketchTool) -> some View {
        Toggle(isOn: toolBinding(tool)) {
            Label(tool.title, systemImage: tool.symbol)
        }
        .toggleStyle(.button)
        .help("\(tool.title) (\(String(tool.shortcut.character)))")
        // Toolbar content caches its selected look; rebuild it when the
        // active tool changes so the highlight follows the model.
        .id(model.tool)
    }

    /// Lists the secondary drawing tools; the label shows the active secondary
    /// tool's symbol when one is selected.
    private var moreToolsMenu: some View {
        let active = overflowTools.contains(model.tool) ? model.tool : nil
        return Menu {
            ForEach(overflowTools) { tool in
                Button {
                    model.tool = tool
                } label: {
                    Label {
                        Text(verbatim: tool.title)
                    } icon: {
                        Image(systemName: tool.symbol)
                    }
                }
            }
        } label: {
            Label {
                Text(verbatim: active?.title ?? String(localized: "More Tools"))
            } icon: {
                Image(systemName: active?.symbol ?? "ellipsis.circle")
            }
        }
        .help(Text(verbatim: String(localized: "More Tools")))
        .id(model.tool)
    }

    /// One compact zoom menu showing the current percentage, with zoom steps,
    /// presets, fit/selection and Center Origin inside it.
    private var zoomMenu: some View {
        let percent = model.settings.scale / SketchMetrics.pixelsPerCentimetre * 100
        return Menu {
            Button("Zoom In") { model.zoom(by: 1.19) }
            Button("Zoom Out") { model.zoom(by: 0.84) }
            Divider()
            Button(zoomPercent(50)) { model.setZoom(31) }
            Button(zoomPercent(75)) { model.setZoom(46.5) }
            Button(zoomPercent(100)) { model.setZoom(SketchMetrics.pixelsPerCentimetre) }
            Button(zoomPercent(150)) { model.setZoom(93) }
            Button(zoomPercent(200)) { model.setZoom(124) }
            Divider()
            Button("Fit Sketch") { model.fitCanvas(size: model.canvasSize) }
            Button("Zoom to Selection") { model.zoomToSelection(size: model.canvasSize) }
                .disabled(model.selection.isEmpty)
            Button("Actual Size") { model.setZoom(SketchMetrics.pixelsPerCentimetre) }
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
                Image(systemName: notice.url == nil
                      ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(notice.url == nil ? .orange : .green)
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
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
        } label: {
            Label(model.settings.grid ? "Grid" : "Grid Off",
                  systemImage: "squareshape.split.2x2")
                .labelStyle(.iconOnly)
        }
        .help("Grid, axes and snapping options")
    }

    /// Shares the sketch as a lazily rendered PDF or PNG.
    var shareMenu: some View {
        let name = SketchExporter.suggestedName(for: model)
        return Menu {
            ShareLink(item: SketchPDFShare(document: model.document, name: name),
                      preview: SharePreview("\(name).pdf")) {
                Label("PDF", systemImage: "doc.richtext")
            }
            ShareLink(item: SketchPNGShare(document: model.document, name: name),
                      preview: SharePreview("\(name).png")) {
                Label("PNG", systemImage: "photo")
            }
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
                .labelStyle(.iconOnly)
        }
        .help("Share the sketch as PDF or PNG")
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

    /// Formats a zoom preset for the current locale, so languages that place a
    /// space before the percent sign still read correctly.
    private func zoomPercent(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(0)))
    }
}

// MARK: - Shared command tables

/// One Construct item. Both the toolbar menu and the menu bar render from this
/// table so titles, actions and availability cannot drift apart.
enum ConstructCommand: String, CaseIterable, Identifiable {
    case midpoint
    case perpendicular
    case parallel
    case bisector
    case intersection
    case segment
    case circle
    case circleRadius
    case arcOnCircle
    case arcThroughPoints
    case polygon
    case pointOnPath
    case perpendicularBisector
    case tangents
    case radicalAxis
    case vector
    case vectorSum
    case vectorDifference
    case parameter
    case coordinateSystem
    case locus
    case constructionProtocol

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .midpoint:
            return String(localized: "Midpoint")
        case .perpendicular:
            return String(localized: "Perpendicular Line")
        case .parallel:
            return String(localized: "Parallel Line")
        case .bisector:
            return String(localized: "Angle Bisector")
        case .intersection:
            return String(localized: "Intersection")
        case .segment:
            return String(localized: "Segment")
        case .circle:
            return String(localized: "Circle by Center + Point")
        case .circleRadius:
            return String(localized: "Circle by Center + Radius…")
        case .arcOnCircle:
            return String(localized: "Arc on Circle")
        case .arcThroughPoints:
            return String(localized: "Arc Through 3 Points")
        case .polygon:
            return String(localized: "Polygon Interior")
        case .pointOnPath:
            return String(localized: "Point on Object")
        case .perpendicularBisector:
            return String(localized: "Perpendicular Bisector")
        case .tangents:
            return String(localized: "Tangents")
        case .radicalAxis:
            return String(localized: "Radical Axis")
        case .vector:
            return String(localized: "Vector")
        case .vectorSum:
            return String(localized: "Vector Sum")
        case .vectorDifference:
            return String(localized: "Vector Difference")
        case .parameter:
            return String(localized: "Parameter")
        case .coordinateSystem:
            return String(localized: "Coordinate System")
        case .locus:
            return String(localized: "Locus")
        case .constructionProtocol:
            return String(localized: "Construction Protocol…")
        }
    }

    var dividerBefore: Bool {
        switch self {
        case .segment, .perpendicularBisector, .locus, .constructionProtocol:
            return true
        default:
            return false
        }
    }

    /// Reports whether a command can run against the current selection.
    /// Each case reads its matching `canConstruct…` flag, while parameter, coordinate
    /// system and the protocol always qualify.
    @MainActor
    func isAvailable(in model: SketchModel) -> Bool {
        switch self {
        case .midpoint:
            return model.canConstructMidpoint
        case .perpendicular:
            return model.canConstructPerpendicular
        case .parallel:
            return model.canConstructParallel
        case .bisector:
            return model.canConstructBisector
        case .intersection:
            return model.canConstructIntersection
        case .segment:
            return model.canConstructSegment
        case .circle:
            return model.canConstructCircle
        case .circleRadius:
            return model.canConstructCircleRadius
        case .arcOnCircle:
            return model.canConstructArcOnCircle
        case .arcThroughPoints:
            return model.canConstructArcThroughPoints
        case .polygon:
            return model.canConstructPolygon
        case .pointOnPath:
            return model.canConstructPointOnPath
        case .perpendicularBisector:
            return model.canConstructPerpendicularBisector
        case .tangents:
            return model.canConstructTangents
        case .radicalAxis:
            return model.canConstructRadicalAxis
        case .vector:
            return model.canConstructVector
        case .vectorSum, .vectorDifference:
            return model.canConstructVectorSum
        case .parameter, .coordinateSystem, .constructionProtocol:
            return true
        case .locus:
            return model.canConstructLocus
        }
    }

    /// Runs the command on the model. Radius and protocol post the notification
    /// that ContentView turns into a sheet; Coordinate System is drawn as a submenu.
    @MainActor
    func perform(on model: SketchModel) {
        switch self {
        case .midpoint:
            model.constructMidpoint()
        case .perpendicular:
            model.constructPerpendicular()
        case .parallel:
            model.constructParallel()
        case .bisector:
            model.constructBisector()
        case .intersection:
            model.constructIntersection()
        case .segment:
            model.constructSegment()
        case .circle:
            model.constructCircle()
        case .circleRadius:
            NotificationCenter.default.post(name: .openCircleRadius, object: nil)
        case .arcOnCircle:
            model.constructArcOnCircle()
        case .arcThroughPoints:
            model.constructArcThroughPoints()
        case .polygon:
            model.constructPolygon()
        case .pointOnPath:
            model.constructPointOnPath()
        case .perpendicularBisector:
            model.constructPerpendicularBisector()
        case .tangents:
            model.constructTangents()
        case .radicalAxis:
            model.constructRadicalAxis()
        case .vector:
            model.constructVector()
        case .vectorSum:
            model.constructVectorSum(subtract: false)
        case .vectorDifference:
            model.constructVectorSum(subtract: true)
        case .parameter:
            model.addParameter()
        case .coordinateSystem:
            break // Rendered as its own submenu.
        case .locus:
            model.constructLocus()
        case .constructionProtocol:
            NotificationCenter.default.post(name: .openProtocol, object: nil)
        }
    }
}

/// Builds the Construct menu items from the shared table: Coordinate System
/// becomes a submenu, Midpoint carries ⇧⌘M, and rows disable when the selection
/// cannot build them or there is no model.
@MainActor
@ViewBuilder
func constructCommandMenu(for model: SketchModel?) -> some View {
    ForEach(ConstructCommand.allCases) { command in
        if command.dividerBefore {
            Divider()
        }
        if command == .coordinateSystem {
            Menu("Coordinate System") {
                Button("Cartesian") { model?.constructCoordinateSystem(.cartesian) }
                Button("Polar") { model?.constructCoordinateSystem(.polar) }
            }
            .disabled(model == nil)
        } else if command == .midpoint {
            Button(command.title) {
                if let model {
                    command.perform(on: model)
                }
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            .disabled(model.map { !command.isAvailable(in: $0) } ?? true)
        } else {
            Button(command.title) {
                if let model {
                    command.perform(on: model)
                }
            }
            .disabled(model.map { !command.isAvailable(in: $0) } ?? true)
        }
    }
}

/// Builds the Measure menu items: Coordinates begins a new group, Measure All
/// and Calculate follow their own dividers, and rows disable when unavailable.
@MainActor
@ViewBuilder
func measureCommandMenu(for model: SketchModel?) -> some View {
    ForEach(MeasureKind.allCases) { kind in
        if kind == .coordinates {
            Divider()
        }
        Button(kind.title) {
            if let model {
                model.measure(kind)
            }
        }
        .disabled(model.map { !$0.canMeasure(kind) } ?? true)
    }
    Divider()
    Button("Measure All") { model?.measureAll() }
        .disabled(model.map { !$0.canMeasureSelection } ?? true)
    Divider()
    Button("Calculate…") {
        NotificationCenter.default.post(name: .openCalculation, object: nil)
    }
    .disabled(model == nil)
    Divider()
    Button("Measurement Table") { model?.addMeasurementTable() }
        .disabled(model.map { !$0.canAddMeasurementTable } ?? true)
}

#Preview("Toolbar menus") {
    let view = ContentView(model: SketchModel.sample(), presentsOnboarding: false)
    VStack(alignment: .leading, spacing: 16) {
        view.constructMenu
        view.measureMenu
        view.gridMenu
        view.shareMenu
    }
    .padding(24)
}
