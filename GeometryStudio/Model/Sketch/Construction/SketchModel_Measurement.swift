// Measurement commands: measure, measure all and calculations.


import Foundation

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
                if let path = evaluator.path(id), path.length() != nil {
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
                  firstPath.length() != nil,
                  let second = secondPath.length() else {
                return false
            }
            return second > 1e-9
        case .length:
            guard let first = refs.first, let path = evaluator.path(first) else {
                return false
            }
            return path.length() != nil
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
    @discardableResult
    func addCalculation(expression: String) -> Bool {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, Expression(trimmed) != nil else {
            statusMessage = Strings.Status.expressionUnreadable
            return false
        }
        checkpoint(String(localized: "Add Calculation"))
        let id = commit(kind: .calculation(trimmed), label: "")
        selection = [id]
        statusMessage = Strings.Status.calculationAdded
        return true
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

}
