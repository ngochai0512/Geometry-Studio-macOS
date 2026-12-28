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
        constructThroughSelectedPoint(
            kind: { .perpendicular(line: $0, point: $1) },
            action: String(localized: "Construct Perpendicular"),
            message: Strings.Status.perpendicularCreated
        )
    }

    /// Creates the parallel to the first selected straight through the first selected point.
    /// Reports through `statusMessage` when either is missing.
    func constructParallel() {
        constructThroughSelectedPoint(
            kind: { .parallel(line: $0, point: $1) },
            action: String(localized: "Construct Parallel"),
            message: Strings.Status.parallelCreated
        )
    }

    /// Builds a perpendicular or parallel line through the first selected point
    /// and straight, selecting the new line or reporting the missing inputs.
    private func constructThroughSelectedPoint(kind: (UUID, UUID) -> ObjectKind,
                                               action: String, message: String) {
        let points = selectedPoints()
        let straights = selectedStraights()
        guard let point = points.first, let line = straights.first else {
            statusMessage = Strings.Status.selectAPointAndAStraightObject
            return
        }
        checkpoint(action)
        let id = commit(kind: kind(line, point), label: "")
        selection = [id]
        statusMessage = message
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

}
