// The shared command table behind the command palette and the menu bar.

import SwiftUI

/// A keyboard shortcut shown beside a command: the key and its modifiers.
struct CommandShortcut: Equatable {
    /// The character the shortcut is bound to, lowercase for letters.
    let key: Character
    /// The modifier keys held with `key`.
    let modifiers: EventModifiers

    /// The glyph string the palette and help show, e.g. "⇧⌘Z".
    var display: String {
        var text = ""
        if modifiers.contains(.control) {
            text += "⌃"
        }
        if modifiers.contains(.option) {
            text += "⌥"
        }
        if modifiers.contains(.shift) {
            text += "⇧"
        }
        if modifiers.contains(.command) {
            text += "⌘"
        }
        return text + String(key).uppercased()
    }
}

/// The palette groups, in the order they read in the command palette.
enum CommandCategory: String, CaseIterable, Identifiable {
    case edit
    case construct
    case measure
    case graph
    case view

    var id: String {
        rawValue
    }

    /// The localized heading shown as the group's title.
    var title: String {
        switch self {
        case .edit:
            return String(localized: "Edit")
        case .construct:
            return String(localized: "Construct")
        case .measure:
            return String(localized: "Measure")
        case .graph:
            return String(localized: "Graph")
        case .view:
            return String(localized: "View")
        }
    }
}

/// One command palette entry. `id` is the stable command id used for recents;
/// `title`, `category` and `shortcut` are already localized display text.
struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let category: String
    let symbol: String
    var shortcut: String = ""
    var action: () -> Void
}

/// Commands that are not constructions or measurements: editing, graph tools,
/// measurement extras, view actions and sheet openers. The command palette
/// builds its rows from this table, and the menu bar reads the same titles,
/// symbols, shortcuts and actions, so the two cannot drift apart and every
/// title is localized in one place.
enum SketchCommand: String, CaseIterable, Identifiable {
    // Edit
    case duplicate
    case group
    case ungroup
    case cut
    case copy
    case paste
    case pasteInPlace
    case toggleLock
    case sendToBack
    case bringToFront
    case undo
    case redo
    case undoHistory
    // Construct extras
    case addCaption
    case customTools
    // Measure extras
    case measureAll
    case calculate
    case measurementTable
    // Graph
    case plotFunction
    case plotDerivative
    case shadeIntegral
    case tangentAt
    case valueTable
    case findRoots
    case findIntersections
    // View
    case scriptView
    case zoomIn
    case zoomOut
    case zoomToSelection
    case actualSize
    case fitSketch
    case centerOrigin
    case toggleGrid
    case toggleAxes
    case toggleGridSnapping
    case togglePointSnapping
    case toggleIntersectionSnapping
    case toggleInspector

    var id: String {
        rawValue
    }

    /// The palette group this command belongs to.
    var category: CommandCategory {
        switch self {
        case .duplicate, .group, .ungroup, .cut, .copy, .paste, .pasteInPlace,
             .toggleLock, .sendToBack, .bringToFront, .undo, .redo, .undoHistory:
            return .edit
        case .addCaption, .customTools:
            return .construct
        case .measureAll, .calculate, .measurementTable:
            return .measure
        case .plotFunction, .plotDerivative, .shadeIntegral, .tangentAt,
             .valueTable, .findRoots, .findIntersections:
            return .graph
        case .scriptView, .zoomIn, .zoomOut, .zoomToSelection, .actualSize,
             .fitSketch, .centerOrigin, .toggleGrid, .toggleAxes,
             .toggleGridSnapping, .togglePointSnapping,
             .toggleIntersectionSnapping, .toggleInspector:
            return .view
        }
    }

    /// The localized menu and palette title.
    var title: String {
        switch self {
        case .duplicate:
            return String(localized: "Duplicate")
        case .group:
            return String(localized: "Group")
        case .ungroup:
            return String(localized: "Ungroup")
        case .cut:
            return String(localized: "Cut")
        case .copy:
            return String(localized: "Copy")
        case .paste:
            return String(localized: "Paste")
        case .pasteInPlace:
            return String(localized: "Paste in Place")
        case .toggleLock:
            return String(localized: "Lock or Unlock Selection")
        case .sendToBack:
            return String(localized: "Send to Back")
        case .bringToFront:
            return String(localized: "Bring to Front")
        case .undo:
            return String(localized: "Undo")
        case .redo:
            return String(localized: "Redo")
        case .undoHistory:
            return String(localized: "Undo History…")
        case .addCaption:
            return String(localized: "Add Caption")
        case .customTools:
            return String(localized: "Custom Tools…")
        case .measureAll:
            return String(localized: "Measure All")
        case .calculate:
            return String(localized: "Calculate…")
        case .measurementTable:
            return String(localized: "Measurement Table")
        case .plotFunction:
            return String(localized: "Plot Function…")
        case .plotDerivative:
            return String(localized: "Plot Derivative")
        case .shadeIntegral:
            return String(localized: "Shade Integral")
        case .tangentAt:
            return String(localized: "Tangent at x")
        case .valueTable:
            return String(localized: "Value Table")
        case .findRoots:
            return String(localized: "Find Roots")
        case .findIntersections:
            return String(localized: "Find Intersections")
        case .scriptView:
            return String(localized: "Script View")
        case .zoomIn:
            return String(localized: "Zoom In")
        case .zoomOut:
            return String(localized: "Zoom Out")
        case .zoomToSelection:
            return String(localized: "Zoom to Selection")
        case .actualSize:
            return String(localized: "Actual Size")
        case .fitSketch:
            return String(localized: "Fit Sketch")
        case .centerOrigin:
            return String(localized: "Center Origin")
        case .toggleGrid:
            return String(localized: "Toggle Grid")
        case .toggleAxes:
            return String(localized: "Toggle Axes")
        case .toggleGridSnapping:
            return String(localized: "Toggle Grid Snapping")
        case .togglePointSnapping:
            return String(localized: "Toggle Point Snapping")
        case .toggleIntersectionSnapping:
            return String(localized: "Toggle Intersection Snapping")
        case .toggleInspector:
            return String(localized: "Toggle Inspector")
        }
    }

    /// The SF Symbol shown beside the command in the palette.
    var symbol: String {
        switch self {
        case .duplicate:
            return "plus.square.on.square"
        case .group:
            return "square.on.square.dashed"
        case .ungroup:
            return "square.dashed"
        case .cut:
            return "scissors"
        case .copy:
            return "doc.on.doc"
        case .paste, .pasteInPlace:
            return "doc.on.clipboard"
        case .toggleLock:
            return "lock"
        case .sendToBack:
            return "chevron.down.square"
        case .bringToFront:
            return "chevron.up.square"
        case .undo:
            return "arrow.uturn.backward"
        case .redo:
            return "arrow.uturn.forward"
        case .undoHistory:
            return "clock.arrow.circlepath"
        case .addCaption:
            return "text.badge.plus"
        case .customTools:
            return "hammer"
        case .measureAll:
            return "ruler.fill"
        case .calculate:
            return "function"
        case .measurementTable:
            return "tablecells"
        case .plotFunction, .plotDerivative:
            return "function"
        case .shadeIntegral:
            return "square.split.bottomrightquarter"
        case .tangentAt:
            return "line.diagonal"
        case .valueTable:
            return "tablecells"
        case .findRoots:
            return "xmark.circle"
        case .findIntersections:
            return "circle.circle"
        case .scriptView:
            return "chevron.left.forwardslash.chevron.right"
        case .zoomIn:
            return "plus.magnifyingglass"
        case .zoomOut:
            return "minus.magnifyingglass"
        case .zoomToSelection:
            return "arrow.up.left.and.arrow.down.right"
        case .actualSize:
            return "1.magnifyingglass"
        case .fitSketch:
            return "arrow.up.left.and.arrow.down.right"
        case .centerOrigin:
            return "scope"
        case .toggleGrid:
            return "squareshape.split.2x2"
        case .toggleAxes:
            return "chart.xyaxis.line"
        case .toggleGridSnapping:
            return "grid.circle"
        case .togglePointSnapping:
            return "scope"
        case .toggleIntersectionSnapping:
            return "circle.circle"
        case .toggleInspector:
            return "sidebar.right"
        }
    }

    /// The shortcut bound in the menu bar, or nil for commands without one.
    var shortcut: CommandShortcut? {
        switch self {
        case .duplicate:
            return CommandShortcut(key: "d", modifiers: .command)
        case .group:
            return CommandShortcut(key: "g", modifiers: .command)
        case .ungroup:
            return CommandShortcut(key: "g", modifiers: [.command, .shift])
        case .cut:
            return CommandShortcut(key: "x", modifiers: .command)
        case .copy:
            return CommandShortcut(key: "c", modifiers: .command)
        case .paste:
            return CommandShortcut(key: "v", modifiers: .command)
        case .pasteInPlace:
            return CommandShortcut(key: "v", modifiers: [.command, .shift])
        case .undo:
            return CommandShortcut(key: "z", modifiers: .command)
        case .redo:
            return CommandShortcut(key: "z", modifiers: [.command, .shift])
        case .undoHistory:
            return CommandShortcut(key: "z", modifiers: [.command, .option])
        case .scriptView:
            return CommandShortcut(key: "s", modifiers: [.command, .option])
        case .zoomIn:
            return CommandShortcut(key: "+", modifiers: .command)
        case .zoomOut:
            return CommandShortcut(key: "-", modifiers: .command)
        case .zoomToSelection:
            return CommandShortcut(key: "0", modifiers: [.command, .shift])
        case .actualSize:
            return CommandShortcut(key: "0", modifiers: .command)
        case .fitSketch:
            return CommandShortcut(key: "f", modifiers: [.command, .shift])
        case .toggleInspector:
            return CommandShortcut(key: "i", modifiers: [.command, .option])
        default:
            return nil
        }
    }

    /// Reports whether the command can run against the current sketch.
    @MainActor
    func isAvailable(in model: SketchModel?) -> Bool {
        guard let model else {
            return false
        }
        switch self {
        case .duplicate, .toggleLock, .sendToBack, .bringToFront:
            return !model.selection.isEmpty
        case .group:
            return model.canGroupSelection
        case .ungroup:
            return model.canUngroupSelection
        case .cut, .copy:
            return !model.selection.isEmpty
        case .paste, .pasteInPlace:
            return model.canPasteObjects
        case .undo:
            return model.canUndo
        case .redo:
            return model.canRedo
        case .zoomToSelection:
            return !model.selection.isEmpty
        case .measureAll:
            return model.canMeasureSelection
        case .measurementTable:
            return model.canAddMeasurementTable
        case .plotDerivative, .shadeIntegral, .tangentAt, .valueTable,
             .findRoots, .findIntersections:
            return model.canPlotFromFunction
        case .undoHistory, .addCaption, .customTools, .calculate, .plotFunction,
             .scriptView, .zoomIn, .zoomOut, .actualSize, .fitSketch,
             .centerOrigin, .toggleGrid, .toggleAxes, .toggleGridSnapping,
             .togglePointSnapping, .toggleIntersectionSnapping, .toggleInspector:
            return true
        }
    }

    /// Runs the command against the active sketch, posting the notification that
    /// opens a sheet where the command needs one.
    @MainActor
    func perform(on model: SketchModel?) {
        guard let model else {
            return
        }
        switch self {
        case .duplicate:
            model.duplicateSelection()
        case .group:
            model.groupSelection()
        case .ungroup:
            model.ungroupSelection()
        case .cut:
            model.cutSelection()
        case .copy:
            model.copySelection()
        case .paste:
            model.pasteObjects()
        case .pasteInPlace:
            model.pasteObjects(inPlace: true)
        case .toggleLock:
            model.toggleLockSelection()
        case .sendToBack:
            model.sendSelectionToBack()
        case .bringToFront:
            model.bringSelectionToFront()
        case .undo:
            model.undo()
        case .redo:
            model.redo()
        case .undoHistory:
            NotificationCenter.default.post(name: .openUndoHistory, object: model)
        case .addCaption:
            NotificationCenter.default.post(name: .openTextAnnotation, object: model)
        case .customTools:
            NotificationCenter.default.post(name: .openCustomTools, object: model)
        case .measureAll:
            model.measureAll()
        case .calculate:
            NotificationCenter.default.post(name: .openCalculation, object: model)
        case .measurementTable:
            model.addMeasurementTable()
        case .plotFunction:
            NotificationCenter.default.post(name: .openFunction, object: model)
        case .plotDerivative:
            model.addDerivativePlot()
        case .shadeIntegral:
            model.addIntegralPlot()
        case .tangentAt:
            model.addTangentAt()
        case .valueTable:
            model.addValueTable()
        case .findRoots:
            model.findFunctionRoots()
        case .findIntersections:
            model.findFunctionIntersections()
        case .scriptView:
            NotificationCenter.default.post(name: .openScript, object: model)
        case .zoomIn:
            model.zoom(by: 1.19)
        case .zoomOut:
            model.zoom(by: 0.84)
        case .zoomToSelection:
            model.zoomToSelection(size: model.canvasSize)
        case .actualSize:
            model.setZoom(SketchMetrics.pixelsPerCentimetre)
        case .fitSketch:
            model.fitCanvas(size: model.canvasSize)
        case .centerOrigin:
            model.centerOrigin()
        case .toggleGrid:
            model.settings.grid.toggle()
        case .toggleAxes:
            model.settings.axes.toggle()
        case .toggleGridSnapping:
            model.settings.snap.toggle()
        case .togglePointSnapping:
            model.settings.snapToPoints.toggle()
        case .toggleIntersectionSnapping:
            model.settings.snapToIntersections.toggle()
        case .toggleInspector:
            model.inspectorVisible.toggle()
        }
    }

    /// The commands in one palette group, in declaration order.
    static func commands(in category: CommandCategory) -> [SketchCommand] {
        allCases.filter { $0.category == category }
    }

    /// Makes a palette row for this command, bound to `model`.
    @MainActor
    func paletteCommand(for model: SketchModel) -> PaletteCommand {
        PaletteCommand(id: "command.\(rawValue)",
                       title: title,
                       category: category.title,
                       symbol: symbol,
                       shortcut: shortcut?.display ?? "") {
            perform(on: model)
        }
    }
}

/// The SF Symbol shown beside one measurement kind in the command palette.
extension MeasureKind {
    var symbol: String {
        switch self {
        case .distance, .length, .perimeter, .circumference:
            return "ruler"
        case .angle, .arcAngle, .polarDirection:
            return "angle"
        case .arcLength:
            return "circle.dotted"
        case .area:
            return "square.dashed"
        case .radius:
            return "circle"
        case .ratio:
            return "divide"
        case .coordinates, .abscissa, .ordinate, .polarDistance, .coordinateDistance:
            return "location"
        case .equation:
            return "function"
        case .slope:
            return "line.diagonal"
        }
    }
}

/// One Construct item. Both the toolbar menu, the menu bar and the command
/// palette render from this table, so titles, symbols, shortcuts, actions and
/// availability cannot drift apart.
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

    /// The localized menu and palette title.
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

    /// The SF Symbol shown beside the command in the palette.
    var symbol: String {
        switch self {
        case .midpoint:
            return "circle.dotted"
        case .perpendicular:
            return "arrow.up.and.line.horizontal.and.arrow.down"
        case .parallel:
            return "equal"
        case .bisector:
            return "angle"
        case .intersection:
            return "circle.circle"
        case .segment:
            return "line.diagonal"
        case .circle:
            return "circle"
        case .circleRadius:
            return "circle.dashed"
        case .arcOnCircle:
            return "circle.dotted"
        case .arcThroughPoints:
            return "circle.dashed"
        case .polygon:
            return "pentagon"
        case .pointOnPath:
            return "smallcircle.filled.circle"
        case .perpendicularBisector:
            return "line.diagonal"
        case .tangents:
            return "line.diagonal.arrow"
        case .radicalAxis:
            return "line.diagonal"
        case .vector:
            return "arrow.right"
        case .vectorSum:
            return "arrow.triangle.merge"
        case .vectorDifference:
            return "arrow.triangle.branch"
        case .parameter:
            return "slider.horizontal.3"
        case .coordinateSystem:
            return "grid"
        case .locus:
            return "scribble"
        case .constructionProtocol:
            return "list.number"
        }
    }

    /// The shortcut bound in the menu bar, or nil for commands without one.
    var shortcut: CommandShortcut? {
        switch self {
        case .midpoint:
            return CommandShortcut(key: "m", modifiers: [.command, .shift])
        default:
            return nil
        }
    }

    /// Whether the menu draws a separator above this row.
    var dividerBefore: Bool {
        switch self {
        case .segment, .perpendicularBisector, .locus, .constructionProtocol:
            return true
        default:
            return false
        }
    }

    /// Reports whether a command can run against the current selection.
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
    /// that the sketch's window turns into a sheet; Coordinate System is drawn
    /// as a submenu of the menu.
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
            NotificationCenter.default.post(name: .openCircleRadius, object: model)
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
            NotificationCenter.default.post(name: .openProtocol, object: model)
        }
    }

    /// Makes a palette row for this construction, bound to `model`.
    @MainActor
    func paletteCommand(for model: SketchModel) -> PaletteCommand {
        PaletteCommand(id: "construct.\(rawValue)",
                       title: title,
                       category: CommandCategory.construct.title,
                       symbol: symbol,
                       shortcut: shortcut?.display ?? "") {
            perform(on: model)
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
        } else if let shortcut = command.shortcut {
            Button(command.title) {
                if let model {
                    command.perform(on: model)
                }
            }
            .keyboardShortcut(KeyEquivalent(shortcut.key), modifiers: shortcut.modifiers)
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

/// Builds the Measure menu items from `MeasureKind` and the shared command
/// table: Coordinates begins a new group, Measure All, Calculate and Measurement
/// Table follow their own dividers, and rows disable when unavailable.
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
    Button(SketchCommand.measureAll.title) {
        SketchCommand.measureAll.perform(on: model)
    }
    .disabled(!SketchCommand.measureAll.isAvailable(in: model))
    Divider()
    Button(SketchCommand.calculate.title) {
        SketchCommand.calculate.perform(on: model)
    }
    .disabled(!SketchCommand.calculate.isAvailable(in: model))
    Divider()
    Button(SketchCommand.measurementTable.title) {
        SketchCommand.measurementTable.perform(on: model)
    }
    .disabled(!SketchCommand.measurementTable.isAvailable(in: model))
}
