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
    let elements: [String: GeoGebraElement]
    let commands: [String: GeoGebraCommand]
    let order: [String]
    let title: String
    let settings: CanvasSettings

    /// Objects already built, keyed by their file label, so a parent referenced
    /// twice is only built once.
    var built: [String: SketchObject] = [:]
    /// Labels being built right now, so a cyclic definition stops instead of
    /// recursing forever.
    var building: Set<String> = []
    var objects: [SketchObject] = []
    var warnings: [String] = []
    var reported: Set<String> = []
    /// How many reports were attempted, including repeats that the set folded
    /// away, so a caller can tell whether the failure was already explained.
    var reportAttempts = 0
    var nextOrder = 0

    /// A straight object's shape while its endpoint helpers are being created.
    enum StraightShape {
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
    func object(for label: String) -> SketchObject? {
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
    func id(_ label: String) -> UUID? {
        object(for: label)?.id
    }

    /// Builds an unlabelled helper object the user should not see, such as the
    /// centre of a circle drawn through two diameter points.
    func helper(_ kind: ObjectKind, position: Vec2? = nil) -> UUID {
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
    func ids(_ labels: [String]) -> [UUID]? {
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
    func endpoints(of label: String) -> (UUID, UUID)? {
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
    func isPoint(_ label: String) -> Bool {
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
    func isPath(_ label: String) -> Bool {
        built[label]?.isPathLike ?? false
    }

    /// Whether a label already built is a polygon.
    func isPolygon(_ label: String) -> Bool {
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
    func isCircle(_ label: String) -> Bool {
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
    func isAreaShape(_ label: String) -> Bool {
        isPolygon(label) || isCircle(label)
    }

    /// Whether a label already built is a straight path, whose slope is defined.
    func isStraight(_ label: String) -> Bool {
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
    func report(_ message: String) {
        reportAttempts += 1
        guard reported.insert(message).inserted else {
            return
        }
        warnings.append(message)
    }

    // MARK: - Point on path

    /// Finds the path parameter closest to `target`, so a point on a path stays
    /// constrained after import.
    func parameter(on pathID: UUID, nearest target: Vec2) -> Double? {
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
    func projection(_ target: Vec2, from a: Vec2, to b: Vec2) -> Double {
        let direction = b - a
        let lengthSquared = direction.dot(direction)
        guard lengthSquared > 1e-12 else {
            return 0
        }
        return (target - a).dot(direction) / lengthSquared
    }

    /// Samples a path's 0–1 parameter and returns the closest fraction.
    func sampledParameter(_ path: EvalPath, target: Vec2) -> Double? {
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
    func point(from coords: Vec2, z: Double) -> Vec2 {
        abs(z) < 1e-12 ? coords : Vec2(coords.x / z, coords.y / z)
    }

    /// Fills the geometry fields the construction section leaves out from the
    /// kernel's copy of the same element.
    static func merge(_ primary: GeoGebraElement,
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
    static func settings(from root: GeoGebraNode) -> CanvasSettings {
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
    static func style(for element: GeoGebraElement) -> ObjectStyle {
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
    static func lineWidth(forThickness thickness: Double) -> Double {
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
    static func pointShape(_ code: Int) -> PointShape {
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
