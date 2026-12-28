// Object lookup, creation, labels and display names.

import SwiftUI

extension SketchModel {

    /// Finds the object's position with a linear scan; nil when it is not in the document.
    func index(of id: UUID) -> Int? {
        objects.firstIndex(where: { $0.id == id })
    }

    /// Returns the object with that identifier, or nil when it has been deleted.
    func objectByID(_ id: UUID) -> SketchObject? {
        objects.first(where: { $0.id == id })
    }

    /// Returns the objects back to front in draw order, cached by
    /// `objectsRevision`, so panning and other redraws of an unchanged sketch
    /// reuse the sorted order instead of sorting every frame. A caller that
    /// draws many layers passes the result on instead of sorting per layer.
    var objectsInDrawOrder: [SketchObject] {
        if cachedDrawOrderRevision == objectsRevision {
            return cachedDrawOrder
        }
        let sorted = objects.sorted { $0.order < $1.order }
        cachedDrawOrder = sorted
        cachedDrawOrderRevision = objectsRevision
        return sorted
    }

    /// Builds the default style for a new object, taking its colour from the appearance
    /// family for that kind and leaving the rest at `ObjectStyle` defaults. Graphs take
    /// their own thickness and dash so plotted curves can read as a separate family.
    func defaultObjectStyle(for kind: ObjectKind) -> ObjectStyle {
        defaultObjectStyle(for: kind, appearance: AppPreferences.appearance())
    }

    /// Reports whether a kind is drawn as a graph: a function plot or one of its
    /// derivative, tangent, integral or table features.
    func isGraphKind(_ kind: ObjectKind) -> Bool {
        switch kind {
        case .functionPlot, .graph:
            return true
        default:
            return false
        }
    }

    /// Builds the default style from an explicit appearance, so the rule can be
    /// tested without touching the stored defaults.
    func defaultObjectStyle(for kind: ObjectKind,
                            appearance: AppearancePreferences) -> ObjectStyle {
        var style = ObjectStyle()
        if let family = AppearanceFamily.family(for: kind) {
            style.color = appearance.color(for: family)
            if family == .point {
                style.pointShape = appearance.pointShape
            }
            // Plots, derivatives and tangents share the graph line defaults.
            if isGraphKind(kind) {
                style.lineWidth = appearance.graphLineWidth
                style.dash = appearance.graphDash
            }
        }
        return style
    }

    /// Restyles every graph in the document to the given thickness and dash, in
    /// one undoable step. Called when the graph defaults change, so the open
    /// sketch follows the setting instead of waiting for the next new graph.
    func applyGraphStyle(lineWidth: Double, dash: DashStyle) {
        var updated = objects
        var changed = false
        for index in updated.indices where isGraphKind(updated[index].kind) {
            guard updated[index].style.lineWidth != lineWidth
                || updated[index].style.dash != dash else {
                continue
            }
            updated[index].style.lineWidth = lineWidth
            updated[index].style.dash = dash
            changed = true
        }
        guard changed else {
            return
        }
        // Checkpoint before the write so one undo takes the whole restyle back.
        checkpoint(String(localized: "Change Graph Style"), coalescing: "graph-style")
        objects = updated
        statusMessage = Strings.Status.graphStyleUpdated
    }

    /// Restyles every point-like object in the document to `shape`, in one
    /// undoable step. Called when the point-shape default changes, so the open
    /// sketch follows the setting instead of waiting for the next new point.
    func applyPointShape(_ shape: PointShape) {
        var updated = objects
        var changed = false
        for index in updated.indices
        where AppearanceFamily.family(for: updated[index].kind) == .point {
            guard updated[index].style.pointShape != shape else {
                continue
            }
            updated[index].style.pointShape = shape
            changed = true
        }
        guard changed else {
            return
        }
        checkpoint(Strings.Undo.changePointShape, coalescing: "point-shape")
        objects = updated
        statusMessage = Strings.Status.pointShapeUpdated
    }

    /// Restyles every object in `family` to `color`, in one undoable step.
    /// Called when a family's default colour changes, so the open sketch follows
    /// the setting instead of waiting for the next new object.
    func applyFamilyColor(_ color: RGBA, for family: AppearanceFamily) {
        var updated = objects
        var changed = false
        for index in updated.indices
        where AppearanceFamily.family(for: updated[index].kind) == family {
            guard updated[index].style.color != color else {
                continue
            }
            updated[index].style.color = color
            changed = true
        }
        guard changed else {
            return
        }
        checkpoint(Strings.Undo.changeColor,
                   coalescing: "appearance-color-\(family.rawValue)")
        objects = updated
        statusMessage = Strings.Status.colorsUpdated
    }

    /// Makes an object of the given kind with its family's default style applied.
    func makeObject(kind: ObjectKind) -> SketchObject {
        var object = SketchObject(kind: kind)
        object.style = defaultObjectStyle(for: kind)
        return object
    }

    /// Adds an object and returns its identifier.
    /// Takes the label from the caller or the kind, appends last in draw order, and records
    /// an undo step unless silent.
    @discardableResult
    func add(kind: ObjectKind,
             label: String? = nil,
             kindLabel: String? = nil,
             position: Vec2? = nil,
             style: ObjectStyle? = nil,
             silent: Bool = false) -> UUID {
        // Record the undo step, named after the object when it has a name.
        if !silent {
            let name = label ?? kindLabel
            if let name, !name.isEmpty {
                checkpoint(String(format: String(localized: "Add %@"), name))
            } else {
                checkpoint(String(localized: "Add Object"))
            }
        }
        // Build the object with its label, position and stacking order.
        var object = makeObject(kind: kind)
        object.label = label ?? kindLabel ?? autoLabel(for: kind)
        object.position = position
        if let style {
            object.style = style
        }
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.showLabel = isLabelWorthy(kind)
        // Append it to the document and hand back the new identifier.
        objects.append(object)
        return object.id
    }

    /// Whether a new object of this kind shows its label by default: points, annotations,
    /// parameters and value tables do; shapes wait for the inspector.
    func isLabelWorthy(_ kind: ObjectKind) -> Bool {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return true
        case .caption, .measurement, .calculation, .angle, .table:
            return true
        case .parameter:
            return true
        case .graph(.table):
            return true
        default:
            return false
        }
    }

    /// The name a new point-like object receives: the next free letter when
    /// automatic naming is on, otherwise an empty name to fill in later.
    func labelForNewPoint() -> String {
        settings.autoNamePoints ? nextPointLabel() : ""
    }

    /// The default label for a new kind: points follow `labelForNewPoint`, other
    /// kinds start empty.
    func autoLabel(for kind: ObjectKind) -> String {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return labelForNewPoint()
        default:
            return ""
        }
    }

    /// The first free point letter from A to Z, falling back to A1, B1 and so on.
    func nextPointLabel() -> String {
        let used = Set(objects.filter { $0.isPointLike }.map(\.label))
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        for letter in letters {
            let s = String(letter)
            if !used.contains(s) {
                return s
            }
        }
        var i = 1
        while true {
            for letter in letters {
                let s = "\(letter)\(i)"
                if !used.contains(s) {
                    return s
                }
            }
            i += 1
        }
    }

    /// Returns an angle's label without the legacy "m∠" measurement prefix.
    func angleLabelText(_ label: String) -> String {
        label.hasPrefix("m∠") ? String(label.dropFirst(2)) : label
    }

    /// The object's own name without its kind: its label, or the name the evaluator derives
    /// from its endpoints, falling back to the full display name when it has none.
    func shortName(for object: SketchObject) -> String {
        if !object.label.isEmpty {
            if case .angle = object.kind {
                return angleLabelText(object.label)
            }
            return object.label
        }
        let name = evaluator().name(of: object.id)
        return name.isEmpty ? displayName(for: object) : name
    }

    /// Joins a path's kind with its endpoints' labels, dropping the suffix when
    /// neither endpoint is named.
    private func pathDisplayName(_ kind: String, _ a: UUID, _ b: UUID) -> String {
        let names = (objectByID(a)?.label ?? "") + (objectByID(b)?.label ?? "")
        return names.isEmpty ? kind : "\(kind) \(names)"
    }

    /// The object's full name with its kind, for menus and the inspector: "Point A",
    /// "Segment AB", and a wording per remaining kind.
    func displayName(for object: SketchObject) -> String {
        switch object.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return object.label.isEmpty
                ? String(localized: "Point")
                : String(format: String(localized: "Point %@"), object.label)
        case .segment(let a, let b):
            return pathDisplayName(String(localized: "Segment"), a, b)
        case .ray(let a, let b):
            return pathDisplayName(String(localized: "Ray"), a, b)
        case .line(let a, let b):
            return pathDisplayName(String(localized: "Line"), a, b)
        case .perpendicular:
            return String(localized: "Perpendicular")
        case .parallel:
            return String(localized: "Parallel")
        case .angleBisector:
            return String(localized: "Angle Bisector")
        case .circle, .circleRadius:
            return String(localized: "Circle")
        case .arcOnCircle, .arcThroughPoints:
            return String(localized: "Arc")
        case .polygon:
            return String(localized: "Polygon")
        case .angle:
            let label = angleLabelText(object.label)
            return label.isEmpty
                ? String(localized: "Angle")
                : String(format: String(localized: "Angle %@"), label)
        case .measurement(let kind, _):
            return object.label.isEmpty ? kind.title : "\(kind.title) \(object.label)"
        case .calculation:
            return String(localized: "Calculation")
        case .caption:
            return String(localized: "Text")
        case .functionPlot:
            return String(localized: "Function Plot")
        case .transformed:
            return String(localized: "Transformed Image")
        case .locus:
            return String(localized: "Locus")
        case .parameter:
            return String(localized: "Parameter")
        case .table:
            return object.label.isEmpty
                ? String(localized: "Table")
                : String(format: String(localized: "Table %@"), object.label)
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector:
                return String(localized: "Perpendicular Bisector")
            case .tangentPointToCircle, .tangentCircleToCircle:
                return String(localized: "Tangent")
            case .radicalAxis:
                return String(localized: "Radical Axis")
            }
        case .vector(let kind):
            switch kind {
            case .fromPoints:
                return String(localized: "Vector")
            case .sum(_, _, let subtract):
                return subtract
                    ? String(localized: "Vector Difference")
                    : String(localized: "Vector Sum")
            }
        case .coordinateSystem(let kind, _, _, _):
            return String(format: String(localized: "%@ coordinate system"), kind.title)
        case .graph(let feature):
            switch feature {
            case .derivative:
                return String(localized: "Derivative Plot")
            case .integral:
                return String(localized: "Integral")
            case .tangent:
                return String(localized: "Tangent")
            case .table:
                return String(localized: "Value Table")
            }
        }
    }

    /// The SF Symbol used for this kind in menus and the inspector.
    func symbol(for object: SketchObject) -> String {
        switch object.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return "circle.fill"
        case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector:
            return "line.diagonal"
        case .circle, .circleRadius:
            return "circle"
        case .arcOnCircle, .arcThroughPoints:
            return "circle.dotted"
        case .polygon:
            return "pentagon"
        case .angle:
            return "angle"
        case .measurement, .calculation:
            return "ruler"
        case .caption:
            return "textformat"
        case .functionPlot:
            return "function"
        case .transformed:
            return "arrow.triangle.2.circlepath"
        case .locus:
            return "scribble"
        case .parameter:
            return "slider.horizontal.3"
        case .table:
            return "tablecells"
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector:
                return "line.diagonal"
            case .tangentPointToCircle, .tangentCircleToCircle:
                return "line.diagonal.arrow"
            case .radicalAxis:
                return "line.diagonal"
            }
        case .vector:
            return "arrow.right"
        case .coordinateSystem(let kind, _, _, _):
            return kind == .polar ? "circle.grid.cross" : "grid"
        case .graph(let feature):
            switch feature {
            case .derivative:
                return "function"
            case .integral:
                return "square.split.bottomrightquarter"
            case .tangent:
                return "line.diagonal"
            case .table:
                return "tablecells"
            }
        }
    }
}
