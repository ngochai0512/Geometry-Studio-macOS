// Kind predicates and display text for the inspector.

import SwiftUI
import AppKit

extension InspectorView {

    /// Reports whether the object shows a name label: named points, angles,
    /// parameters and table graphs do, the other kinds do not.
    func needsLabel(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection, .angle, .parameter:
            return true
        case .graph(.table):
            return true
        default:
            return false
        }
    }

    /// Reports whether the object has an evaluated text row worth showing in
    /// the inspector. Angles are excluded because their angle value is already
    /// in the Geometry field and their name sits in the header.
    func isMeasurement(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .measurement, .calculation:
            return true
        default:
            return false
        }
    }

    /// Reports whether the object is drawn as a straight path, including
    /// vectors, constructions and derivative or tangent graph plots.
    func isLineObject(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector,
             .construction, .vector:
            return true
        case .graph(.derivative), .graph(.tangent):
            return true
        default:
            return false
        }
    }

    /// Reports whether the object is an arc on a circle or through three points.
    func isArcObject(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .arcOnCircle, .arcThroughPoints:
            return true
        default:
            return false
        }
    }

    /// Reports whether the object encloses an area that can be filled: circles,
    /// polygons and integral shading.
    func isRegionObject(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .circle, .circleRadius, .polygon:
            return true
        case .graph(.integral):
            return true
        default:
            return false
        }
    }

    /// Reports whether the object belongs in the Measures & Text group:
    /// measurements, calculations, captions, angles, tables and function plots.
    func isMeasureObject(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .measurement, .calculation, .caption, .angle, .functionPlot, .table:
            return true
        default:
            return false
        }
    }

    /// Reports whether the object is a two-object construction of any kind.
    func isConstructionObject(_ object: SketchObject) -> Bool {
        if case .construction = object.kind {
            return true
        }
        return false
    }

    /// Reports whether the object is an adjustable parameter.
    func isParameterObject(_ object: SketchObject) -> Bool {
        if case .parameter = object.kind {
            return true
        }
        return false
    }

    /// Reports whether the object draws a coordinate system.
    func isCoordinateObject(_ object: SketchObject) -> Bool {
        if case .coordinateSystem = object.kind {
            return true
        }
        return false
    }

    /// Reports whether the object is a graph feature: derivative, integral,
    /// tangent or value table.
    func isGraphObject(_ object: SketchObject) -> Bool {
        if case .graph = object.kind {
            return true
        }
        return false
    }

    /// Reports whether the object is a vector.
    func isVectorObject(_ object: SketchObject) -> Bool {
        if case .vector = object.kind {
            return true
        }
        return false
    }

    /// Reports whether the object is a reflection, rotation, dilation or
    /// translation image.
    func isTransformedObject(_ object: SketchObject) -> Bool {
        if case .transformed = object.kind {
            return true
        }
        return false
    }

    /// Reports whether the object is a locus traced from a driver point.
    func isLocusObject(_ object: SketchObject) -> Bool {
        if case .locus = object.kind {
            return true
        }
        return false
    }

    /// Returns the localized short kind name shown under the object's title,
    /// reading measurement, transform, coordinate and graph names from their
    /// sub-kind.
    func typeDescription(_ object: SketchObject) -> String {
        switch object.kind {
        case .freePoint:
            return String(localized: "Free point")
        case .pointOnPath:
            return String(localized: "Point on an object")
        case .midpoint:
            return String(localized: "Constructed midpoint")
        case .intersection:
            return String(localized: "Constructed intersection")
        case .segment:
            return String(localized: "Segment")
        case .ray:
            return String(localized: "Ray")
        case .line:
            return String(localized: "Line")
        case .perpendicular:
            return String(localized: "Perpendicular line")
        case .parallel:
            return String(localized: "Parallel line")
        case .angleBisector:
            return String(localized: "Angle bisector")
        case .circle:
            return String(localized: "Circle")
        case .circleRadius:
            return String(localized: "Circle by radius")
        case .arcOnCircle:
            return String(localized: "Arc on a circle")
        case .arcThroughPoints:
            return String(localized: "Arc through three points")
        case .polygon:
            return String(localized: "Polygon interior")
        case .angle:
            return String(localized: "Angle marker")
        case .measurement(let kind, _):
            return String(format: String(localized: "%@ measurement"), kind.title)
        case .calculation:
            return String(localized: "Calculation")
        case .caption:
            return String(localized: "Caption")
        case .functionPlot:
            return String(localized: "Function plot")
        case .transformed(_, let spec):
            return String(format: String(localized: "%@ image"), spec.kind.title)
        case .locus:
            return String(localized: "Locus")
        case .parameter:
            return String(localized: "Parameter")
        case .table:
            return String(localized: "Measurement table")
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector:
                return String(localized: "Perpendicular bisector")
            case .tangentPointToCircle:
                return String(localized: "Tangent from a point")
            case .tangentCircleToCircle:
                return String(localized: "Common tangent")
            case .radicalAxis:
                return String(localized: "Radical axis")
            }
        case .vector(let kind):
            switch kind {
            case .fromPoints:
                return String(localized: "Vector")
            case .sum(_, _, let subtract):
                return subtract
                    ? String(localized: "Vector difference")
                    : String(localized: "Vector sum")
            }
        case .coordinateSystem(let kind, _, _, _):
            return String(format: String(localized: "%@ coordinate system"), kind.title)
        case .graph(let feature):
            switch feature {
            case .derivative:
                return String(localized: "Derivative plot")
            case .integral:
                return String(localized: "Integral shading")
            case .tangent:
                return String(localized: "Tangent line")
            case .table:
                return String(localized: "Value table")
            }
        }
    }
}

/// The sample with points A and B selected, so the predicate bindings see a
/// multi-selection and enable the constructions it supports.
@MainActor
private func pairPreviewModel() -> SketchModel {
    let model = SketchModel.sample()
    for label in ["A", "B"] {
        if let point = model.objects.first(where: { $0.label == label }) {
            model.select(point.id, additive: true)
        }
    }
    return model
}

#Preview("Inspector predicates") {
    InspectorView(model: pairPreviewModel())
        .frame(width: 320, height: 700)
}
