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
                return "Free point\(ownNameSuffix(id))"
            }
            return "Free point\(ownNameSuffix(id)) at \(displayPoint(position))"
        case .pointOnPath(let path, _):
            return "Point\(ownNameSuffix(id)) on \(reference(path))"
        case .midpoint(let a, let b):
            return "Midpoint\(ownNameSuffix(id)) of \(reference(a)) and \(reference(b))"
        case .intersection(let a, let b, let index):
            return "Intersection\(ownNameSuffix(id)) of \(reference(a)) and \(reference(b))"
                + " (solution \(index + 1))"
        case .segment(let a, let b):
            return pathDefinition("Segment", object, a: a, b: b)
        case .ray(let a, let b):
            return pathDefinition("Ray", object, a: a, b: b)
        case .line(let a, let b):
            return pathDefinition("Line", object, a: a, b: b)
        case .perpendicular(let line, let point):
            return "Line through \(reference(point)) perpendicular to \(reference(line))"
        case .parallel(let line, let point):
            return "Line through \(reference(point)) parallel to \(reference(line))"
        case .angleBisector(let a, let vertex, let c):
            return "Angle bisector of ∠\(angleName(a, vertex, c))"
        case .circle(let center, _):
            return "\(kindName(object, "Circle")) centered at \(reference(center))"
        case .circleRadius(let center, let radius):
            return "\(kindName(object, "Circle")) centered at \(reference(center))"
                + " with radius \(formatLength(radius))"
        case .arcOnCircle(let circle, let start, let end):
            return "\(kindName(object, "Arc")) on \(reference(circle))"
                + " from \(reference(start)) to \(reference(end))"
        case .arcThroughPoints(let a, let b, let c):
            return "\(kindName(object, "Arc")) through \(references([a, b, c]))"
        case .polygon:
            let polygonName = object.label.isEmpty ? name(of: id) : object.label
            return polygonName.isEmpty ? "Polygon" : "Polygon \(polygonName)"
        case .angle:
            return "Angle"
        case .measurement(let kind, let refs):
            let name = object.label.isEmpty
                ? String(format: String(localized: "%@ measurement"), kind.title)
                : String(format: String(localized: "%@ measurement %@"), kind.title, object.label)
            return "\(name) of \(references(refs))"
        case .calculation(let expression):
            let name = object.label.isEmpty ? "Calculation" : "Calculation \(object.label)"
            return "\(name): \(expression)"
        case .caption(let text):
            return "Caption \"\(text)\""
        case .functionPlot(let expression):
            let name = object.label.isEmpty ? "Function plot" : "Function plot \(object.label)"
            return "\(name): \(expression)"
        case .transformed(let source, let spec):
            return "\(transformName(spec.kind)) of \(reference(source))"
        case .locus(let driver, let target):
            return "Locus of \(reference(target)) as \(reference(driver)) moves"
        case .parameter(let value, let minimum, let maximum):
            let name = object.label.isEmpty ? "Parameter" : "Parameter \(object.label)"
            return "\(name) = \(formatNumber(value, precision: settings.precision))"
                + " (\(formatNumber(minimum, precision: settings.precision))…\(formatNumber(maximum, precision: settings.precision)))"
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector(let a, let b):
                return "Perpendicular bisector of \(reference(a))\(reference(b))"
            case .tangentPointToCircle(let point, let circle, _):
                return "Tangent from \(reference(point)) to \(reference(circle))"
            case .tangentCircleToCircle(let a, let b, _):
                return "Common tangent of \(reference(a)) and \(reference(b))"
            case .radicalAxis(let a, let b):
                return "Radical axis of \(reference(a)) and \(reference(b))"
            }
        case .vector(let kind):
            switch kind {
            case .fromPoints(let from, let to):
                return "Vector \(reference(from))→\(reference(to))"
            case .sum(let a, let b, let subtract):
                return "\(subtract ? "Difference" : "Sum") of \(reference(a)) and \(reference(b))"
            }
        case .coordinateSystem(let kind, let origin, let step, let unit):
            let stepText = formatNumber(step / max(unit.perUnit, 1e-6), precision: 2)
            return String(format: String(localized: "%@ coordinate system at %@ · %@ %@ step"),
                          kind.title, reference(origin), stepText, unit.short)
        case .table(let driver, let measures):
            let columns = measures.map { reference($0) }.joined(separator: ", ")
            return "Table of \(columns) as \(reference(driver)) moves"
        case .graph(let feature):
            switch feature {
            case .derivative(let expression):
                return "Derivative of \(expression)"
            case .integral(let expression, let from, let to):
                return "Integral of \(expression) from \(formatNumber(from, precision: 2)) to \(formatNumber(to, precision: 2))"
            case .tangent(let expression, let x):
                return "Tangent of \(expression) at x = \(formatNumber(x, precision: 2))"
            case .table(let expression, _, _, _):
                return "Value table for \(expression)"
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
            return "point"
        case .segment:
            return "segment"
        case .ray:
            return "ray"
        case .line, .perpendicular, .parallel, .angleBisector:
            return "line"
        case .circle, .circleRadius:
            return "circle"
        case .arcOnCircle, .arcThroughPoints:
            return "arc"
        case .polygon:
            return "polygon"
        case .angle:
            return "angle"
        case .measurement, .calculation:
            return "measurement"
        case .parameter:
            return "parameter"
        case .caption:
            return "caption"
        case .functionPlot, .graph:
            return "graph"
        case .transformed:
            return "image"
        case .locus:
            return "locus"
        case .table:
            return "table"
        case .construction:
            return "construction"
        case .vector:
            return "vector"
        case .coordinateSystem:
            return "coordinate system"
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

    /// Returns the English name of a transform kind, for a phrase such as
    /// "Rotation of AB".
    private func transformName(_ kind: TransformKind) -> String {
        switch kind {
        case .reflect:
            return "Reflection"
        case .rotate:
            return "Rotation"
        case .translate:
            return "Translation"
        case .dilate:
            return "Dilation"
        }
    }
}
