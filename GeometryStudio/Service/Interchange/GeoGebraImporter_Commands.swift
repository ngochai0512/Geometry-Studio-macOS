// GeoGebra command and free-element mapping for the importer.

import Foundation

extension GeoGebraImporter {
    // MARK: - Command mapping

    /// Maps a GeoGebra command to the object kind this app draws for it.
    func kind(for command: GeoGebraCommand, element: GeoGebraElement) -> ObjectKind? {
        let inputs = command.inputs
        switch command.name {
        case "Segment":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .segment(a: a, b: b)
        case "Line":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .line(a: a, b: b)
        case "Ray":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .ray(a: a, b: b)
        case "Vector":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .vector(.fromPoints(from: a, to: b))
        case "Midpoint":
            if inputs.count == 1, let pair = endpoints(of: inputs[0]) {
                return .midpoint(a: pair.0, b: pair.1)
            }
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .midpoint(a: a, b: b)
        case "Intersect":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            // An explicit third input is a 1-based index; a multi-output command
            // already carries its own position.
            var index = command.outputIndex
            if inputs.count >= 3, let literal = Int(inputs[2]) {
                index = max(0, literal - 1)
            }
            return .intersection(a: a, b: b, index: index)
        case "Point":
            guard inputs.count >= 1, let path = id(inputs[0]) else {
                return nil
            }
            guard let coords = element.coords, abs(element.coordsZ) > 1e-12 else {
                return .freePoint
            }
            let target = point(from: coords, z: element.coordsZ)
            guard let parameter = parameter(on: path, nearest: target) else {
                return .freePoint
            }
            return .pointOnPath(path: path, param: parameter)
        case "Circle":
            guard inputs.count >= 2, let center = id(inputs[0]) else {
                return nil
            }
            if let radius = elements[inputs[1]]?.value,
               elements[inputs[1]]?.type == "numeric" {
                return .circleRadius(center: center, radius: radius)
            }
            guard let through = id(inputs[1]) else {
                return nil
            }
            return .circle(center: center, through: through)
        case "CircleMP":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            let middle = helper(.midpoint(a: a, b: b))
            return .circle(center: middle, through: a)
        case "Semicircle":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            let middle = helper(.midpoint(a: a, b: b))
            let circle = helper(.circle(center: middle, through: a))
            return .arcOnCircle(circle: circle, start: a, end: b)
        case "Arc":
            guard inputs.count >= 3,
                  let circle = id(inputs[0]),
                  let start = id(inputs[1]),
                  let end = id(inputs[2]) else {
                return nil
            }
            return .arcOnCircle(circle: circle, start: start, end: end)
        case "CircumcircularArc":
            guard inputs.count >= 3,
                  let a = id(inputs[0]),
                  let b = id(inputs[1]),
                  let c = id(inputs[2]) else {
                return nil
            }
            return .arcThroughPoints(a: a, b: b, c: c)
        case "Polygon":
            guard let refs = ids(inputs), refs.count >= 3 else {
                return nil
            }
            return .polygon(vertices: refs)
        case "Angle":
            if inputs.count >= 3,
               let a = id(inputs[0]),
               let vertex = id(inputs[1]),
               let c = id(inputs[2]) {
                return .angle(a: a, vertex: vertex, c: c)
            }
            report(String(format: String(localized: "Unsupported angle definition for “%@”."),
                          element.label))
            return nil
        case "PerpendicularLine":
            guard inputs.count >= 2, let p = id(inputs[0]), let line = id(inputs[1]) else {
                return nil
            }
            return .perpendicular(line: line, point: p)
        case "ParallelLine":
            guard inputs.count >= 2, let p = id(inputs[0]), let line = id(inputs[1]) else {
                return nil
            }
            return .parallel(line: line, point: p)
        case "AngleBisector":
            guard inputs.count >= 3,
                  let a = id(inputs[0]),
                  let vertex = id(inputs[1]),
                  let c = id(inputs[2]) else {
                return nil
            }
            return .angleBisector(a: a, vertex: vertex, c: c)
        case "PerpendicularBisector":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .construction(.perpendicularBisector(a: a, b: b))
        case "Tangent":
            guard inputs.count >= 2,
                  let first = id(inputs[0]),
                  let second = id(inputs[1]) else {
                return nil
            }
            // GeoGebra accepts the point and conic in either order; two conics mean
            // their common tangents.
            if isPoint(inputs[0]) {
                return .construction(.tangentPointToCircle(point: first, circle: second,
                                                           index: command.outputIndex))
            }
            if isPoint(inputs[1]) {
                return .construction(.tangentPointToCircle(point: second, circle: first,
                                                           index: command.outputIndex))
            }
            return .construction(.tangentCircleToCircle(a: first, b: second,
                                                        index: command.outputIndex))
        case "RadicalAxis":
            guard inputs.count >= 2, let a = id(inputs[0]), let b = id(inputs[1]) else {
                return nil
            }
            return .construction(.radicalAxis(a: a, b: b))
        case "Distance":
            guard let refs = ids(inputs), refs.count >= 2,
                  isPoint(inputs[0]), isPoint(inputs[1]) else {
                report(String(format: String(localized: "Unsupported distance for “%@”."),
                              element.label))
                return nil
            }
            return .measurement(.distance, refs: Array(refs.prefix(2)))
        case "Length":
            return measurement(.length, inputs, matching: isPath, named: element.label)
        case "Perimeter":
            return measurement(.perimeter, inputs, matching: isPolygon, named: element.label)
        case "Circumference":
            return measurement(.circumference, inputs, matching: isCircle, named: element.label)
        case "Area":
            return measurement(.area, inputs, matching: isAreaShape, named: element.label)
        case "Radius":
            return measurement(.radius, inputs, matching: isCircle, named: element.label)
        case "Slope":
            return measurement(.slope, inputs, matching: isStraight, named: element.label)
        case "Text":
            return .caption(element.text ?? inputs.first ?? "")
        case "Function":
            let expression = element.expression
                ?? inputs.first.flatMap { elements[$0]?.expression }
            guard let expression else {
                report(String(format: String(localized: "Unsupported function for “%@”."),
                              element.label))
                return nil
            }
            return .functionPlot(expression)
        case "Slider":
            return parameter(element)
        default:
            report(String(format: String(localized: "Unsupported command %@ for “%@”."),
                          command.name, element.label))
            return nil
        }
    }

    /// Wraps the first input as a one-reference measurement when it satisfies
    /// `matching`, reporting the object instead when it cannot be measured.
    func measurement(_ kind: MeasureKind, _ labels: [String],
                             matching check: (String) -> Bool,
                             named label: String) -> ObjectKind? {
        guard let refs = ids(labels), let first = labels.first, check(first) else {
            report(String(format: String(localized: "Unsupported %@ for “%@”."),
                          kind.title.lowercased(), label))
            return nil
        }
        return .measurement(kind, refs: [refs[0]])
    }

    /// Builds a numeric parameter, using the element's slider bounds when present and
    /// a five-unit window around the value otherwise.
    func parameter(_ element: GeoGebraElement) -> ObjectKind {
        let value = element.value ?? 0
        let minimum = element.sliderMinimum ?? value - 5
        let maximum = element.sliderMaximum ?? value + 5
        return .parameter(value: value, minimum: min(minimum, maximum),
                          maximum: max(minimum, maximum))
    }

    // MARK: - Free elements

    /// Maps an element that no command defines: a free point, a raw straight object,
    /// a fixed circle, a constant, text or a function.
    func freeKind(for element: GeoGebraElement) -> ObjectKind? {
        switch element.type {
        case "point":
            return .freePoint
        case "segment":
            return freeStraight(element, shape: .segment)
        case "line":
            return freeStraight(element, shape: .line)
        case "ray":
            return freeStraight(element, shape: .ray)
        case "vector":
            return freeStraight(element, shape: .vector)
        case "conic", "circle":
            return freeCircle(element)
        case "numeric":
            return parameter(element)
        case "text":
            return .caption(element.text ?? "")
        case "function":
            guard let expression = element.expression else {
                return nil
            }
            return .functionPlot(expression)
        default:
            return nil
        }
    }

    /// Builds a straight object from its two endpoints, or from the line
    /// coefficients when the file stores no endpoints. A vector's coordinates are
    /// its components, measured from its start point.
    func freeStraight(_ element: GeoGebraElement, shape: StraightShape) -> ObjectKind? {
        var first: Vec2?
        var second: Vec2?
        if shape == .vector, let components = element.coords {
            let start = element.startPoint ?? .zero
            first = start
            second = start + components
        } else if let start = element.startPoint, let end = element.endPoint {
            first = start
            second = end
        } else if let coords = element.coords {
            // GeoGebra line coefficients satisfy a·x + b·y = c.
            let c = element.coordsZ
            let normal = Vec2(coords.x, coords.y)
            guard normal.length > 1e-12 else {
                return nil
            }
            let onLine = abs(normal.y) > abs(normal.x)
                ? Vec2(0, c / normal.y)
                : Vec2(c / normal.x, 0)
            first = onLine
            second = onLine + normal.perpendicular()
        }
        guard let first, let second else {
            return nil
        }
        let a = helper(.freePoint, position: first)
        let b = helper(.freePoint, position: second)
        switch shape {
        case .segment:
            return .segment(a: a, b: b)
        case .line:
            return .line(a: a, b: b)
        case .ray:
            return .ray(a: a, b: b)
        case .vector:
            return .vector(.fromPoints(from: a, to: b))
        }
    }

    /// Builds a fixed circle from its conic matrix, with a hidden centre point.
    func freeCircle(_ element: GeoGebraElement) -> ObjectKind? {
        guard let matrix = element.matrix, matrix.count == 9 else {
            return nil
        }
        let a0 = matrix[0]
        let a1 = matrix[1]
        let b0 = matrix[3]
        let b1 = matrix[4]
        let a2 = matrix[2]
        let b2 = matrix[5]
        let c2 = matrix[8]
        // A circle's quadratic part is a non-zero multiple of the identity.
        guard abs(a0) > 1e-12,
              abs(a1) < 1e-9,
              abs(b0) < 1e-9,
              abs(a0 - b1) < 1e-9 else {
            return nil
        }
        let center = Vec2(-a2 / a0, -b2 / b1)
        let radiusSquared = center.dot(center) - c2 / a0
        guard radiusSquared > 0 else {
            return nil
        }
        let centerID = helper(.freePoint, position: center)
        return .circleRadius(center: centerID, radius: radiusSquared.squareRoot())
    }
}
