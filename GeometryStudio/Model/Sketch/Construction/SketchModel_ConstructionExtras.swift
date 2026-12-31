// Parameters, tangents, vectors and coordinate systems for the construction tools.


import Foundation

extension SketchModel {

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
            let count = keepResolvableTangents(created)
            statusMessage = Strings.Status.commonTangentsCreated(count)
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
            let count = keepResolvableTangents(created)
            statusMessage = Strings.Status.tangentsCreated(count)
            return
        }
        statusMessage = Strings.Status.selectTangentInputs
    }

    /// Drops the created tangents the evaluator cannot resolve, selects the
    /// survivors, and returns how many remain.
    private func keepResolvableTangents(_ created: [UUID]) -> Int {
        var eval = evaluator()
        let valid = created.filter { eval.path($0) != nil }
        if valid.count != created.count {
            objects.removeAll { created.contains($0.id) && !valid.contains($0.id) }
        }
        selection = valid
        return valid.count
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
                                       worldUnitsPerDisplayUnit: settings.lengthUnit.perUnit,
                                       targetSpacing: settings.gridTargetSpacing).minor
        // Commit the system in the sketch's display unit.
        let id = commit(kind: .coordinateSystem(kind: kind, origin: origin,
                                                step: step, unit: settings.lengthUnit),
                        label: "")
        selection = [id]
        statusMessage = String(format: String(localized: "%@ coordinate system created"), kind.title)
    }

}
