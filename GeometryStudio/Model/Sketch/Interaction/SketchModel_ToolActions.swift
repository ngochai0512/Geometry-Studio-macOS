// What a canvas click does for each tool, including point creation.


import Foundation

extension SketchModel {

    // MARK: point creation

    /// The visible point closest to `p` within tolerance, or nil.
    /// Tolerance has a 0.05 world-unit minimum so a point stays clickable when
    /// the view is zoomed in.
    func existingPoint(near p: Vec2, tolerance: Double) -> UUID? {
        var e = evaluator()
        var best: (UUID, Double)?
        for object in objects where object.visible {
            if let pt = e.evaluate(object.id).point {
                let d = pt.distance(to: p)
                if d <= max(tolerance, 0.05) {
                    if best == nil || d < best!.1 {
                        best = (object.id, d)
                    }
                }
            }
        }
        return best?.0
    }

    /// Returns a point id for a click at `p`, creating what the click needs: an
    /// existing point under the pointer, an intersection on a crossing, a point on
    /// a nearby path, or a free point. Tolerance has a 0.05 minimum.
    func ensurePoint(at p: Vec2, tolerance: Double, anchor: Vec2? = nil) -> UUID {
        // Resolve the smart-snapped target and its guides.
        let smart = smartSnappedPoint(p, tolerance: tolerance, anchor: anchor)
        let target = smart.point
        if settings.snapToPoints,
           let existing = existingPoint(near: target, tolerance: tolerance) {
            smartGuides = smart.guides
            return existing
        }
        // A click on a crossing becomes an intersection that follows both
        // parents, not a point glued to one of them.
        if smart.guides.contains(where: { $0.kind == .intersection }),
           let crossing = crossing(near: target, tolerance: tolerance) {
            checkpoint(String(localized: "Add Intersection"))
            var object = makeObject(kind: .intersection(a: crossing.first,
                                                       b: crossing.second,
                                                       index: crossing.index))
            object.position = crossing.point
            object.label = labelForNewPoint()
            object.order = (objects.map(\.order).max() ?? 0) + 1
            objects.append(object)
            smartGuides = smart.guides
            return object.id
        }
        // Attach to the nearest path when the click is close to one.
        var e = evaluator()
        var bestPath: (UUID, Double)?
        for object in objects where object.visible {
            if let path = e.evaluate(object.id).path {
                let d = path.distance(to: target)
                if d <= max(tolerance, 0.05) {
                    if bestPath == nil || d < bestPath!.1 {
                        bestPath = (object.id, d)
                    }
                }
            }
        }
        if let (id, _) = bestPath, let path = e.evaluate(id).path {
            // Store the nearest position along the path as its parameter.
            checkpoint(String(localized: "Add Point"))
            let param = path.nearestParam(to: target)
            var object = makeObject(kind: .pointOnPath(path: id, param: param))
            object.label = labelForNewPoint()
            object.order = (objects.map(\.order).max() ?? 0) + 1
            objects.append(object)
            smartGuides = smart.guides
            return object.id
        }
        // Fall back to an existing point, then to a new free point.
        if settings.snapToPoints,
           let existing = existingPoint(near: target, tolerance: max(tolerance, 0.05)) {
            smartGuides = smart.guides
            return existing
        }
        checkpoint(String(localized: "Add Point"))
        var object = makeObject(kind: .freePoint)
        object.position = target
        object.label = labelForNewPoint()
        object.order = (objects.map(\.order).max() ?? 0) + 1
        objects.append(object)
        smartGuides = smart.guides
        return object.id
    }

    /// The point a new draft segment should snap around.
    var draftAnchor: Vec2? {
        guard let last = draft.last else {
            return nil
        }
        var e = evaluator()
        return e.evaluate(last).point
    }

    // MARK: canvas tool actions

    /// Performs the current tool's action for a click at `p`. Selection hits or
    /// clears, points reuse or create, lines and circles collect two draft points,
    /// polygons accumulate vertices until the first is clicked again, and angles
    /// collect three.
    func clickCanvas(at p: Vec2, tolerance: Double, additive: Bool) {
        // Clear smart guides that the previous tool left behind.
        if tool != .segment && tool != .ray && tool != .line
            && tool != .circle && tool != .polygon && tool != .angle {
            smartGuides = []
        }
        switch tool {
        case .select:
            // Select the hit object, or clear when the click lands on nothing.
            if let hit = hitTest(p, tolerance: tolerance) {
                select(hit, additive: additive)
            } else {
                clearSelection()
            }

        case .pan:
            break

        case .point:
            // Reuse a point already under the pointer before creating one.
            if let existing = existingPoint(near: p, tolerance: tolerance) {
                select(existing)
                return
            }
            let id = ensurePoint(at: p, tolerance: tolerance)
            selection = [id]
            statusMessage = Strings.Status.pointCreated

        case .segment, .ray, .line:
            // First click starts the draft, second click draws the shape.
            if draft.count == 0 {
                let id = ensurePoint(at: p, tolerance: tolerance)
                draft = [id]
                selection = [id]
            } else if draft.count == 1 {
                let first = draft[0]
                let anchor = draftAnchor
                perform(String(format: String(localized: "Draw %@"), tool.title)) {
                    let id = ensurePoint(at: p, tolerance: tolerance, anchor: anchor)
                    if id == first {
                        statusMessage = Strings.Status.chooseADifferentSecondPoint
                        return
                    }
                    let kind: ObjectKind
                    switch tool {
                    case .segment:
                        kind = .segment(a: first, b: id)
                    case .ray:
                        kind = .ray(a: first, b: id)
                    default:
                        kind = .line(a: first, b: id)
                    }
                    var object = makeObject(kind: kind)
                    object.label = ""
                    object.order = (objects.map(\.order).max() ?? 0) + 1
                    objects.append(object)
                    selection = [object.id]
                    draft = []
                    statusMessage = String(format: String(localized: "%@ created"), tool.title)
                }
            }

        case .circle:
            // First click sets the centre, second sets the through-point.
            if draft.count == 0 {
                draft = [ensurePoint(at: p, tolerance: tolerance)]
                selection = draft
            } else {
                let center = draft[0]
                var centerEvaluator = evaluator()
                let anchor = centerEvaluator.evaluate(center).point
                perform(String(localized: "Draw Circle")) {
                    let id = ensurePoint(at: p, tolerance: tolerance, anchor: anchor)
                    guard id != center else {
                        return
                    }
                    var object = makeObject(kind: .circle(center: center, through: id))
                    object.order = (objects.map(\.order).max() ?? 0) + 1
                    objects.append(object)
                    selection = [object.id]
                    draft = []
                    statusMessage = Strings.Status.circleCreated
                }
            }

        case .polygon:
            // Each click adds a vertex; clicking the first one closes the shape.
            // Resolve that vertex here so closing does not depend on point
            // snapping, which is what `ensurePoint` consults.
            var e = evaluator()
            if let first = draft.first,
               let firstPoint = e.evaluate(first).point,
               firstPoint.distance(to: p) <= max(tolerance, 0.05) {
                if draft.count >= 3 {
                    finishPolygon()
                } else {
                    statusMessage = Strings.Status.polygonNeedsThreePoints
                }
                return
            }
            let id = ensurePoint(at: p, tolerance: tolerance, anchor: draftAnchor)
            if !draft.contains(id) {
                draft.append(id)
            }
            selection = draft
            statusMessage = draft.count >= 3
                ? Strings.Status.polygonCloseHint
                : Strings.Status.clickMoreVertices

        case .angle:
            // The first two clicks pick the far point and the vertex, the third
            // closes the angle.
            if draft.count < 2 {
                let id = ensurePoint(at: p, tolerance: tolerance, anchor: draftAnchor)
                if draft.count == 0 {
                    draft = [id]
                } else if id != draft[0] {
                    draft.append(id)
                }
            } else {
                if let existing = existingPoint(near: p, tolerance: tolerance),
                   existing == draft[0] || existing == draft[1] {
                    return
                }
                perform(String(localized: "Mark Angle")) {
                    let id = ensurePoint(at: p, tolerance: tolerance, anchor: draftAnchor)
                    if id == draft[0] || id == draft[1] {
                        return
                    }
                    draft.append(id)
                    var object = makeObject(kind: .angle(a: draft[0], vertex: draft[1], c: draft[2]))
                    let firstLabel = objectByID(draft[0])?.label ?? ""
                    let vertexLabel = objectByID(draft[1])?.label ?? ""
                    let secondLabel = objectByID(draft[2])?.label ?? ""
                    object.label = "\(firstLabel)\(vertexLabel)\(secondLabel)"
                    object.order = (objects.map(\.order).max() ?? 0) + 1
                    objects.append(object)
                    selection = [object.id]
                    draft = []
                    statusMessage = Strings.Status.angleMarked
                }
            }

        case .text:
            break
        }
    }

    /// Closes the draft polygon and selects it.
    /// At least three vertices are needed; the status bar says so otherwise.
    func finishPolygon() {
        guard draft.count >= 3 else {
            statusMessage = Strings.Status.polygonNeedsThreePoints
            return
        }
        checkpoint(String(localized: "Draw Polygon"))
        var object = makeObject(kind: .polygon(vertices: draft))
        object.order = (objects.map(\.order).max() ?? 0) + 1
        objects.append(object)
        selection = [object.id]
        draft = []
        smartGuides = []
        statusMessage = Strings.Status.polygonCreated
    }

    /// Abandons the draft points and clears the smart guides.
    func cancelDraft() {
        draft = []
        smartGuides = []
        statusMessage = Strings.Status.cancelled
    }

}
