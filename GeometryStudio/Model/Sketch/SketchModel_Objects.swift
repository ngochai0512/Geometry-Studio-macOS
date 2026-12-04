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

    /// Builds the default style for a new object, taking its colour from the appearance
    /// family for that kind and leaving the rest at `ObjectStyle` defaults.
    func defaultObjectStyle(for kind: ObjectKind) -> ObjectStyle {
        var style = ObjectStyle()
        if let family = AppearanceFamily.family(for: kind) {
            let appearance = AppPreferences.appearance()
            style.color = appearance.color(for: family)
            if family == .point {
                style.pointShape = appearance.pointShape
            }
        }
        return style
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
                checkpoint("Add \(name)")
            } else {
                checkpoint("Add Object")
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
        case .caption, .measurement, .calculation, .angle:
            return true
        case .parameter:
            return true
        case .graph(.table):
            return true
        default:
            return false
        }
    }

    /// The default label for a new kind: points take the next free letter, other kinds
    /// start empty.
    func autoLabel(for kind: ObjectKind) -> String {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return nextPointLabel()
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
    /// from its endpoints. Legacy angle labels lose their "m∠" prefix.
    func shortName(for object: SketchObject) -> String {
        if !object.label.isEmpty {
            if case .angle = object.kind {
                return angleLabelText(object.label)
            }
            return object.label
        }
        let e = evaluator()
        return e.name(of: object.id)
    }

    /// The object's full name with its kind, for menus and the inspector: "Point A",
    /// "Segment AB", and a wording per remaining kind.
    func displayName(for object: SketchObject) -> String {
        switch object.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return object.label.isEmpty ? "Point" : "Point \(object.label)"
        case .segment(let a, let b):
            return "Segment \(objectByID(a)?.label ?? "")\(objectByID(b)?.label ?? "")"
        case .ray(let a, let b):
            return "Ray \(objectByID(a)?.label ?? "")\(objectByID(b)?.label ?? "")"
        case .line(let a, let b):
            return "Line \(objectByID(a)?.label ?? "")\(objectByID(b)?.label ?? "")"
        case .perpendicular:
            return "Perpendicular"
        case .parallel:
            return "Parallel"
        case .angleBisector:
            return "Angle Bisector"
        case .circle, .circleRadius:
            return "Circle"
        case .arcOnCircle, .arcThroughPoints:
            return "Arc"
        case .polygon:
            return "Polygon"
        case .angle:
            let label = angleLabelText(object.label)
            return label.isEmpty ? "Angle" : "Angle \(label)"
        case .measurement(let kind, _):
            return "\(kind.title) \(object.label)"
        case .calculation:
            return "Calculation"
        case .caption:
            return "Text"
        case .functionPlot:
            return "Function Plot"
        case .transformed:
            return "Transformed Image"
        case .locus:
            return "Locus"
        case .parameter:
            return "Parameter"
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector:
                return "Perpendicular Bisector"
            case .tangentPointToCircle, .tangentCircleToCircle:
                return "Tangent"
            case .radicalAxis:
                return "Radical Axis"
            }
        case .vector(let kind):
            switch kind {
            case .fromPoints:
                return "Vector"
            case .sum(_, _, let subtract):
                return subtract ? "Vector Difference" : "Vector Sum"
            }
        case .coordinateSystem(let kind, _, _, _):
            return "\(kind.title) Coordinate System"
        case .graph(let feature):
            switch feature {
            case .derivative:
                return "Derivative Plot"
            case .integral:
                return "Integral"
            case .tangent:
                return "Tangent"
            case .table:
                return "Value Table"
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
