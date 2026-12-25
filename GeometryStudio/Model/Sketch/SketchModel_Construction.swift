// Construction commands: midpoints, perpendiculars, circles, tangents and loci.

import SwiftUI

extension SketchModel {

    // MARK: availability

    /// Collects the selected objects into point, path, straight and circle IDs.
    /// Classifies everything in one evaluator pass so the menu predicates share the cost.
    private func selectionSnapshot() -> (points: [UUID], paths: [UUID],
                                         straights: [UUID], circles: [UUID]) {
        var e = evaluator()
        var points: [UUID] = []
        var paths: [UUID] = []
        var straights: [UUID] = []
        var circles: [UUID] = []
        for object in selectedObjects {
            let result = e.evaluate(object.id)
            if result.point != nil {
                points.append(object.id)
            }
            if let path = result.path {
                paths.append(object.id)
                if path.straight != nil {
                    straights.append(object.id)
                }
                if case .circle = path {
                    circles.append(object.id)
                }
            }
        }
        return (points, paths, straights, circles)
    }

    /// These mirror the guards in the commands, so a menu item is enabled only
    /// when its command can finish.
    var canConstructMidpoint: Bool {
        let s = selectionSnapshot()
        if s.points.count >= 2 {
            return true
        }
        guard let first = s.paths.first else {
            return false
        }
        return s.straights.contains(first)
    }

    var canConstructPerpendicular: Bool {
        let s = selectionSnapshot()
        return !s.points.isEmpty && !s.straights.isEmpty
    }

    var canConstructParallel: Bool {
        canConstructPerpendicular
    }

    var canConstructBisector: Bool {
        selectionSnapshot().points.count >= 3
    }

    var canConstructIntersection: Bool {
        selectionSnapshot().paths.count >= 2
    }

    var canConstructSegment: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructCircle: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructCircleRadius: Bool {
        !selectionSnapshot().points.isEmpty
    }

    var canConstructArcOnCircle: Bool {
        let s = selectionSnapshot()
        return !s.circles.isEmpty && s.points.count >= 2
    }

    var canConstructArcThroughPoints: Bool {
        selectionSnapshot().points.count >= 3
    }

    var canConstructPolygon: Bool {
        selectionSnapshot().points.count >= 3
    }

    var canConstructPointOnPath: Bool {
        !selectionSnapshot().paths.isEmpty
    }

    var canConstructPerpendicularBisector: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructTangents: Bool {
        let s = selectionSnapshot()
        if s.circles.count >= 2 {
            return true
        }
        return !s.circles.isEmpty && !s.points.isEmpty
    }

    var canConstructRadicalAxis: Bool {
        selectionSnapshot().circles.count >= 2
    }

    var canConstructVector: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructVectorSum: Bool {
        selection.compactMap { objectByID($0) }.filter { object in
            if case .vector = object.kind {
                return true
            }
            return false
        }.count >= 2
    }

    var canConstructLocus: Bool {
        let chosen = selection.compactMap { objectByID($0) }
        guard let driver = chosen.first(where: { object in
            if case .pointOnPath = object.kind {
                return true
            }
            return false
        }) else {
            return false
        }
        var probe = evaluator()
        return chosen.reversed().contains { object in
            object.id != driver.id && probe.evaluate(object.id).point != nil
        }
    }

    // MARK: construction commands

    /// Returns the IDs of the selected objects that evaluate to a point.
    func selectedPoints() -> [UUID] {
        selectedObjects.filter { object in
            var e = evaluator()
            return e.evaluate(object.id).point != nil
        }.map(\.id)
    }

    /// Returns the IDs of the selected objects that evaluate to a path, whether straight,
    /// circle or plot.
    func selectedPaths() -> [UUID] {
        selectedObjects.filter { object in
            var e = evaluator()
            return e.evaluate(object.id).path != nil
        }.map(\.id)
    }

    /// Returns the IDs of the selected objects whose path carries a straight, so circles and
    /// plots drop out.
    func selectedStraights() -> [UUID] {
        selectedObjects.filter { object in
            var e = evaluator()
            guard let p = e.evaluate(object.id).path?.straight else {
                return false
            }
            _ = p
            return true
        }.map(\.id)
    }

    /// Creates a midpoint from two selected points, or from the ends of a selected straight.
    /// Inserts silent endpoints at the straight's ends, and reports through `statusMessage`
    /// when the selection fits neither case.
    func constructMidpoint() {
        // Two selected points give the midpoint directly.
        let pts = selectedPoints()
        if pts.count >= 2 {
            checkpoint(String(localized: "Construct Midpoint"))
            let id = commit(kind: .midpoint(a: pts[0], b: pts[1]), label: labelForNewPoint())
            selection = [id]
            statusMessage = Strings.Status.midpointCreated
            return
        }
        // A single straight uses points inserted silently at its two ends.
        var e = evaluator()
        if let pathID = selectedPaths().first, let s = e.path(pathID)?.straight {
            checkpoint(String(localized: "Construct Midpoint"))
            let a = ensureSilentPoint(at: s.a)
            let b = ensureSilentPoint(at: s.b)
            let id = commit(kind: .midpoint(a: a, b: b), label: labelForNewPoint())
            selection = [id]
            statusMessage = Strings.Status.midpointCreated
            return
        }
        statusMessage = Strings.Status.selectTwoPointsOrASegmentFirst
    }

    /// Creates the perpendicular to the first selected straight through the first selected point.
    /// Reports through `statusMessage` when either is missing.
    func constructPerpendicular() {
        let points = selectedPoints()
        let straights = selectedStraights()
        guard let point = points.first, let line = straights.first else {
            statusMessage = Strings.Status.selectAPointAndAStraightObject
            return
        }
        checkpoint(String(localized: "Construct Perpendicular"))
        let id = commit(kind: .perpendicular(line: line, point: point), label: "")
        selection = [id]
        statusMessage = Strings.Status.perpendicularCreated
    }

    /// Creates the parallel to the first selected straight through the first selected point.
    /// Reports through `statusMessage` when either is missing.
    func constructParallel() {
        let points = selectedPoints()
        let straights = selectedStraights()
        guard let point = points.first, let line = straights.first else {
            statusMessage = Strings.Status.selectAPointAndAStraightObject
            return
        }
        checkpoint(String(localized: "Construct Parallel"))
        let id = commit(kind: .parallel(line: line, point: point), label: "")
        selection = [id]
        statusMessage = Strings.Status.parallelCreated
    }

    /// Creates the angle bisector of three selected points.
    /// The second point is the vertex, so the selection order matters.
    func constructBisector() {
        let pts = selectedPoints()
        guard pts.count >= 3 else {
            statusMessage = Strings.Status.selectBisectorPoints
            return
        }
        checkpoint(String(localized: "Construct Angle Bisector"))
        let id = commit(kind: .angleBisector(a: pts[0], vertex: pts[1], c: pts[2]), label: "")
        selection = [id]
        statusMessage = Strings.Status.angleBisectorCreated
    }

    /// Creates a point at each crossing of the first two selected paths.
    /// With a function plot in the pair, keeps only crossings in the visible rectangle,
    /// capped at `SketchMetrics.constructedIntersectionLimit`.
    func constructIntersection() {
        // Resolve the two paths to evaluate.
        let paths = selectedPaths()
        guard paths.count >= 2 else {
            statusMessage = Strings.Status.selectTwoPathsFirst
            return
        }
        var e = evaluator()
        guard e.path(paths[0]) != nil, e.path(paths[1]) != nil else {
            return
        }
        let hits = e.intersections(between: paths[0], and: paths[1])
        guard !hits.isEmpty else {
            statusMessage = Strings.Status.thoseObjectsDoNotMeet
            return
        }
        // Two plots can meet many times across the plane; construct the ones in
        // view so the canvas does not fill with off-screen points.
        var chosen = Array(hits.enumerated())
        if paths.contains(where: isFunctionPlot) {
            let rect = visibleRect(size: canvasSize)
            chosen = Array(chosen.filter { rect.contains($0.element) }
                .prefix(SketchMetrics.constructedIntersectionLimit))
        }
        guard !chosen.isEmpty else {
            statusMessage = Strings.Status.noIntersectionInView
            return
        }
        checkpoint(String(localized: "Construct Intersection"))
        // Commit one point per surviving crossing, stored at the hit position.
        var created: [UUID] = []
        for (index, hit) in chosen {
            let id = commit(kind: .intersection(a: paths[0], b: paths[1], index: index),
                            label: labelForNewPoint())
            if let i = self.index(of: id) {
                objects[i].position = hit
            }
            created.append(id)
        }
        selection = created
        statusMessage = Strings.Status.intersectionsCreated(created.count)
    }

    /// Returns whether the object is a function plot, read from its stored kind without
    /// evaluating it.
    private func isFunctionPlot(_ id: UUID) -> Bool {
        if case .functionPlot = objectByID(id)?.kind {
            return true
        }
        return false
    }

    /// Joins the selected points into a chain of segments, one per neighbouring pair in
    /// selection order.
    func constructSegment() {
        let pts = selectedPoints()
        guard pts.count >= 2 else {
            statusMessage = Strings.Status.selectAtLeastTwoPoints
            return
        }
        checkpoint(String(localized: "Construct Segment"))
        var created: [UUID] = []
        for i in 0..<(pts.count - 1) {
            created.append(commit(kind: .segment(a: pts[i], b: pts[i + 1]), label: ""))
        }
        selection = created
        statusMessage = Strings.Status.segmentCreated
    }

    /// Creates a circle centred on the first selected point through the second.
    /// Needs at least two points.
    func constructCircle() {
        let pts = selectedPoints()
        guard pts.count >= 2 else {
            statusMessage = Strings.Status.selectCenterAndCirclePoint
            return
        }
        checkpoint(String(localized: "Construct Circle"))
        let id = commit(kind: .circle(center: pts[0], through: pts[1]), label: "")
        selection = [id]
        statusMessage = Strings.Status.circleCreated
    }

    /// Creates a circle at the first selected point with a typed radius.
    /// Converts it from the display unit with `settings.lengthUnit.perUnit` and rejects a
    /// radius that is not finite or not greater than zero.
    func constructCircleRadius(_ displayRadius: Double) {
        guard let center = selectedPoints().first else {
            statusMessage = Strings.Status.selectACenterPointFirst
            return
        }
        let radius = displayRadius * settings.lengthUnit.perUnit
        guard radius.isFinite, radius > 0 else {
            statusMessage = Strings.Status.enterPositiveRadius
            return
        }
        checkpoint(String(localized: "Construct Circle by Radius"))
        let id = commit(kind: .circleRadius(center: center, radius: radius), label: "")
        selection = [id]
        statusMessage = Strings.Status.circleCreated
    }

    /// Creates an arc on the selected circle between two selected points.
    /// Sweeps counter-clockwise from the first point and rejects a sweep that closes
    /// the circle to within 1e-9.
    func constructArcOnCircle() {
        guard let circle = selectedObjects.first(where: { object in
            switch object.kind {
            case .circle, .circleRadius:
                return true
            default:
                return false
            }
        }) else {
            statusMessage = Strings.Status.selectCircleAndTwoPoints
            return
        }
        let pts = selectedPoints()
        guard pts.count >= 2 else {
            statusMessage = Strings.Status.selectCircleAndTwoPoints
            return
        }
        var e = evaluator()
        guard let circlePath = e.path(circle.id),
              case .circle(let center, _) = circlePath,
              let ps = e.point(pts[0]),
              let pe = e.point(pts[1]) else {
            statusMessage = Strings.Status.selectCircleAndTwoPoints
            return
        }
        let start = (ps - center).angle
        var sweep = (pe - center).angle - start
        while sweep <= 1e-9 {
            sweep += 2 * .pi
        }
        guard sweep < 2 * .pi - 1e-9 else {
            statusMessage = Strings.Status.chooseDifferentPointsOnCircle
            return
        }
        checkpoint(String(localized: "Construct Arc"))
        let id = commit(kind: .arcOnCircle(circle: circle.id, start: pts[0], end: pts[1]),
                        label: "")
        selection = [id]
        statusMessage = Strings.Status.arcCreated
    }

    /// Creates the arc through three selected points: start, through and end.
    /// Rejects collinear points by testing the two chords' cross product against 1e-9.
    func constructArcThroughPoints() {
        let pts = selectedPoints()
        guard pts.count >= 3 else {
            statusMessage = Strings.Status.selectArcPointsInOrder
            return
        }
        var e = evaluator()
        guard let a = e.point(pts[0]), let b = e.point(pts[1]), let c = e.point(pts[2]) else {
            statusMessage = Strings.Status.selectArcPointsInOrder
            return
        }
        guard abs((b - a).cross(c - a)) > 1e-9 else {
            statusMessage = Strings.Status.thosePointsAreCollinear
            return
        }
        checkpoint(String(localized: "Construct Arc"))
        let id = commit(kind: .arcThroughPoints(a: pts[0], b: pts[1], c: pts[2]), label: "")
        selection = [id]
        statusMessage = Strings.Status.arcCreated
    }

    /// Creates a closed polygon whose vertices are the selected points, in selection order.
    func constructPolygon() {
        let pts = selectedPoints()
        guard pts.count >= 3 else {
            statusMessage = Strings.Status.selectAtLeastThreePoints
            return
        }
        checkpoint(String(localized: "Construct Polygon"))
        let id = commit(kind: .polygon(vertices: pts), label: "")
        selection = [id]
        statusMessage = Strings.Status.polygonCreated
    }

    /// Attaches a point to the first selected path at the pointer.
    /// A function plot takes an x value, falling back to the first x in view that
    /// evaluates (160 samples across the visible rectangle); other paths use the nearest
    /// parameter.
    func constructPointOnPath() {
        // Resolve the path and the point of attachment.
        guard let id = selectedPaths().first, let object = objectByID(id) else {
            statusMessage = Strings.Status.selectAPathFirst
            return
        }
        _ = object
        var e = evaluator()
        guard let path = e.path(id) else {
            return
        }
        let param: Double
        let location = hoverWorld ?? lastPointerWorld ?? settings.center
        // A plot is parameterised by x, so keep the pointer's x when it evaluates.
        if case .functionPlot(let expression) = path {
            var candidate = location.x
            if var parser = Expression(expression) {
                parser.usePlotUnits()
                if parser.evaluate(x: candidate) == nil {
                    let rect = visibleRect(size: canvasSize)
                    let samples = 160
                    let step = max((rect.maxX - rect.minX) / Double(samples), 0.01)
                    var x = rect.minX
                    while x <= rect.maxX {
                        if parser.evaluate(x: x) != nil {
                            candidate = x
                            break
                        }
                        x += step
                    }
                }
            }
            param = candidate
        } else {
            param = path.nearestParam(to: location)
        }
        checkpoint(String(localized: "Construct Point on Path"))
        // Record the point at the resolved parameter.
        let newID = commit(kind: .pointOnPath(path: id, param: param),
                            label: labelForNewPoint())
        selection = [newID]
        statusMessage = Strings.Status.pointAttachedToThePath
    }

    /// Returns an existing point near `p`, or appends a new free point there.
    /// Reuses a point within 0.04 world units and labels a new one with the next point label.
    func ensureSilentPoint(at p: Vec2) -> UUID {
        if let id = existingPoint(near: p, tolerance: 0.04) {
            return id
        }
        var object = makeObject(kind: .freePoint)
        object.position = p
        object.label = labelForNewPoint()
        object.order = (objects.map(\.order).max() ?? 0) + 1
        objects.append(object)
        return object.id
    }

    /// Appends a new object of the given kind and returns its ID.
    /// Sets the label and order, and shows the label only when `isLabelWorthy` accepts the kind.
    func commit(kind: ObjectKind, label: String) -> UUID {
        var object = makeObject(kind: kind)
        object.label = label
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.showLabel = isLabelWorthy(kind)
        objects.append(object)
        return object.id
    }

    // MARK: parameters, constructors, vectors and coordinate systems

    /// Adds a parameter with value 1 over 0…10, names it with the next free letter,
    /// places it at the pointer and selects it.
    func addParameter() {
        let name = nextParameterName()
        checkpoint(String(localized: "Add Parameter"))
        var object = makeObject(kind: .parameter(value: 1, minimum: 0, maximum: 10))
        object.label = name
        object.position = hoverWorld ?? lastPointerWorld ?? settings.center
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.showLabel = true
        objects.append(object)
        selection = [object.id]
        statusMessage = Strings.Status.parameterCreated(name)
    }

    /// Picks an unused parameter name: letters a–z first, then `p1`, `p2` and so on.
    private func nextParameterName() -> String {
        let used = Set(objects.compactMap { object -> String? in
            guard case .parameter = object.kind else {
                return nil
            }
            return object.label
        })
        for letter in "abcdefghijklmnopqrstuvwxyz" {
            let name = String(letter)
            if !used.contains(name) {
                return name
            }
        }
        var index = 1
        while true {
            let name = "p\(index)"
            if !used.contains(name) {
                return name
            }
            index += 1
        }
    }

    /// Creates the perpendicular bisector of the first two selected points.
    /// Stores a construction that refers to the two endpoints.
    func constructPerpendicularBisector() {
        let points = selectedPoints()
        guard points.count >= 2 else {
            statusMessage = Strings.Status.selectTwoPoints
            return
        }
        checkpoint(String(localized: "Construct Perpendicular Bisector"))
        let id = commit(kind: .construction(.perpendicularBisector(a: points[0], b: points[1])),
                        label: "")
        selection = [id]
        statusMessage = Strings.Status.perpendicularBisectorCreated
    }

    /// Creates the tangents between two selected circles, or from a point to a circle.
    /// Commits all four common tangents, or the two through the point, then drops the
    /// ones the evaluator cannot resolve.
    func constructTangents() {
        // Collect the circles in the selection.
        var e = evaluator()
        var circles: [UUID] = []
        for object in selectedObjects {
            if case .circle = e.path(object.id) {
                circles.append(object.id)
            }
        }
        let points = selectedPoints()
        // Two circles share four common tangents; keep only the resolvable ones.
        if circles.count >= 2 {
            checkpoint(String(localized: "Construct Common Tangents"))
            var created: [UUID] = []
            for index in 0..<4 {
                created.append(commit(
                    kind: .construction(.tangentCircleToCircle(a: circles[0], b: circles[1], index: index)),
                    label: ""
                ))
            }
            var eval = evaluator()
            let valid = created.filter { eval.path($0) != nil }
            if valid.count != created.count {
                objects.removeAll { created.contains($0.id) && !valid.contains($0.id) }
            }
            selection = valid
            statusMessage = Strings.Status.commonTangentsCreated(valid.count)
            return
        }
        // A point and a circle give two tangents through that point.
        if let point = points.first, let circle = circles.first {
            checkpoint(String(localized: "Construct Tangents"))
            var created: [UUID] = []
            for index in 0..<2 {
                created.append(commit(
                    kind: .construction(.tangentPointToCircle(point: point, circle: circle, index: index)),
                    label: ""
                ))
            }
            var eval = evaluator()
            let valid = created.filter { eval.path($0) != nil }
            if valid.count != created.count {
                objects.removeAll { created.contains($0.id) && !valid.contains($0.id) }
            }
            selection = valid
            statusMessage = Strings.Status.tangentsCreated(valid.count)
            return
        }
        statusMessage = Strings.Status.selectTangentInputs
    }

    /// Creates the radical axis of the first two selected circles.
    /// Needs two circle paths and commits a construction that refers to both.
    func constructRadicalAxis() {
        var e = evaluator()
        var circles: [UUID] = []
        for object in selectedObjects {
            if case .circle = e.path(object.id) {
                circles.append(object.id)
            }
        }
        guard circles.count >= 2 else {
            statusMessage = Strings.Status.selectTwoCircles
            return
        }
        checkpoint(String(localized: "Construct Radical Axis"))
        let id = commit(kind: .construction(.radicalAxis(a: circles[0], b: circles[1])), label: "")
        selection = [id]
        statusMessage = Strings.Status.radicalAxisCreated
    }

    /// Creates a vector from the first two selected points, tail then head.
    /// Reports through `statusMessage` when fewer than two points are selected.
    func constructVector() {
        let points = selectedPoints()
        guard points.count >= 2 else {
            statusMessage = Strings.Status.selectATailAndAHeadPoint
            return
        }
        checkpoint(String(localized: "Construct Vector"))
        let id = commit(kind: .vector(.fromPoints(from: points[0], to: points[1])), label: "")
        selection = [id]
        statusMessage = Strings.Status.vectorCreated
    }

    /// Creates the sum or difference of the first two selected vectors.
    /// `subtract` picks the difference, and the commit refers to both operands.
    func constructVectorSum(subtract: Bool) {
        let vectors = selectedObjects.filter { object in
            if case .vector = object.kind {
                return true
            }
            return false
        }
        guard vectors.count >= 2 else {
            statusMessage = Strings.Status.selectTwoVectors
            return
        }
        checkpoint(subtract
                    ? Strings.Undo.constructVectorDifference
                    : Strings.Undo.constructVectorSum)
        let id = commit(kind: .vector(.sum(a: vectors[0].id, b: vectors[1].id, subtract: subtract)),
                        label: "")
        selection = [id]
        statusMessage = subtract
            ? Strings.Status.vectorDifferenceCreated
            : Strings.Status.vectorSumCreated
    }

    /// Adds a coordinate system of the given kind at the first selected point, or at a silent
    /// point under the pointer.
    /// Sizes its cell with `GridMetrics.spacing` for the current scale and length unit.
    func constructCoordinateSystem(_ kind: CoordinateKind) {
        checkpoint(String(localized: "Add Coordinate System"))
        // Anchor at the selected point, or insert one at the pointer or view centre.
        let origin = selectedPoints().first
            ?? ensureSilentPoint(at: hoverWorld ?? lastPointerWorld ?? settings.center)
        // Match the label spacing to the current grid's minor cell.
        let step = GridMetrics.spacing(pointsPerWorldUnit: settings.scale,
                                       worldUnitsPerDisplayUnit: settings.lengthUnit.perUnit).minor
        // Commit the system in the sketch's display unit.
        let id = commit(kind: .coordinateSystem(kind: kind, origin: origin,
                                                step: step, unit: settings.lengthUnit),
                        label: "")
        selection = [id]
        statusMessage = String(format: String(localized: "%@ coordinate system created"), kind.title)
    }

    /// Graph extras need a function plot in the selection or a current one.
    var canPlotFromFunction: Bool {
        currentFunctionExpression() != nil
    }

    // MARK: graph

    /// Plots a function from its expression text.
    /// Trims the whitespace, refuses text `Expression` cannot parse, and commits an
    /// unlabelled plot.
    func addFunctionPlot(expression: String) {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, Expression(trimmed) != nil else {
            statusMessage = Strings.Status.expressionUnreadable
            return
        }
        checkpoint(String(localized: "Plot Function"))
        let id = commit(kind: .functionPlot(trimmed), label: "")
        selection = [id]
        statusMessage = Strings.Status.functionPlotted
    }

    /// Returns the expression of the function plot the graph commands extend.
    /// Prefers a selected plot, then the first visible one, and returns nil when there is none.
    private func currentFunctionExpression() -> String? {
        for object in selectedObjects {
            if case .functionPlot(let expression) = object.kind {
                return expression
            }
        }
        for object in objects where object.visible {
            if case .functionPlot(let expression) = object.kind {
                return expression
            }
        }
        return nil
    }

    /// Returns the function plot object the graph commands extend.
    /// Prefers a selected plot, then the first one in `objects` whether visible or not.
    private func currentFunctionObject() -> SketchObject? {
        if let selected = selectedObjects.first(where: { object in
            if case .functionPlot = object.kind {
                return true
            }
            return false
        }) {
            return selected
        }
        return objects.first(where: { object in
            if case .functionPlot = object.kind {
                return true
            }
            return false
        })
    }

    /// Plots the derivative of the current function as an unlabelled graph and selects it.
    func addDerivativePlot() {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        checkpoint(String(localized: "Plot Derivative"))
        let id = commit(kind: .graph(.derivative(source)), label: "")
        selection = [id]
        statusMessage = Strings.Status.derivativePlotted
    }

    /// Shades the definite integral of the current function, defaulting to -5 to 5.
    /// Rejects non-finite bounds or a span of 1e-6 or less.
    func addIntegralPlot(from: Double = -5, to: Double = 5) {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        guard from.isFinite, to.isFinite, abs(to - from) > 1e-6 else {
            statusMessage = Strings.Status.chooseAValidInterval
            return
        }
        checkpoint(String(localized: "Shade Integral"))
        let id = commit(kind: .graph(.integral(source, from: from, to: to)), label: "")
        selection = [id]
        statusMessage = Strings.Status.integralShaded
    }

    /// Plots the tangent to the current function at one x value.
    /// Uses the given x, else the x of a selected point, else 0, and rejects a non-finite value.
    func addTangentAt(_ x: Double? = nil) {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        let selectedX = selectedPoints().first.flatMap { objectByID($0)?.position?.x }
        let at = x ?? selectedX ?? 0
        guard at.isFinite else {
            statusMessage = Strings.Status.chooseAValidX
            return
        }
        checkpoint(String(localized: "Plot Tangent"))
        let id = commit(kind: .graph(.tangent(source, x: at)), label: "")
        selection = [id]
        statusMessage = Strings.Status.tangentPlotted
    }

    /// Adds a value table for the current function, defaulting to -5 to 5 in steps of 1.
    /// Rejects a non-finite or near-zero step (1e-6 or less).
    func addValueTable(from: Double = -5, to: Double = 5, step: Double = 1) {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        guard step.isFinite, abs(step) > 1e-6 else {
            statusMessage = Strings.Status.chooseAValidStep
            return
        }
        checkpoint(String(localized: "Add Value Table"))
        let id = commit(kind: .graph(.table(source, from: from, to: to, step: step)), label: "")
        selection = [id]
        statusMessage = Strings.Status.valueTableCreated
    }

    /// Finds the roots of the current function and marks them as points on its path.
    /// Searches -20 to 20 with `numericalRoots` and labels each point with `labelForNewPoint()`.
    func findFunctionRoots() {
        // Locate the function plot to inspect.
        guard let plot = currentFunctionObject(),
              case .functionPlot(let source) = plot.kind else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        let roots = numericalRoots(source, from: -20, to: 20)
        guard !roots.isEmpty else {
            statusMessage = Strings.Status.noRootsFoundInTheVisibleRange
            return
        }
        checkpoint(String(localized: "Find Roots"))
        // Attach a point to the plot at each surviving root.
        let created = roots.map {
            commit(kind: .pointOnPath(path: plot.id, param: $0), label: labelForNewPoint())
        }
        selection = created
        statusMessage = Strings.Status.rootsFound(created.count)
    }

    /// Finds where two selected function plots cross and marks those points.
    /// Searches the difference of the two expressions from -20 to 20 with `numericalRoots`
    /// and attaches each root to the first plot.
    func findFunctionIntersections() {
        // Collect the two plots whose crossings are wanted.
        let plots = selectedObjects.filter { object in
            if case .functionPlot = object.kind {
                return true
            }
            return false
        }
        guard plots.count >= 2 else {
            statusMessage = Strings.Status.selectTwoFunctionPlots
            return
        }
        guard case .functionPlot(let firstExpression) = plots[0].kind,
              case .functionPlot(let secondExpression) = plots[1].kind else {
            return
        }
        // A crossing is a root of the first function minus the second.
        let difference = "((\(firstExpression)) - (\(secondExpression)))"
        let roots = numericalRoots(difference, from: -20, to: 20)
        guard !roots.isEmpty else {
            statusMessage = Strings.Status.noIntersectionsFoundInTheVisibleRange
            return
        }
        checkpoint(String(localized: "Find Intersections"))
        // Attach a point to the first plot at each crossing.
        let created = roots.map { x in
            commit(kind: .pointOnPath(path: plots[0].id, param: x),
                   label: labelForNewPoint())
        }
        selection = created
        statusMessage = Strings.Status.intersectionsFound(created.count)
    }

    /// Evaluates a function source at one x in radians, matching how the plot is
    /// drawn, and parses the text on each call.
    /// Returns nil when the text does not parse or the value is undefined.
    private func functionValue(_ source: String, at x: Double) -> Double? {
        guard var parser = Expression(source) else {
            return nil
        }
        parser.usePlotUnits()
        return parser.evaluate(x: x)
    }

    /// Scans a function for roots between two x bounds.
    /// Walks the interval in 0.1 steps, bisects each sign change 40 times and drops
    /// duplicates closer than 1e-4.
    private func numericalRoots(_ source: String, from: Double, to: Double) -> [Double] {
        // Walk the interval looking for zeros and sign changes.
        let step = 0.1
        var roots: [Double] = []
        var x = from
        var previous = functionValue(source, at: x)
        while x < to {
            let next = x + step
            let value = functionValue(source, at: next)
            if let a = previous, let b = value {
                if abs(a) < 1e-9 {
                    roots.append(x)
                }
                // Bisect a crossing until the bracket is tiny.
                if a * b < 0 {
                    var low = x
                    var high = next
                    for _ in 0..<40 {
                        let middle = (low + high) / 2
                        guard let middleValue = functionValue(source, at: middle) else {
                            break
                        }
                        if (a < 0 && middleValue < 0) || (a > 0 && middleValue > 0) {
                            low = middle
                        } else {
                            high = middle
                        }
                    }
                    roots.append((low + high) / 2)
                }
            }
            previous = value
            x = next
        }
        // Merge roots the sampling found more than once.
        var unique: [Double] = []
        for root in roots where !unique.contains(where: { abs($0 - root) < 1e-4 }) {
            unique.append(root)
        }
        return unique
    }

    // MARK: protocol

    /// Lists the construction steps in the order they were built.
    /// Sorts by `order` and append position, then asks the evaluator for each definition.
    func constructionProtocol() -> [String] {
        let eval = evaluator()
        let ordered = objects.enumerated()
            .sorted { left, right in
                if left.element.order == right.element.order {
                    return left.offset < right.offset
                }
                return left.element.order < right.element.order
            }
            .map { $0.element }
        return ordered.map { eval.definition(of: $0.id) }
    }

    // MARK: custom tools

    /// Whether the selection can become a tool: its construction must contain
    /// at least one free point and one construction step.
    var canCreateCustomTool: Bool {
        guard !selection.isEmpty else {
            return false
        }
        let included = customToolAncestors()
        let inputs = included.filter(isFreePoint)
        return !inputs.isEmpty && inputs.count < included.count
    }

    /// Saves the selected construction as a reusable tool. Reports why the
    /// selection cannot be used, and returns false in that case.
    @discardableResult
    func createCustomTool(named rawName: String) -> Bool {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            statusMessage = Strings.Status.nameTheToolFirst
            return false
        }
        let included = customToolAncestors()
        guard !included.isEmpty else {
            statusMessage = Strings.Status.selectAConstructionFirst
            return false
        }
        let inputObjects = included.filter(isFreePoint)
        guard !inputObjects.isEmpty else {
            statusMessage = Strings.Status.toolNeedsPointInput
            return false
        }
        let steps = included.filter { !isFreePoint($0) }
        guard !steps.isEmpty else {
            statusMessage = Strings.Status.toolNeedsConstructionStep
            return false
        }
        // Give every input a placeholder id; the template refers to placeholders.
        var placeholders: [UUID: UUID] = [:]
        var inputs: [CustomTool.Input] = []
        for (index, object) in inputObjects.enumerated() {
            let placeholder = UUID()
            placeholders[object.id] = placeholder
            inputs.append(CustomTool.Input(
                id: placeholder,
                name: object.label.isEmpty ? "Input \(index + 1)" : object.label,
                kind: .point
            ))
        }
        let template = steps.map { object -> SketchObject in
            var copy = object
            copy.kind = remappedKind(object.kind, using: placeholders)
            return copy
        }
        // The outputs are what the user selected; otherwise the construction's
        // topmost steps.
        let references = Set(template.flatMap { parents(of: $0) })
        let leaves = template.map(\.id).filter { !references.contains($0) }
        let selectedOutputs = included
            .filter { selection.contains($0.id) && !isFreePoint($0) }
            .map(\.id)
        let outputs = selectedOutputs.isEmpty
            ? (leaves.isEmpty ? template.map(\.id) : leaves)
            : selectedOutputs
        let tool = CustomTool(
            name: name,
            inputs: inputs,
            template: template,
            outputs: outputs
        )
        checkpoint(String(localized: "Create Tool"))
        customTools.append(tool)
        statusMessage = Strings.Status.toolCreated(name)
        return true
    }

    /// Removes a saved tool and makes the change undoable.
    func deleteCustomTool(_ id: UUID) {
        guard customTools.contains(where: { $0.id == id }) else {
            return
        }
        checkpoint(String(localized: "Delete Tool"))
        customTools.removeAll { $0.id == id }
        statusMessage = Strings.Status.toolDeleted
    }

    /// Whether the selection has the right number and kind of points for the tool.
    func canApplyCustomTool(_ tool: CustomTool) -> Bool {
        guard tool.inputs.allSatisfy({ $0.kind == .point }), !tool.template.isEmpty else {
            return false
        }
        let selected = objects.filter { selection.contains($0.id) }
        return selected.count == tool.inputs.count && selected.allSatisfy(\.isPointLike)
    }

    /// Rebuilds the tool on the selected points and selects its outputs.
    /// Returns false, with a status message, when the selection does not match.
    @discardableResult
    func applyCustomTool(_ id: UUID) -> Bool {
        guard let tool = customTools.first(where: { $0.id == id }) else {
            return false
        }
        guard tool.inputs.allSatisfy({ $0.kind == .point }), !tool.template.isEmpty else {
            statusMessage = Strings.Status.toolNeedsPointInputs(tool.name)
            return false
        }
        let points = selectedToolObjects().filter(\.isPointLike)
        guard points.count == tool.inputs.count, points.count == selection.count else {
            let count = tool.inputs.count
            statusMessage = Strings.Status.selectPointsForTool(count, tool.name)
            return false
        }
        checkpoint(String(format: String(localized: "Apply %@"), tool.name))
        // Map placeholders to the selected points and template ids to copies.
        var mapping: [UUID: UUID] = [:]
        for (index, input) in tool.inputs.enumerated() {
            mapping[input.id] = points[index].id
        }
        for object in tool.template {
            mapping[object.id] = UUID()
        }
        let baseOrder = (objects.map(\.order).max() ?? 0) + 1
        var created: [UUID] = []
        for (index, original) in tool.template.enumerated() {
            var object = original
            object.id = mapping[original.id] ?? UUID()
            object.kind = remappedKind(original.kind, using: mapping)
            object.label = uniqueCopiedLabel(original)
            object.order = baseOrder + index
            object.isLocked = false
            objects.append(object)
            created.append(object.id)
        }
        let outputs = tool.outputs.compactMap { mapping[$0] }
        selection = outputs.isEmpty ? created : outputs
        statusMessage = Strings.Status.toolApplied(tool.name)
        return true
    }

    /// The selection and every ancestor it uses, in draw order: the whole
    /// construction a tool captures.
    private func customToolAncestors() -> [SketchObject] {
        var included = Set<UUID>()
        var pending = selection
        while let id = pending.popLast() {
            guard !included.contains(id), let object = objectByID(id) else {
                continue
            }
            included.insert(id)
            pending.append(contentsOf: parents(of: object))
        }
        return objects
            .filter { included.contains($0.id) }
            .sorted { $0.order < $1.order }
    }

    /// The selected objects in draw order.
    private func selectedToolObjects() -> [SketchObject] {
        objects
            .filter { selection.contains($0.id) }
            .sorted { $0.order < $1.order }
    }

    /// Whether the object is an independent point, which can become a tool input.
    private func isFreePoint(_ object: SketchObject) -> Bool {
        if case .freePoint = object.kind {
            return true
        }
        return false
    }
}
