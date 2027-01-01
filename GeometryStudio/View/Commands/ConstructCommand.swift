// Construct menu and palette table: the construction commands.

import SwiftUI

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
                       shortcut: shortcut?.display ?? "",
                       isEnabled: isAvailable(in: model)) {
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
