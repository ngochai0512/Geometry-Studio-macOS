// Plain-language construction descriptions for the inspector.

import Foundation

extension GeometryEval {
    /// Builds a one-line construction description for the inspector and protocol
    /// export, such as "Midpoint M of AB". Names come from `name(of:)`, numbers
    /// from the canvas precision, and an unknown id reads "Unknown object".
    func definition(of id: UUID) -> String {
        guard let object = objects[id] else {
            return String(localized: "Unknown object")
        }
        switch object.kind {
        case .freePoint:
            guard let position = object.position else {
                return String(format: String(localized: "Free point%@"), ownNameSuffix(id))
            }
            return String(format: String(localized: "Free point%@ at %@"),
                          ownNameSuffix(id), displayPoint(position))
        case .pointOnPath(let path, _):
            return String(format: String(localized: "Point%@ on %@"),
                          ownNameSuffix(id), reference(path))
        case .midpoint(let a, let b):
            return String(format: String(localized: "Midpoint%@ of %@ and %@"),
                          ownNameSuffix(id), reference(a), reference(b))
        case .intersection(let a, let b, let index):
            return String(format: String(localized: "Intersection%@ of %@ and %@ (solution %lld)"),
                          ownNameSuffix(id), reference(a), reference(b), index + 1)
        case .segment(let a, let b):
            return pathDefinition(String(localized: "Segment"), object, a: a, b: b)
        case .ray(let a, let b):
            return pathDefinition(String(localized: "Ray"), object, a: a, b: b)
        case .line(let a, let b):
            return pathDefinition(String(localized: "Line"), object, a: a, b: b)
        case .perpendicular(let line, let point):
            return String(format: String(localized: "Line through %@ perpendicular to %@"),
                          reference(point), reference(line))
        case .parallel(let line, let point):
            return String(format: String(localized: "Line through %@ parallel to %@"),
                          reference(point), reference(line))
        case .angleBisector(let a, let vertex, let c):
            return String(format: String(localized: "Angle bisector of ∠%@"),
                          angleName(a, vertex, c))
        case .circle(let center, _):
            return String(format: String(localized: "%@ centered at %@"),
                          kindName(object, String(localized: "Circle")), reference(center))
        case .circleRadius(let center, let radius):
            return String(format: String(localized: "%@ centered at %@ with radius %@"),
                          kindName(object, String(localized: "Circle")),
                          reference(center), formatLength(radius))
        case .arcOnCircle(let circle, let start, let end):
            return String(format: String(localized: "%@ on %@ from %@ to %@"),
                          kindName(object, String(localized: "Arc")),
                          reference(circle), reference(start), reference(end))
        case .arcThroughPoints(let a, let b, let c):
            return String(format: String(localized: "%@ through %@"),
                          kindName(object, String(localized: "Arc")), references([a, b, c]))
        case .polygon:
            let polygonName = object.label.isEmpty ? name(of: id) : object.label
            return polygonName.isEmpty
                ? String(localized: "Polygon")
                : String(format: String(localized: "Polygon %@"), polygonName)
        case .angle:
            return String(localized: "Angle")
        case .measurement(let kind, let refs):
            let name = object.label.isEmpty
                ? String(format: String(localized: "%@ measurement"), kind.title)
                : String(format: String(localized: "%@ measurement %@"), kind.title, object.label)
            return String(format: String(localized: "%@ of %@"), name, references(refs))
        case .calculation(let expression):
            let name = object.label.isEmpty
                ? String(localized: "Calculation")
                : String(format: String(localized: "Calculation %@"), object.label)
            return "\(name): \(expression)"
        case .caption(let text):
            return String(format: String(localized: "Caption \"%@\""), text)
        case .functionPlot(let expression):
            let name = object.label.isEmpty
                ? String(localized: "Function plot")
                : String(format: String(localized: "Function plot %@"), object.label)
            return "\(name): \(expression)"
        case .transformed(let source, let spec):
            return String(format: String(localized: "%@ of %@"),
                          transformName(spec.kind), reference(source))
        case .locus(let driver, let target):
            return String(format: String(localized: "Locus of %@ as %@ moves"),
                          reference(target), reference(driver))
        case .parameter(let value, let minimum, let maximum):
            let name = object.label.isEmpty
                ? String(localized: "Parameter")
                : String(format: String(localized: "Parameter %@"), object.label)
            return "\(name) = \(formatNumber(value, precision: settings.precision))"
                + " (\(formatNumber(minimum, precision: settings.precision))…\(formatNumber(maximum, precision: settings.precision)))"
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector(let a, let b):
                return String(format: String(localized: "Perpendicular bisector of %@%@"),
                              reference(a), reference(b))
            case .tangentPointToCircle(let point, let circle, _):
                return String(format: String(localized: "Tangent from %@ to %@"),
                              reference(point), reference(circle))
            case .tangentCircleToCircle(let a, let b, _):
                return String(format: String(localized: "Common tangent of %@ and %@"),
                              reference(a), reference(b))
            case .radicalAxis(let a, let b):
                return String(format: String(localized: "Radical axis of %@ and %@"),
                              reference(a), reference(b))
            }
        case .vector(let kind):
            switch kind {
            case .fromPoints(let from, let to):
                return String(format: String(localized: "Vector %@→%@"),
                              reference(from), reference(to))
            case .sum(let a, let b, let subtract):
                let format = subtract
                    ? String(localized: "Difference of %@ and %@")
                    : String(localized: "Sum of %@ and %@")
                return String(format: format, reference(a), reference(b))
            }
        case .coordinateSystem(let kind, let origin, let step, let unit):
            let stepText = formatNumber(step / max(unit.perUnit, 1e-6), precision: 2)
            return String(format: String(localized: "%@ coordinate system at %@ · %@ %@ step"),
                          kind.title, reference(origin), stepText, unit.short)
        case .table(let driver, let measures):
            let columns = measures.map { reference($0) }.joined(separator: ", ")
            return String(format: String(localized: "Table of %@ as %@ moves"),
                          columns, reference(driver))
        case .graph(let feature):
            switch feature {
            case .derivative(let expression):
                return String(format: String(localized: "Derivative of %@"), expression)
            case .integral(let expression, let from, let to):
                return String(format: String(localized: "Integral of %@ from %@ to %@"),
                              expression, formatNumber(from, precision: 2),
                              formatNumber(to, precision: 2))
            case .tangent(let expression, let x):
                return String(format: String(localized: "Tangent of %@ at x = %@"),
                              expression, formatNumber(x, precision: 2))
            case .table(let expression, _, _, _):
                return String(format: String(localized: "Value table for %@"), expression)
            }
        }
    }

    /// Returns the label of an object, or its position or kind word when it has
    /// none, so unnamed geometry still reads in a definition.
    private func reference(_ id: UUID) -> String {
        let name = name(of: id)
        if !name.isEmpty {
            return name
        }
        guard let object = objects[id] else {
            return "?"
        }
        if let position = object.position {
            return displayPoint(position)
        }
        return kindWord(object.kind)
    }

    /// Returns " name" for a named object, or nothing when it has no name.
    private func ownNameSuffix(_ id: UUID) -> String {
        let name = name(of: id)
        return name.isEmpty ? "" : " \(name)"
    }

    /// The bare kind word used when an object has no name.
    private func kindWord(_ kind: ObjectKind) -> String {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return String(localized: "point")
        case .segment:
            return String(localized: "segment")
        case .ray:
            return String(localized: "ray")
        case .line, .perpendicular, .parallel, .angleBisector:
            return String(localized: "line")
        case .circle, .circleRadius:
            return String(localized: "circle")
        case .arcOnCircle, .arcThroughPoints:
            return String(localized: "arc")
        case .polygon:
            return String(localized: "polygon")
        case .angle:
            return String(localized: "angle")
        case .measurement, .calculation:
            return String(localized: "measurement")
        case .parameter:
            return String(localized: "parameter")
        case .caption:
            return String(localized: "caption")
        case .functionPlot, .graph:
            return String(localized: "graph")
        case .transformed:
            return String(localized: "image")
        case .locus:
            return String(localized: "locus")
        case .table:
            return String(localized: "table")
        case .construction:
            return String(localized: "construction")
        case .vector:
            return String(localized: "vector")
        case .coordinateSystem:
            return String(localized: "coordinate system")
        }
    }

    /// Builds "Segment AB", or just "Segment" when neither endpoint is named.
    private func pathDefinition(_ kind: String, _ object: SketchObject,
                                a: UUID, b: UUID) -> String {
        let name = segmentName(object, a: a, b: b)
        return name.isEmpty ? kind : "\(kind) \(name)"
    }

    /// Adds the object's own label after a generic kind name, or returns the
    /// kind name alone when the object is unlabelled.
    private func kindName(_ object: SketchObject, _ kind: String) -> String {
        object.label.isEmpty ? kind : "\(kind) \(object.label)"
    }

    /// Returns the name a segment, ray or line shows: its own label, else the
    /// joined endpoint labels when both are named, else nothing.
    private func segmentName(_ object: SketchObject, a: UUID, b: UUID) -> String {
        if !object.label.isEmpty {
            return object.label
        }
        let first = label(of: a)
        let second = label(of: b)
        return first.isEmpty || second.isEmpty ? "" : "\(first)\(second)"
    }

    /// Joins several object references with commas, for a phrase such as "of A, B, C".
    private func references(_ ids: [UUID]) -> String {
        ids.map { reference($0) }.joined(separator: ", ")
    }

    /// Joins the three references of an angle with no separators, as in "ABC".
    private func angleName(_ a: UUID, _ vertex: UUID, _ c: UUID) -> String {
        "\(reference(a))\(reference(vertex))\(reference(c))"
    }

    /// Formats a world point in the canvas length unit and precision, as "(x,y)".
    private func displayPoint(_ point: Vec2) -> String {
        let unit = settings.lengthUnit
        let x = formatNumber(point.x / unit.perUnit, precision: settings.precision)
        let y = formatNumber(point.y / unit.perUnit, precision: settings.precision)
        return "(\(x),\(y))"
    }

    /// Returns the localized name of a transform kind, for a phrase such as
    /// "Rotation of AB".
    private func transformName(_ kind: TransformKind) -> String {
        switch kind {
        case .reflect:
            return String(localized: "Reflection")
        case .rotate:
            return String(localized: "Rotation")
        case .translate:
            return String(localized: "Translation")
        case .dilate:
            return String(localized: "Dilation")
        }
    }
}
