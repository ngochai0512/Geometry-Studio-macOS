// Measurement commands and the value text they produce.

import SwiftUI

extension SketchModel {

    // MARK: measurement commands

    /// Whether the selection can produce this measurement.
    /// Uses the same plan as the command, so menu and command cannot disagree.
    func canMeasure(_ kind: MeasureKind) -> Bool {
        var e = evaluator()
        if case .ready = measurementPlan(kind, evaluator: &e) {
            return true
        }
        return false
    }

    var canMeasureSelection: Bool {
        !selection.isEmpty
    }

    /// Measures the selection and adds the card.
    /// A refusal reports through the status message; a ready plan records one undo step and
    /// selects the new measurement.
    func measure(_ kind: MeasureKind) {
        var e = evaluator()
        switch measurementPlan(kind, evaluator: &e) {
        case .refused(let message):
            statusMessage = message
        case .ready(let refs):
            checkpoint(String(format: String(localized: "Measure %@"), kind.title))
            let id = commit(kind: .measurement(kind, refs: refs), label: "")
            selection = [id]
            statusMessage = String(format: String(localized: "%@ measured"), kind.title)
        }
    }

    private enum MeasurementPlan {
        case ready([UUID])
        case refused(String)
    }

    /// Resolves the selection into the refs a measurement needs.
    /// Collects points, paths and coordinate systems per kind, then checks them with
    /// `measurementFits`; the command and the menu share it, so they cannot disagree.
    private func measurementPlan(_ kind: MeasureKind,
                                 evaluator: inout GeometryEval) -> MeasurementPlan {
        let ids = selection
        var refs: [UUID] = []
        switch kind {
        case .distance:
            let pts = ids.filter { evaluator.evaluate($0).point != nil }
            guard pts.count >= 2 else {
                return .refused(Strings.Status.selectTwoPoints)
            }
            refs = Array(pts.prefix(2))
        case .length:
            var chosen: UUID?
            for id in ids {
                if let path = evaluator.path(id), path.length(settings: settings) != nil {
                    chosen = id
                    break
                }
            }
            guard let chosen else {
                return .refused(Strings.Status.selectAPathWithFiniteLength)
            }
            refs = [chosen]
        case .perimeter:
            var chosen: UUID?
            for id in ids {
                if let path = evaluator.path(id), case .polygon = path {
                    chosen = id
                    break
                }
            }
            guard let chosen else {
                return .refused(Strings.Status.selectAPolygon)
            }
            refs = [chosen]
        case .circumference, .radius:
            var chosen: UUID?
            for id in ids {
                if let path = evaluator.path(id), case .circle = path {
                    chosen = id
                    break
                }
            }
            guard let chosen else {
                return .refused(Strings.Status.selectACircle)
            }
            refs = [chosen]
        case .slope:
            var chosen: UUID?
            for id in ids {
                if let path = evaluator.path(id), path.straight != nil {
                    chosen = id
                    break
                }
            }
            guard let chosen else {
                return .refused(Strings.Status.selectAStraightObject)
            }
            refs = [chosen]
        case .equation:
            var chosen: UUID?
            for id in ids {
                guard let path = evaluator.path(id) else {
                    continue
                }
                if path.straight != nil {
                    chosen = id
                    break
                }
                if case .circle = path {
                    chosen = id
                    break
                }
            }
            guard let chosen else {
                return .refused(Strings.Status.selectALineOrCircle)
            }
            refs = [chosen]
        case .angle:
            let pts = ids.filter { evaluator.evaluate($0).point != nil }
            guard pts.count >= 3 else {
                return .refused(Strings.Status.selectThreePoints)
            }
            refs = Array(pts.prefix(3))
        case .arcAngle, .arcLength:
            guard let id = ids.first(where: { id in
                if case .arc = evaluator.evaluate(id).path {
                    return true
                }
                return false
            }) else {
                return .refused(Strings.Status.selectAnArc)
            }
            refs = [id]
        case .area:
            var chosen: UUID?
            for id in ids {
                guard let path = evaluator.path(id) else {
                    continue
                }
                if case .polygon = path {
                    chosen = id
                    break
                }
                if case .circle = path {
                    chosen = id
                    break
                }
            }
            guard let chosen else {
                return .refused(Strings.Status.selectAPolygonOrCircle)
            }
            refs = [chosen]
        case .ratio:
            let paths = ids.filter { evaluator.evaluate($0).path?.straight != nil }
            guard paths.count >= 2 else {
                return .refused(Strings.Status.selectTwoSegments)
            }
            refs = Array(paths.prefix(2))
        case .coordinates, .abscissa, .ordinate, .polarDistance, .polarDirection,
             .coordinateDistance:
            let pts = ids.filter { evaluator.evaluate($0).point != nil }
            let needed = kind == .coordinateDistance ? 2 : 1
            guard pts.count >= needed else {
                return .refused(needed == 2 ? Strings.Status.selectTwoPoints : Strings.Status.selectAPoint)
            }
            refs = kind == .coordinateDistance ? Array(pts.prefix(2)) : [pts[0]]
            if let system = ids.first(where: { id in
                if let object = objectByID(id), case .coordinateSystem = object.kind {
                    return true
                }
                return false
            }) {
                refs.append(system)
            }
        }
        guard measurementFits(kind, refs: refs, evaluator: &evaluator) else {
            return .refused(String(format: String(localized: "That selection cannot be measured as %@"), kind.title))
        }
        return .ready(refs)
    }

    /// Rejects a measurement whose selected objects cannot produce a value.
    /// Each kind checks the refs it needs and asks the evaluator for a real result, so no
    /// invisible measurement cards reach the canvas.
    private func measurementFits(_ kind: MeasureKind,
                                 refs: [UUID],
                                 evaluator: inout GeometryEval) -> Bool {
        switch kind {
        case .distance, .coordinateDistance:
            guard refs.count >= 2 else {
                return false
            }
            return evaluator.point(refs[0]) != nil && evaluator.point(refs[1]) != nil
        case .angle:
            guard refs.count >= 3 else {
                return false
            }
            return evaluator.point(refs[0]) != nil
                && evaluator.point(refs[1]) != nil
                && evaluator.point(refs[2]) != nil
        case .coordinates, .abscissa, .ordinate, .polarDistance, .polarDirection:
            guard let first = refs.first else {
                return false
            }
            return evaluator.point(first) != nil
        case .ratio:
            guard refs.count >= 2,
                  let firstPath = evaluator.path(refs[0]),
                  let secondPath = evaluator.path(refs[1]),
                  firstPath.length(settings: settings) != nil,
                  let second = secondPath.length(settings: settings) else {
                return false
            }
            return second > 1e-9
        case .length:
            guard let first = refs.first, let path = evaluator.path(first) else {
                return false
            }
            return path.length(settings: settings) != nil
        case .perimeter:
            guard let first = refs.first,
                  let path = evaluator.path(first),
                  case .polygon = path else {
                return false
            }
            return true
        case .circumference, .radius:
            guard let first = refs.first,
                  let path = evaluator.path(first),
                  case .circle = path else {
                return false
            }
            return true
        case .area:
            guard let first = refs.first, let path = evaluator.path(first) else {
                return false
            }
            switch path {
            case .polygon, .circle:
                return true
            default:
                return false
            }
        case .arcAngle, .arcLength:
            guard let first = refs.first,
                  let path = evaluator.path(first),
                  case .arc = path else {
                return false
            }
            return true
        case .slope:
            guard let first = refs.first, let path = evaluator.path(first) else {
                return false
            }
            return path.straight != nil
        case .equation:
            guard let first = refs.first, let path = evaluator.path(first) else {
                return false
            }
            if path.straight != nil {
                return true
            }
            if case .circle = path {
                return true
            }
            return false
        }
    }

    /// Adds a calculation card for the typed expression.
    /// Trims whitespace and ignores an empty expression rather than recording an undo step.
    func addCalculation(expression: String) {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }
        checkpoint(String(localized: "Add Calculation"))
        let id = commit(kind: .calculation(trimmed), label: "")
        selection = [id]
        statusMessage = Strings.Status.calculationAdded
    }

    /// Measures every selected object with one sensible measurement each.
    /// Points get coordinates, segments length, straight objects slope, circles circumference,
    /// arcs arc length and polygons area; all new cards share one undo step.
    func measureAll() {
        guard !selection.isEmpty else {
            statusMessage = Strings.Status.selectObjectsToMeasure
            return
        }
        // Choose one measurement for each selected kind.
        var plans: [(MeasureKind, [UUID])] = []
        var e = evaluator()
        for id in selection {
            guard let object = objectByID(id) else {
                continue
            }
            switch object.kind {
            case .freePoint, .pointOnPath, .midpoint, .intersection:
                plans.append((.coordinates, [id]))
            case .transformed, .locus:
                if e.evaluate(id).point != nil {
                    plans.append((.coordinates, [id]))
                }
            case .segment:
                plans.append((.length, [id]))
            case .ray, .line, .perpendicular, .parallel, .angleBisector,
                 .construction, .vector:
                plans.append((.slope, [id]))
            case .graph(.derivative), .graph(.tangent):
                plans.append((.slope, [id]))
            case .circle, .circleRadius:
                plans.append((.circumference, [id]))
            case .arcOnCircle, .arcThroughPoints:
                plans.append((.arcLength, [id]))
            case .polygon:
                plans.append((.area, [id]))
            case .angle(let a, let vertex, let c):
                plans.append((.angle, [a, vertex, c]))
            default:
                break
            }
        }
        guard !plans.isEmpty else {
            statusMessage = Strings.Status.noMeasurableObjectsAreSelected
            return
        }
        // Attach a selected coordinate system to the point readings.
        if let system = selection.first(where: { id in
            if let object = objectByID(id), case .coordinateSystem = object.kind {
                return true
            }
            return false
        }) {
            for index in plans.indices {
                switch plans[index].0 {
                case .coordinates, .abscissa, .ordinate, .polarDistance, .polarDirection:
                    plans[index].1.append(system)
                default:
                    break
                }
            }
        }
        // Drop the plans whose refs do not evaluate to a value.
        var validation = evaluator()
        var validPlans: [(MeasureKind, [UUID])] = []
        for plan in plans {
            if measurementFits(plan.0, refs: plan.1, evaluator: &validation) {
                validPlans.append(plan)
            }
        }
        guard !validPlans.isEmpty else {
            statusMessage = Strings.Status.noMeasurableObjectsAreSelected
            return
        }
        // Record one undo step, then create every card and select them all.
        checkpoint(String(localized: "Measure All"))
        var created: [UUID] = []
        for (kind, refs) in validPlans {
            created.append(commit(kind: .measurement(kind, refs: refs), label: ""))
        }
        selection = created
        statusMessage = Strings.Status.measurementsCreated(created.count)
    }

    // MARK: measurement tables

    /// The driver and columns a measurement table would use from the selection,
    /// or nil when it is missing a point on a path or a measurement.
    private func measurementTableSelection() -> (driver: UUID, measures: [UUID])? {
        var driver: UUID?
        var measures: [UUID] = []
        for object in selectedObjects {
            switch object.kind {
            case .pointOnPath:
                if driver == nil {
                    driver = object.id
                }
            case .measurement, .calculation:
                measures.append(object.id)
            default:
                break
            }
        }
        // A measurement that already reads a point on a path can supply the
        // driver on its own, so selecting the card is enough to tabulate it.
        if driver == nil {
            for id in measures {
                guard let measure = objectByID(id) else {
                    continue
                }
                let found = parents(of: measure).first { parentID in
                    guard let parent = objectByID(parentID) else {
                        return false
                    }
                    if case .pointOnPath = parent.kind {
                        return true
                    }
                    return false
                }
                if let found {
                    driver = found
                    break
                }
            }
        }
        guard let driver, !measures.isEmpty else {
            return nil
        }
        return (driver, measures)
    }

    /// True when the selection can become a table: a point on a path to drive it
    /// and at least one measurement or calculation to tabulate.
    var canAddMeasurementTable: Bool {
        measurementTableSelection() != nil
    }

    /// Adds a table that samples the selected measurements as the selected driver
    /// point moves along its path, in one undo step.
    func addMeasurementTable() {
        guard let plan = measurementTableSelection() else {
            statusMessage = Strings.Status.selectPathPointAndMeasurement
            return
        }
        checkpoint(String(localized: "Add Table"))
        var object = makeObject(kind: .table(driver: plan.driver, measures: plan.measures))
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.offset = Vec2(0.7, 0.7)
        object.showLabel = true
        objects.append(object)
        selection = [object.id]
        statusMessage = Strings.Status.tableAdded
    }

    struct SelectionMetrics {
        var area: Double
        var perimeter: Double
    }

    /// The readout beside the pointer while a point is dragged: its position in the sketch's
    /// length unit and precision, then up to three measurements that reference it.
    func dragReadout(for id: UUID) -> [(String, String)] {
        guard let object = objectByID(id), let point = evaluated(id).point else {
            return []
        }
        // Format the position in the sketch's length unit and precision.
        let unit = settings.lengthUnit
        let formatter = evaluator()
        let x = formatter.formatNumber(point.x / unit.perUnit, precision: settings.precision)
        let y = formatter.formatNumber(point.y / unit.perUnit, precision: settings.precision)
        var rows: [(String, String)] = [
            (object.label.isEmpty ? String(localized: "Point") : object.label, "(\(x),\(y))")
        ]
        // Append the measurements that reference this point, at most three.
        for measurement in objects {
            guard case .measurement(let kind, let refs) = measurement.kind,
                  refs.contains(id),
                  let text = evaluated(measurement.id).text else {
                continue
            }
            rows.append((measurement.label.isEmpty ? kind.title : measurement.label, text))
            if rows.count >= 4 {
                break
            }
        }
        return rows
    }

    /// Combined area and perimeter of the selected regions and paths, for the status bar.
    /// Polygon sides that are also selected segments count once, and rays and lines are
    /// skipped because they have no finite perimeter.
    func selectionMetrics() -> SelectionMetrics? {
        guard !selection.isEmpty else {
            return nil
        }
        var area = 0.0
        var perimeter = 0.0
        var e = evaluator()
        // Collect the polygon edges so their sides are not counted twice.
        var polygonEdges: Set<String> = []
        for id in selection {
            guard let object = objectByID(id), object.visible,
                  case .polygon(let vertices) = object.kind else {
                continue
            }
            for index in vertices.indices {
                polygonEdges.insert(edgeKey(vertices[index], vertices[(index + 1) % vertices.count]))
            }
        }
        // Accumulate area and perimeter from each visible selection member.
        for id in selection {
            guard let object = objectByID(id), object.visible else {
                continue
            }
            if case .segment(let a, let b) = object.kind,
               polygonEdges.contains(edgeKey(a, b)) {
                // A polygon already contributes this side's length.
                continue
            }
            let result = e.evaluate(id)
            if let fill = result.fill {
                area += polygonArea(of: fill)
            }
            if let path = result.path {
                switch path {
                case .polygon:
                    perimeter += path.length(settings: settings) ?? 0
                    area += polygonArea(of: path)
                case .circle(_, let radius):
                    area += Double.pi * radius * radius
                    perimeter += 2 * Double.pi * radius
                case .arc(_, let radius, _, let sweep):
                    perimeter += radius * abs(sweep)
                case .segment:
                    perimeter += path.length(settings: settings) ?? 0
                case .polyline:
                    perimeter += path.length(settings: settings) ?? 0
                case .ray, .line, .functionPlot:
                    break
                }
            }
        }
        guard area > 0 || perimeter > 0 else {
            return nil
        }
        return SelectionMetrics(area: area, perimeter: perimeter)
    }

    /// A key for an edge that ignores endpoint order, so A–B and B–A match.
    private func edgeKey(_ a: UUID, _ b: UUID) -> String {
        let first = a.uuidString
        let second = b.uuidString
        return first < second ? "\(first)|\(second)" : "\(second)|\(first)"
    }

    /// The area inside a polygon path by the shoelace formula; fewer than three points give 0.
    private func polygonArea(of path: EvalPath) -> Double {
        guard case .polygon(let points) = path, points.count >= 3 else {
            return 0
        }
        var sum = 0.0
        for index in points.indices {
            let a = points[index]
            let b = points[(index + 1) % points.count]
            sum += a.cross(b)
        }
        return abs(sum) / 2
    }

    /// The names a caption can embed through `{{name}}`, taken from the printed
    /// text of the sketch's measurements, calculations, parameters and angles.
    func hotTextNames() -> [String] {
        var eval = evaluator()
        return eval.hotTextNames()
    }

}
