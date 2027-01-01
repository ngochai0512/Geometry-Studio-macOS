// Transform commands and the marks they read.


import Foundation

extension SketchModel {

    // MARK: marks

    /// Marks the last selected straight object as the mirror line, in one undo step.
    /// Reports the object's name, and marks nothing when no straight is selected.
    func markMirror() {
        guard let mirror = selectedStraights().last,
              let object = objectByID(mirror) else {
            statusMessage = Strings.Status.selectAStraightObjectToMarkAsTheMirror
            return
        }
        checkpoint(String(localized: "Mark Mirror"))
        marks.mirror = mirror
        statusMessage = Strings.Status.mirrorMarked(displayName(for: object))
    }

    /// Marks the first selected point as the centre of rotation or dilation and reports its name.
    /// A missing point leaves the mark unchanged.
    func markCenter() {
        guard let center = selectedPoints().first,
              let object = objectByID(center) else {
            statusMessage = Strings.Status.selectAPointToMarkAsTheCenter
            return
        }
        checkpoint(String(localized: "Mark Center"))
        marks.center = center
        statusMessage = Strings.Status.centerMarked(displayName(for: object))
    }

    /// Marks a rotation angle from three selected points: first side, vertex, second side.
    /// Fewer than three points report the expected pick order instead.
    func markAngle() {
        let points = selectedPoints()
        guard points.count >= 3 else {
            statusMessage = Strings.Status.selectAnglePoints
            return
        }
        checkpoint(String(localized: "Mark Angle"))
        marks.angle = AngleMark(a: points[0], vertex: points[1], c: points[2])
        statusMessage = Strings.Status.angleMarked(markName(points[0]), markName(points[1]),
                                                   markName(points[2]))
    }

    /// Marks two selected paths as the dilation ratio: the first over the second.
    /// Both need a finite length through `settings`.
    func markRatio() {
        let paths = selectedPaths()
        guard paths.count >= 2 else {
            statusMessage = Strings.Status.selectRatioLengths
            return
        }
        var e = evaluator()
        guard let firstPath = e.path(paths[0]),
              let secondPath = e.path(paths[1]),
              firstPath.length() != nil,
              secondPath.length() != nil else {
            statusMessage = Strings.Status.markedObjectsNeedLength
            return
        }
        checkpoint(String(localized: "Mark Ratio"))
        marks.ratio = RatioMark(first: paths[0], second: paths[1])
        statusMessage = Strings.Status.ratioMarked(markName(paths[0]), markName(paths[1]))
    }

    /// Marks a translation vector from the first two selected points, tail then head.
    /// Fewer than two points leave the existing vector mark alone.
    func markVector() {
        let points = selectedPoints()
        guard points.count >= 2 else {
            statusMessage = Strings.Status.selectVectorPoints
            return
        }
        checkpoint(String(localized: "Mark Vector"))
        marks.vector = VectorMark(from: points[0], to: points[1])
        statusMessage = Strings.Status.vectorMarked(markName(points[0]), markName(points[1]))
    }

    /// Clears every transform mark in one undo step by restoring a fresh `TransformMarks`.
    /// Reports that there is nothing to do when no mark is set.
    func clearMarks() {
        guard !marks.isEmpty else {
            statusMessage = Strings.Status.noMarksToClear
            return
        }
        checkpoint(String(localized: "Clear Marks"))
        marks = TransformMarks()
        statusMessage = Strings.Status.marksCleared
    }

    /// Drops any mark that points at an object in `doomed`.
    /// A mark with any deleted reference goes entirely, and the set is only assigned when changed.
    func pruneMarks(removing doomed: Set<UUID>) {
        var updated = marks
        if let mirror = updated.mirror, doomed.contains(mirror) {
            updated.mirror = nil
        }
        if let center = updated.center, doomed.contains(center) {
            updated.center = nil
        }
        if let angle = updated.angle,
           doomed.contains(angle.a) || doomed.contains(angle.vertex) || doomed.contains(angle.c) {
            updated.angle = nil
        }
        if let ratio = updated.ratio, doomed.contains(ratio.first) || doomed.contains(ratio.second) {
            updated.ratio = nil
        }
        if let vector = updated.vector, doomed.contains(vector.from) || doomed.contains(vector.to) {
            updated.vector = nil
        }
        if updated != marks {
            marks = updated
        }
    }

    /// Returns a short readable name for a marked object: its label, else its display name.
    /// Nil or unknown ids become an em dash so a status line never reads blank.
    func markName(_ id: UUID?) -> String {
        guard let id, let object = objectByID(id) else {
            return "—"
        }
        return object.label.isEmpty ? displayName(for: object) : object.label
    }

    /// Returns the signed angle of the marked angle in radians.
    /// Uses `atan2(cross, dot)` of the two sides from the vertex, so the sign keeps the turn
    /// direction; nil when the mark is missing or its points do not evaluate.
    private func markedAngleRadians() -> Double? {
        guard let mark = marks.angle else {
            return nil
        }
        var e = evaluator()
        guard let a = e.point(mark.a),
              let vertex = e.point(mark.vertex),
              let c = e.point(mark.c) else {
            return nil
        }
        let u = a - vertex
        let v = c - vertex
        return atan2(u.cross(v), u.dot(v))
    }

    /// Returns the scale factor the marked ratio describes.
    /// Divides the first marked path's length by the second's, and returns nil when either
    /// length is missing or the denominator is at most 1e-9.
    private func markedRatio() -> Double? {
        guard let mark = marks.ratio else {
            return nil
        }
        var e = evaluator()
        guard let firstPath = e.path(mark.first),
              let secondPath = e.path(mark.second),
              let first = firstPath.length(),
              let second = secondPath.length(),
              second > 1e-9 else {
            return nil
        }
        return first / second
    }

    /// Returns the selected objects a transform should copy, in selection order.
    /// Reference ids are filtered out so a mirror line or centre is not transformed into itself.
    private func transformSources(excluding ids: Set<UUID>) -> [UUID] {
        selection.filter { !ids.contains($0) }
    }

    /// Copies `sources` as `.transformed` objects under a new undo step, selects the copies
    /// and reports the action name; the originals stay in place.
    private func applied(_ name: String, status: String,
                         sources: [UUID], spec: TransformSpec) {
        checkpoint(name)
        var created: [UUID] = []
        for source in sources {
            created.append(commit(kind: .transformed(source: source, spec: spec), label: ""))
        }
        selection = created
        statusMessage = status
    }

    // MARK: transform commands

    /// Whether the current selection and marks can run each transform.
    var canReflectSelection: Bool {
        let mirror = marks.mirror ?? selectedStraights().last
        guard let mirror, objectByID(mirror) != nil else {
            return false
        }
        return selection.contains { $0 != mirror }
    }

    /// True when a center and valid angle mark exist with movable sources.
    var canRotateSelection: Bool {
        guard let center = marks.center, objectByID(center) != nil,
              markedAngleRadians() != nil else {
            return false
        }
        var excluded: Set<UUID> = [center]
        if let angle = marks.angle {
            excluded.formUnion([angle.a, angle.vertex, angle.c])
        }
        return selection.contains { !excluded.contains($0) }
    }

    /// True when a center and valid ratio mark exist with movable sources.
    var canDilateSelection: Bool {
        guard let center = marks.center, objectByID(center) != nil,
              markedRatio() != nil else {
            return false
        }
        var excluded: Set<UUID> = [center]
        if let ratio = marks.ratio {
            excluded.formUnion([ratio.first, ratio.second])
        }
        return selection.contains { !excluded.contains($0) }
    }

    /// True when a valid vector mark exists with movable sources.
    var canTranslateSelection: Bool {
        guard let vector = marks.vector,
              objectByID(vector.from) != nil,
              objectByID(vector.to) != nil else {
            return false
        }
        return selection.contains { $0 != vector.from && $0 != vector.to }
    }

    /// Availability of each mark-setting command for menu and inspector
    /// disabling, so an unavailable action cannot report a transient status only.
    var canMarkMirror: Bool { !selectedStraights().isEmpty }
    var canMarkCenter: Bool { !selectedPoints().isEmpty }
    var canMarkAngle: Bool { selectedPoints().count >= 3 }
    var canMarkRatio: Bool { selectedPaths().count >= 2 }
    var canMarkVector: Bool { selectedPoints().count >= 2 }

    /// Reflects the selected objects across the marked or a selected straight object.
    /// Prefers the mirror mark, falls back to the last selected straight, and never copies
    /// the mirror itself.
    func reflectSelection() {
        // Resolve the mirror line.
        let mirror = marks.mirror ?? selectedStraights().last
        guard let mirror, objectByID(mirror) != nil else {
            statusMessage = Strings.Status.markMirrorOrSelectOne
            return
        }
        // Keep everything except the mirror itself.
        let sources = transformSources(excluding: [mirror])
        guard !sources.isEmpty else {
            statusMessage = Strings.Status.selectObjectsToReflect
            return
        }
        // Apply the reflection.
        applied(TransformKind.reflect.title, status: Strings.Status.selectionReflected, sources: sources,
                spec: TransformSpec(kind: .reflect, reference: mirror))
    }

    /// Rotates the selected objects about the marked centre by the marked angle.
    /// Converts the signed radians to degrees for the spec and excludes the centre and the
    /// three angle points from the copies.
    func rotateSelection() {
        // Resolve the centre and the angle to turn through.
        guard let center = marks.center, objectByID(center) != nil else {
            statusMessage = Strings.Status.markACenterPointFirst
            return
        }
        guard let radians = markedAngleRadians() else {
            statusMessage = Strings.Status.markAnAngleFirst
            return
        }
        // Drop the reference objects from the sources.
        var excluded: Set<UUID> = [center]
        if let angle = marks.angle {
            excluded.formUnion([angle.a, angle.vertex, angle.c])
        }
        let sources = transformSources(excluding: excluded)
        guard !sources.isEmpty else {
            statusMessage = Strings.Status.selectObjectsToRotate
            return
        }
        // Apply the rotation.
        applied(TransformKind.rotate.title, status: Strings.Status.selectionRotated, sources: sources,
                spec: TransformSpec(kind: .rotate, reference: center,
                                    angle: radians * 180 / .pi,
                                    angleMark: marks.angle))
    }

    /// Dilates the selected objects about the marked centre by the marked ratio.
    /// Excludes the ratio's two paths and the centre from the copies; the spec keeps both
    /// so the result can be redrawn.
    func dilateSelection() {
        // Resolve the centre and the scale factor.
        guard let center = marks.center, objectByID(center) != nil else {
            statusMessage = Strings.Status.markACenterPointFirst
            return
        }
        guard let factor = markedRatio() else {
            statusMessage = Strings.Status.markARatioFirst
            return
        }
        // Drop the reference objects from the sources.
        var excluded: Set<UUID> = [center]
        if let ratio = marks.ratio {
            excluded.formUnion([ratio.first, ratio.second])
        }
        let sources = transformSources(excluding: excluded)
        guard !sources.isEmpty else {
            statusMessage = Strings.Status.selectObjectsToDilate
            return
        }
        // Apply the dilation.
        applied(TransformKind.dilate.title, status: Strings.Status.selectionDilated, sources: sources,
                spec: TransformSpec(kind: .dilate, reference: center, factor: factor,
                                    ratioMark: marks.ratio))
    }

    /// Translates the selected objects by the marked vector.
    /// Excludes the vector's endpoints from the copies and keeps them in the spec so the
    /// offset can be reread.
    func translateSelection() {
        // Resolve the vector.
        guard let vector = marks.vector,
              objectByID(vector.from) != nil,
              objectByID(vector.to) != nil else {
            statusMessage = Strings.Status.markAVectorFirst
            return
        }
        // Keep everything except the vector's endpoints.
        let sources = transformSources(excluding: [vector.from, vector.to])
        guard !sources.isEmpty else {
            statusMessage = Strings.Status.selectObjectsToTranslate
            return
        }
        // Apply the translation.
        applied(TransformKind.translate.title, status: Strings.Status.selectionTranslated, sources: sources,
                spec: TransformSpec(kind: .translate, reference: vector.from,
                                    secondReference: vector.to))
    }

}
