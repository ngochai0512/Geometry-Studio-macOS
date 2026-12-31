// Writes a sketch as a GeoGebra construction: the XML document plus the archive
// around it.
//
// Every object is written as the command that defines it, so the result stays
// dynamic when opened elsewhere. Kinds this build cannot express are counted and
// reported rather than written as frozen geometry.

import Foundation

/// What an export produced: the archive bytes, plus a plain-language list of the
/// objects that could not be represented.
struct GeoGebraExportResult {
    var data: Data
    var warnings: [String]
}

enum GeoGebraExporter {
    /// One object translated to the element and command it needs.
    struct ElementSpec {
        var type: String
        var command: String?
        var inputs: [String] = []
        var coords: (x: Double, y: Double, z: Double)?
        var start: Vec2?
        var end: Vec2?
        var matrix: [Double]?
        var value: Double?
        var text: String?
        var expression: String?
        var slider: (minimum: Double, maximum: Double)?
        var isPoint = false
    }

    /// Builds the archive for `document`, evaluating every object so dependent
    /// elements carry the coordinates the viewer expects.
    static func export(_ document: SketchDocument) -> GeoGebraExportResult {
        let labels = makeLabels(document.objects)
        var evaluator = GeometryEval(objects: document.objects, settings: document.settings)
        var elementBodies: [String] = []
        var commands: [String] = []
        var warnings: [String] = []

        // Translate each object, keeping document order so labels and draw order
        // stay stable.
        for object in document.objects {
            guard let label = labels[object.id] else {
                continue
            }
            let result = evaluator.evaluate(object.id)
            guard let spec = spec(for: object, labels: labels, result: result) else {
                warnings.append(String(format: String(localized: "Skipped %@ “%@”."),
                                       object.kind.kindWord, label))
                continue
            }
            elementBodies.append(elementXML(object: object, label: label, spec: spec))
            if let command = spec.command {
                commands.append(commandXML(name: command, inputs: spec.inputs, output: label))
            }
        }

        let xml = documentXML(title: document.title, settings: document.settings,
                              elements: elementBodies, commands: commands)
        let archive = ZipArchive.archive(entries: [
            ZipArchive.Entry(name: "geogebra.xml", data: Data(xml.utf8))
        ])
        return GeoGebraExportResult(data: archive, warnings: warnings)
    }

    // MARK: - Kind translation

    /// Translates one object into its element and command, or nil when the kind has
    /// no equivalent.
    private static func spec(for object: SketchObject,
                             labels: [UUID: String], result: EvalResult) -> ElementSpec? {
        // A point's coordinates, written for dependent points too so a viewer that
        // skips the command still draws something.
        let anchor = result.point ?? result.anchor ?? object.position
        func pointCoords() -> (Double, Double, Double)? {
            guard let anchor else {
                return nil
            }
            return (anchor.x, anchor.y, 1)
        }
        func ref(_ id: UUID) -> String? {
            labels[id]
        }
        func refs(_ ids: [UUID]) -> [String]? {
            var out: [String] = []
            for id in ids {
                guard let name = labels[id] else {
                    return nil
                }
                out.append(name)
            }
            return out
        }
        func lineCoords() -> (Double, Double, Double)? {
            guard let straight = result.path?.straight,
                  let coords = lineCoefficients(straight.a, straight.b) else {
                return nil
            }
            return (coords.x, coords.y, coords.z)
        }

        switch object.kind {
        case .freePoint:
            guard let coords = pointCoords() else {
                return nil
            }
            return ElementSpec(type: "point", coords: coords, isPoint: true)
        case .pointOnPath(let path, _):
            guard let pathLabel = ref(path) else {
                return nil
            }
            return ElementSpec(type: "point", command: "Point", inputs: [pathLabel],
                               coords: pointCoords(), isPoint: true)
        case .midpoint(let a, let b):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "point", command: "Midpoint",
                               inputs: [first, second], coords: pointCoords(), isPoint: true)
        case .intersection(let a, let b, let index):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            // GeoGebra numbers intersections from one.
            return ElementSpec(type: "point", command: "Intersect",
                               inputs: [first, second, String(index + 1)],
                               coords: pointCoords(), isPoint: true)
        case .segment(let a, let b):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "segment", command: "Segment",
                               inputs: [first, second], coords: lineCoords(),
                               start: result.path.flatMap(startPoint),
                               end: result.path.flatMap(endPoint))
        case .ray(let a, let b):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "ray", command: "Ray",
                               inputs: [first, second], coords: lineCoords(),
                               start: result.path.flatMap(startPoint),
                               end: result.path.flatMap(endPoint))
        case .line(let a, let b):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "line", command: "Line",
                               inputs: [first, second], coords: lineCoords())
        case .perpendicular(let line, let point):
            guard let lineLabel = ref(line), let pointLabel = ref(point) else {
                return nil
            }
            return ElementSpec(type: "line", command: "PerpendicularLine",
                               inputs: [pointLabel, lineLabel], coords: lineCoords())
        case .parallel(let line, let point):
            guard let lineLabel = ref(line), let pointLabel = ref(point) else {
                return nil
            }
            return ElementSpec(type: "line", command: "ParallelLine",
                               inputs: [pointLabel, lineLabel], coords: lineCoords())
        case .angleBisector(let a, let vertex, let c):
            guard let first = ref(a), let middle = ref(vertex), let last = ref(c) else {
                return nil
            }
            return ElementSpec(type: "line", command: "AngleBisector",
                               inputs: [first, middle, last], coords: lineCoords())
        case .circle(let center, let through):
            guard let centerLabel = ref(center), let throughLabel = ref(through),
                  let circle = circleParts(result.path) else {
                return nil
            }
            return ElementSpec(type: "conic", command: "Circle",
                               inputs: [centerLabel, throughLabel],
                               coords: conicCoords(center: circle.center, radius: circle.radius),
                               matrix: circleMatrix(center: circle.center, radius: circle.radius))
        case .circleRadius:
            guard let circle = circleParts(result.path) else {
                return nil
            }
            return ElementSpec(type: "conic",
                               coords: conicCoords(center: circle.center, radius: circle.radius),
                               matrix: circleMatrix(center: circle.center, radius: circle.radius))
        case .arcOnCircle(let circle, let start, let end):
            guard let circleLabel = ref(circle), let startLabel = ref(start),
                  let endLabel = ref(end), let arc = circleParts(result.path) else {
                return nil
            }
            return ElementSpec(type: "conic", command: "Arc",
                               inputs: [circleLabel, startLabel, endLabel],
                               coords: conicCoords(center: arc.center, radius: arc.radius),
                               matrix: circleMatrix(center: arc.center, radius: arc.radius))
        case .arcThroughPoints(let a, let b, let c):
            guard let first = ref(a), let middle = ref(b), let last = ref(c),
                  let arc = circleParts(result.path) else {
                return nil
            }
            return ElementSpec(type: "conic", command: "CircumcircularArc",
                               inputs: [first, middle, last],
                               coords: conicCoords(center: arc.center, radius: arc.radius),
                               matrix: circleMatrix(center: arc.center, radius: arc.radius))
        case .polygon(let vertices):
            guard let names = refs(vertices), names.count >= 3 else {
                return nil
            }
            return ElementSpec(type: "polygon", command: "Polygon", inputs: names)
        case .angle(let a, let vertex, let c):
            guard let first = ref(a), let middle = ref(vertex), let last = ref(c) else {
                return nil
            }
            return ElementSpec(type: "angle", command: "Angle",
                               inputs: [first, middle, last])
        case .measurement(let kind, let refs):
            return measurementSpec(kind, refs: refs, labels: labels, value: result.value)
        case .calculation:
            return ElementSpec(type: "numeric", value: result.value ?? 0)
        case .caption(let text):
            return ElementSpec(type: "text", text: text)
        case .functionPlot(let expression):
            return ElementSpec(type: "function", expression: expression)
        case .parameter(let value, let minimum, let maximum):
            return ElementSpec(type: "numeric", value: value, slider: (minimum, maximum))
        case .construction(let kind):
            return constructionSpec(kind, labels: labels, coords: lineCoords())
        case .vector(let kind):
            return vectorSpec(kind, labels: labels, result: result)
        case .transformed, .locus, .graph, .coordinateSystem, .table:
            return nil
        }
    }

    /// Maps a measurement to the command that recreates it, or to a fixed number
    /// when the build has no equivalent command.
    private static func measurementSpec(_ kind: MeasureKind, refs: [UUID],
                                        labels: [UUID: String],
                                        value: Double?) -> ElementSpec? {
        var names: [String] = []
        for id in refs {
            guard let name = labels[id] else {
                return nil
            }
            names.append(name)
        }
        let command: String?
        switch kind {
        case .distance:
            command = "Distance"
        case .length:
            command = "Length"
        case .perimeter:
            command = "Perimeter"
        case .circumference:
            command = "Circumference"
        case .area:
            command = "Area"
        case .radius:
            command = "Radius"
        case .slope:
            command = "Slope"
        case .angle:
            guard names.count >= 3 else {
                return ElementSpec(type: "numeric", value: value ?? 0)
            }
            return ElementSpec(type: "angle", command: "Angle", inputs: Array(names.prefix(3)))
        default:
            command = nil
        }
        guard let command else {
            return ElementSpec(type: "numeric", value: value ?? 0)
        }
        return ElementSpec(type: "numeric", command: command, inputs: names)
    }

    /// Maps a constructed straight object to its GeoGebra command.
    private static func constructionSpec(_ kind: ConstructionKind,
                                         labels: [UUID: String],
                                         coords: (Double, Double, Double)?) -> ElementSpec? {
        func ref(_ id: UUID) -> String? {
            labels[id]
        }
        switch kind {
        case .perpendicularBisector(let a, let b):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "line", command: "PerpendicularBisector",
                               inputs: [first, second], coords: coords)
        case .tangentPointToCircle(let point, let circle, _):
            guard let pointLabel = ref(point), let circleLabel = ref(circle) else {
                return nil
            }
            return ElementSpec(type: "line", command: "Tangent",
                               inputs: [pointLabel, circleLabel], coords: coords)
        case .tangentCircleToCircle(let a, let b, _):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "line", command: "Tangent",
                               inputs: [first, second], coords: coords)
        case .radicalAxis(let a, let b):
            guard let first = ref(a), let second = ref(b) else {
                return nil
            }
            return ElementSpec(type: "line", command: "RadicalAxis",
                               inputs: [first, second], coords: coords)
        }
    }

    /// Maps a vector to its command, or to fixed components for a sum.
    private static func vectorSpec(_ kind: VectorKind, labels: [UUID: String],
                                   result: EvalResult) -> ElementSpec? {
        switch kind {
        case .fromPoints(let from, let to):
            guard let startLabel = labels[from], let endLabel = labels[to] else {
                return nil
            }
            return ElementSpec(type: "vector", command: "Vector",
                               inputs: [startLabel, endLabel],
                               coords: vectorCoords(result))
        case .sum:
            return ElementSpec(type: "vector", coords: vectorCoords(result))
        }
    }

    // MARK: - Geometry helpers

    /// Returns the centre and radius of a circle or arc result.
    private static func circleParts(_ path: EvalPath?) -> (center: Vec2, radius: Double)? {
        guard let path else {
            return nil
        }
        switch path {
        case .circle(let center, let radius):
            return (center, radius)
        case .arc(let center, let radius, _, _):
            return (center, radius)
        default:
            return nil
        }
    }

    /// The start point of a straight path.
    private static func startPoint(_ path: EvalPath) -> Vec2? {
        path.straight.map(\.a)
    }

    /// The end point of a straight path.
    private static func endPoint(_ path: EvalPath) -> Vec2? {
        path.straight.map(\.b)
    }

    /// The coefficients `(a, b, c)` of the line through two points, where
    /// a·x + b·y = c.
    private static func lineCoefficients(_ a: Vec2, _ b: Vec2) -> (x: Double, y: Double, z: Double)? {
        let direction = b - a
        guard direction.length > 1e-12 else {
            return nil
        }
        let normal = direction.perpendicular()
        return (normal.x, normal.y, normal.dot(a))
    }

    /// The 3×3 conic matrix of a circle, in row order.
    private static func circleMatrix(center: Vec2, radius: Double) -> [Double] {
        let constant = center.dot(center) - radius * radius
        return [1, 0, -center.x,
                0, 1, -center.y,
                -center.x, -center.y, constant]
    }

    /// The diagonal conic coordinates a viewer reads alongside the matrix.
    private static func conicCoords(center: Vec2, radius: Double) -> (x: Double, y: Double, z: Double) {
        (1, 1, center.dot(center) - radius * radius)
    }

    /// The vector components of a result's arrow.
    private static func vectorCoords(_ result: EvalResult) -> (x: Double, y: Double, z: Double)? {
        guard let arrow = result.arrow else {
            return nil
        }
        return (arrow.to.x - arrow.from.x, arrow.to.y - arrow.from.y, 0)
    }
}
