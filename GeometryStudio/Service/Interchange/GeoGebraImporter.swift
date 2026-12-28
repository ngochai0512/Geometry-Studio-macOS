// Maps a parsed GeoGebra construction onto this app's object model.
//
// The importer resolves each element through the command that defines it, so a
// segment stays a segment between its two points rather than a frozen copy. Objects
// it cannot represent are reported by label and skipped; it never invents geometry.

import Foundation

/// What an import produced: the sketch, plus a plain-language list of what was
/// dropped so the window can tell the user once.
struct GeoGebraImportResult {
    var document: SketchDocument
    var warnings: [String]
}

/// Walks one construction and builds the matching sketch, parents before children.
final class GeoGebraImporter {
    private let elements: [String: GeoGebraElement]
    private let commands: [String: GeoGebraCommand]
    private let order: [String]
    private let title: String
    private let settings: CanvasSettings

    /// Objects already built, keyed by their file label, so a parent referenced
    /// twice is only built once.
    private var built: [String: SketchObject] = [:]
    /// Labels being built right now, so a cyclic definition stops instead of
    /// recursing forever.
    private var building: Set<String> = []
    private var objects: [SketchObject] = []
    private var warnings: [String] = []
    private var reported: Set<String> = []
    /// How many reports were attempted, including repeats that the set folded
    /// away, so a caller can tell whether the failure was already explained.
    private var reportAttempts = 0
    private var nextOrder = 0

    /// A straight object's shape while its endpoint helpers are being created.
    private enum StraightShape {
        case segment
        case line
        case ray
        case vector
    }

    /// Reads the elements, commands and view settings out of a `<geogebra>` root.
    init(root: GeoGebraNode) {
        let construction = root.firstChild("construction")
        let kernel = root.firstChild("kernel")
        let constructionElements = (construction?.childElements("element") ?? [])
            .compactMap(GeoGebraElement.parse)
        let kernelElements = (kernel?.childElements("element") ?? [])
            .compactMap(GeoGebraElement.parse)
        let kernelByLabel = Dictionary(kernelElements.map { ($0.label, $0) },
                                       uniquingKeysWith: { first, _ in first })

        // The construction section carries the commands; the kernel usually repeats
        // the same elements with their coordinates, so fill any gaps from it.
        var merged: [String: GeoGebraElement] = [:]
        var order: [String] = []
        for element in constructionElements {
            merged[element.label] = Self.merge(element, kernelByLabel[element.label])
            order.append(element.label)
        }
        for element in kernelElements where merged[element.label] == nil {
            merged[element.label] = element
            order.append(element.label)
        }
        self.elements = merged
        self.order = order
        self.commands = construction.map(GeoGebraCommand.index) ?? [:]
        self.title = construction?.attribute("title") ?? ""
        self.settings = Self.settings(from: root)
    }

    /// Builds every element in document order and returns the finished sketch.
    func run() -> GeoGebraImportResult {
        for label in order {
            _ = object(for: label)
        }
        var document = SketchDocument()
        document.title = title.isEmpty ? String(localized: "Imported Sketch") : title
        document.objects = objects
        document.settings = settings
        return GeoGebraImportResult(document: document, warnings: warnings)
    }

    // MARK: - Resolution

    /// Returns the object for a file label, building it and its parents on first
    /// use. Nil when the label is unknown or its definition cannot be represented.
    private func object(for label: String) -> SketchObject? {
        if let existing = built[label] {
            return existing
        }
        guard let element = elements[label] else {
            return nil
        }
        guard building.insert(label).inserted else {
            return nil
        }
        defer {
            building.remove(label)
        }

        // Resolve the kind from the defining command, or from the raw element when
        // the object is free.
        let attemptsBefore = reportAttempts
        let resolved: ObjectKind?
        if let command = commands[label] {
            resolved = kind(for: command, element: element)
        } else {
            resolved = freeKind(for: element)
        }
        guard let kind = resolved else {
            // Keep one message per failure: a mapping that already said why does not
            // also need the generic skip line.
            if reportAttempts == attemptsBefore {
                report(String(format: String(localized: "Skipped %@ “%@”."),
                              element.type, label))
            }
            return nil
        }

        // A free point carries its position outside the kind.
        var object = SketchObject(kind: kind)
        object.label = element.label
        object.showLabel = element.showLabel
        object.visible = element.show
        object.isLocked = element.isFixed
        object.style = Self.style(for: element)
        object.order = nextOrder
        nextOrder += 1
        // A free point carries its position outside the kind; a point at infinity
        // (homogeneous z = 0) has no finite position to keep.
        if case .freePoint = kind, let coords = element.coords {
            guard abs(element.coordsZ) > 1e-12 else {
                report(String(format: String(localized: "Skipped point at infinity “%@”."),
                              label))
                return nil
            }
            object.position = point(from: coords, z: element.coordsZ)
        }
        objects.append(object)
        built[label] = object
        return object
    }

    /// The id of the object for a file label, building it when needed.
    private func id(_ label: String) -> UUID? {
        object(for: label)?.id
    }

    /// Builds an unlabelled helper object the user should not see, such as the
    /// centre of a circle drawn through two diameter points.
    private func helper(_ kind: ObjectKind, position: Vec2? = nil) -> UUID {
        var object = SketchObject(kind: kind)
        object.visible = false
        object.showLabel = false
        object.order = nextOrder
        nextOrder += 1
        object.position = position
        objects.append(object)
        return object.id
    }

    /// The ids of every input label, or nil when one of them cannot be built.
    private func ids(_ labels: [String]) -> [UUID]? {
        var result: [UUID] = []
        result.reserveCapacity(labels.count)
        for label in labels {
            guard let id = id(label) else {
                return nil
            }
            result.append(id)
        }
        return result
    }

    /// The two endpoints of a segment label, so a midpoint of a segment can read
    /// through to its points.
    private func endpoints(of label: String) -> (UUID, UUID)? {
        guard let command = commands[label],
              command.name == "Segment",
              command.inputs.count >= 2,
              let a = id(command.inputs[0]),
              let b = id(command.inputs[1]) else {
            return nil
        }
        return (a, b)
    }

    /// Whether a label already built resolves to a point. Used to reject a
    /// measurement the evaluator could not display.
    private func isPoint(_ label: String) -> Bool {
        guard let object = built[label] else {
            return false
        }
        switch object.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return true
        default:
            return false
        }
    }

    /// Whether a label already built is a path a length can be measured on.
    private func isPath(_ label: String) -> Bool {
        built[label]?.isPathLike ?? false
    }

    /// Whether a label already built is a polygon.
    private func isPolygon(_ label: String) -> Bool {
        guard let kind = built[label]?.kind else {
            return false
        }
        switch kind {
        case .polygon:
            return true
        default:
            return false
        }
    }

    /// Whether a label already built is a circle.
    private func isCircle(_ label: String) -> Bool {
        guard let kind = built[label]?.kind else {
            return false
        }
        switch kind {
        case .circle, .circleRadius:
            return true
        default:
            return false
        }
    }

    /// Whether a label already built is a polygon or a circle, the shapes with area.
    private func isAreaShape(_ label: String) -> Bool {
        isPolygon(label) || isCircle(label)
    }

    /// Whether a label already built is a straight path, whose slope is defined.
    private func isStraight(_ label: String) -> Bool {
        guard let kind = built[label]?.kind else {
            return false
        }
        switch kind {
        case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector:
            return true
        default:
            return false
        }
    }

    /// Notes a skipped object once, so a shared cause does not repeat.
    private func report(_ message: String) {
        reportAttempts += 1
        guard reported.insert(message).inserted else {
            return
        }
        warnings.append(message)
    }

    // MARK: - Command mapping

    /// Maps a GeoGebra command to the object kind this app draws for it.
    private func kind(for command: GeoGebraCommand, element: GeoGebraElement) -> ObjectKind? {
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
    private func measurement(_ kind: MeasureKind, _ labels: [String],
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
    private func parameter(_ element: GeoGebraElement) -> ObjectKind {
        let value = element.value ?? 0
        let minimum = element.sliderMinimum ?? value - 5
        let maximum = element.sliderMaximum ?? value + 5
        return .parameter(value: value, minimum: min(minimum, maximum),
                          maximum: max(minimum, maximum))
    }

    // MARK: - Free elements

    /// Maps an element that no command defines: a free point, a raw straight object,
    /// a fixed circle, a constant, text or a function.
    private func freeKind(for element: GeoGebraElement) -> ObjectKind? {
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
    private func freeStraight(_ element: GeoGebraElement, shape: StraightShape) -> ObjectKind? {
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
    private func freeCircle(_ element: GeoGebraElement) -> ObjectKind? {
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

    // MARK: - Point on path

    /// Finds the path parameter closest to `target`, so a point on a path stays
    /// constrained after import.
    private func parameter(on pathID: UUID, nearest target: Vec2) -> Double? {
        var evaluator = GeometryEval(objects: objects, settings: settings)
        guard let path = evaluator.evaluate(pathID).path else {
            return nil
        }
        switch path {
        case .segment(let a, let b):
            let t = projection(target, from: a, to: b)
            return min(max(t, 0), 1)
        case .ray(let a, let b):
            return max(projection(target, from: a, to: b), 0)
        case .line(let a, let b):
            return projection(target, from: a, to: b)
        case .circle(let center, _):
            return (target - center).angle
        case .arc, .polygon, .polyline:
            return sampledParameter(path, target: target)
        case .functionPlot:
            return nil
        }
    }

    /// The fraction along the straight path from `a` to `b` where `target` projects.
    private func projection(_ target: Vec2, from a: Vec2, to b: Vec2) -> Double {
        let direction = b - a
        let lengthSquared = direction.dot(direction)
        guard lengthSquared > 1e-12 else {
            return 0
        }
        return (target - a).dot(direction) / lengthSquared
    }

    /// Samples a path's 0–1 parameter and returns the closest fraction.
    private func sampledParameter(_ path: EvalPath, target: Vec2) -> Double? {
        let steps = 720
        var best: (parameter: Double, distance: Double)?
        for step in 0...steps {
            let parameter = Double(step) / Double(steps)
            guard let candidate = path.point(at: parameter) else {
                continue
            }
            let distance = candidate.distance(to: target)
            if let current = best, distance >= current.distance {
                continue
            }
            best = (parameter, distance)
        }
        return best?.parameter
    }

    // MARK: - Reading helpers

    /// Converts homogeneous coordinates to a point, dividing by `z` unless it is zero.
    private func point(from coords: Vec2, z: Double) -> Vec2 {
        abs(z) < 1e-12 ? coords : Vec2(coords.x / z, coords.y / z)
    }

    /// Fills the geometry fields the construction section leaves out from the
    /// kernel's copy of the same element.
    private static func merge(_ primary: GeoGebraElement,
                              _ fallback: GeoGebraElement?) -> GeoGebraElement {
        guard let fallback else {
            return primary
        }
        var merged = primary
        if !primary.hasShow, fallback.hasShow {
            merged.show = fallback.show
            merged.showLabel = fallback.showLabel
            merged.hasShow = true
        }
        if !primary.hasFix, fallback.hasFix {
            merged.isFixed = fallback.isFixed
            merged.hasFix = true
        }
        merged.coords = merged.coords ?? fallback.coords
        if primary.coords == nil {
            merged.coordsZ = fallback.coordsZ
        }
        merged.startPoint = merged.startPoint ?? fallback.startPoint
        merged.endPoint = merged.endPoint ?? fallback.endPoint
        merged.matrix = merged.matrix ?? fallback.matrix
        merged.value = merged.value ?? fallback.value
        merged.text = merged.text ?? fallback.text
        merged.expression = merged.expression ?? fallback.expression
        merged.sliderMinimum = merged.sliderMinimum ?? fallback.sliderMinimum
        merged.sliderMaximum = merged.sliderMaximum ?? fallback.sliderMaximum
        merged.color = merged.color ?? fallback.color
        merged.lineThickness = merged.lineThickness ?? fallback.lineThickness
        merged.lineType = merged.lineType ?? fallback.lineType
        merged.pointSize = merged.pointSize ?? fallback.pointSize
        merged.pointStyle = merged.pointStyle ?? fallback.pointStyle
        return merged
    }

    /// Reads the view's axes and grid flags and the horizontal scale.
    private static func settings(from root: GeoGebraNode) -> CanvasSettings {
        var settings = CanvasSettings()
        // The kernel carries the angle unit for the whole construction.
        if let unit = root.firstChild("kernel")?.firstChild("angleUnit")?.attribute("unit") {
            settings.angleUnit = unit.lowercased().hasPrefix("radian") ? .radians : .degrees
        }
        guard let view = root.firstChild("euclidianView") else {
            return settings
        }
        if let flags = view.firstChild("evSettings") {
            if let axes = flags.attribute("axes") {
                settings.axes = axes == "true"
            }
            if let grid = flags.attribute("grid") {
                settings.grid = grid == "true"
            }
        }
        if let coord = view.firstChild("coordSystem"), let scale = coord.number("scale"),
           scale.isFinite, scale > 0 {
            settings.scale = min(max(scale, GridMetrics.minimumScale),
                                 GridMetrics.maximumScale)
        }
        return settings
    }

    // MARK: - Style

    /// Converts the file's stroke, marker and fill attributes to an object style.
    private static func style(for element: GeoGebraElement) -> ObjectStyle {
        var style = ObjectStyle()
        if let color = element.color {
            style.color = color
        }
        if let thickness = element.lineThickness {
            style.lineWidth = lineWidth(forThickness: thickness)
        }
        if let type = element.lineType {
            switch type {
            case 0:
                style.dash = .solid
            case 2:
                style.dash = .dotted
            default:
                style.dash = .dashed
            }
        }
        if let size = element.pointSize {
            style.pointSize = min(max(3, 2 + size * 0.5), 9)
        }
        if let shape = element.pointStyle {
            style.pointShape = pointShape(shape)
        }
        style.fillOpacity = element.fillAlpha
        return style
    }

    /// Maps the 1–13 line thickness scale onto the inspector's five weights.
    private static func lineWidth(forThickness thickness: Double) -> Double {
        if thickness < 1.5 {
            return LineWeight.hairline.width
        }
        if thickness < 3.5 {
            return LineWeight.thin.width
        }
        if thickness < 5.5 {
            return LineWeight.regular.width
        }
        if thickness < 8.5 {
            return LineWeight.bold.width
        }
        return LineWeight.heavy.width
    }

    /// Maps the point-style code onto this app's marker shapes.
    private static func pointShape(_ code: Int) -> PointShape {
        switch code {
        case 1:
            return .cross
        case 2:
            return .hollow
        case 3:
            return .plus
        case 4:
            return .diamond
        case 5, 6:
            return .triangle
        case 7, 8:
            return .square
        default:
            return .filled
        }
    }
}
