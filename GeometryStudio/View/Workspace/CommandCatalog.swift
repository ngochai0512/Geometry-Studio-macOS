// The shared command table behind the command palette and the menu bar.

import SwiftUI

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
