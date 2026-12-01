// Transform commands and the marks they read.

import SwiftUI

extension SketchModel {

    // MARK: marks

    /// Marks the last selected straight object as the mirror line, in one undo step.
    /// Reports the object's name, and marks nothing when no straight is selected.
    func markMirror() {
        guard let mirror = selectedStraights().last,
              let object = objectByID(mirror) else {
            statusMessage = "Select a straight object to mark as the mirror"
            return
        }
        checkpoint("Mark Mirror")
        marks.mirror = mirror
        statusMessage = "Mirror marked: \(displayName(for: object))"
    }

    /// Marks the first selected point as the centre of rotation or dilation and reports its name.
    /// A missing point leaves the mark unchanged.
    func markCenter() {
        guard let center = selectedPoints().first,
              let object = objectByID(center) else {
            statusMessage = "Select a point to mark as the center"
            return
        }
        checkpoint("Mark Center")
        marks.center = center
        statusMessage = "Center marked: \(displayName(for: object))"
    }

    /// Marks a rotation angle from three selected points: first side, vertex, second side.
    /// Fewer than three points report the expected pick order instead.
    func markAngle() {
        let points = selectedPoints()
        guard points.count >= 3 else {
            statusMessage = "Select three points: first side, vertex, second side"
            return
        }
        checkpoint("Mark Angle")
        marks.angle = AngleMark(a: points[0], vertex: points[1], c: points[2])
        statusMessage = "Angle marked: \(markName(points[0])) \(markName(points[1])) \(markName(points[2]))"
    }

    /// Marks two selected paths as the dilation ratio: the first over the second.
    /// Both need a finite length through `settings`.
    func markRatio() {
        let paths = selectedPaths()
        guard paths.count >= 2 else {
            statusMessage = "Select the two objects whose lengths define the ratio"
            return
        }
        var e = evaluator()
        guard let firstPath = e.path(paths[0]),
              let secondPath = e.path(paths[1]),
              firstPath.length(settings: settings) != nil,
              secondPath.length(settings: settings) != nil else {
            statusMessage = "Both marked objects need a measurable length"
            return
        }
        checkpoint("Mark Ratio")
        marks.ratio = RatioMark(first: paths[0], second: paths[1])
        statusMessage = "Ratio marked: \(markName(paths[0])) / \(markName(paths[1]))"
    }

    /// Marks a translation vector from the first two selected points, tail then head.
    /// Fewer than two points leave the existing vector mark alone.
    func markVector() {
        let points = selectedPoints()
        guard points.count >= 2 else {
            statusMessage = "Select two points to mark the vector"
            return
        }
        checkpoint("Mark Vector")
        marks.vector = VectorMark(from: points[0], to: points[1])
        statusMessage = "Vector marked: \(markName(points[0])) → \(markName(points[1]))"
    }

    /// Clears every transform mark in one undo step by restoring a fresh `TransformMarks`.
    /// Reports that there is nothing to do when no mark is set.
    func clearMarks() {
        guard !marks.isEmpty else {
            statusMessage = "No marks to clear"
            return
        }
        checkpoint("Clear Marks")
        marks = TransformMarks()
        statusMessage = "Marks cleared"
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
              let first = firstPath.length(settings: settings),
              let second = secondPath.length(settings: settings),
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
    private func applied(_ name: String, sources: [UUID], spec: TransformSpec) {
        checkpoint(name)
        var created: [UUID] = []
        for source in sources {
            created.append(commit(kind: .transformed(source: source, spec: spec), label: ""))
        }
        selection = created
        statusMessage = "\(name) created"
    }

    // MARK: transform commands

    /// Reflects the selected objects across the marked or a selected straight object.
    /// Prefers the mirror mark, falls back to the last selected straight, and never copies
    /// the mirror itself.
    func reflectSelection() {
        // Resolve the mirror line.
        let mirror = marks.mirror ?? selectedStraights().last
        guard let mirror, objectByID(mirror) != nil else {
            statusMessage = "Mark a mirror line, or select one with the other objects"
            return
        }
        // Keep everything except the mirror itself.
        let sources = transformSources(excluding: [mirror])
        guard !sources.isEmpty else {
            statusMessage = "Select objects to reflect as well as the mirror"
            return
        }
        // Apply the reflection.
        applied("Reflect", sources: sources,
                spec: TransformSpec(kind: .reflect, reference: mirror))
    }

    /// Rotates the selected objects about the marked centre by the marked angle.
    /// Converts the signed radians to degrees for the spec and excludes the centre and the
    /// three angle points from the copies.
    func rotateSelection() {
        // Resolve the centre and the angle to turn through.
        guard let center = marks.center, objectByID(center) != nil else {
            statusMessage = "Mark a center point first"
            return
        }
        guard let radians = markedAngleRadians() else {
            statusMessage = "Mark an angle first"
            return
        }
        // Drop the reference objects from the sources.
        var excluded: Set<UUID> = [center]
        if let angle = marks.angle {
            excluded.formUnion([angle.a, angle.vertex, angle.c])
        }
        let sources = transformSources(excluding: excluded)
        guard !sources.isEmpty else {
            statusMessage = "Select objects to rotate after marking the center and angle"
            return
        }
        // Apply the rotation.
        applied("Rotate", sources: sources,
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
            statusMessage = "Mark a center point first"
            return
        }
        guard let factor = markedRatio() else {
            statusMessage = "Mark a ratio first"
            return
        }
        // Drop the reference objects from the sources.
        var excluded: Set<UUID> = [center]
        if let ratio = marks.ratio {
            excluded.formUnion([ratio.first, ratio.second])
        }
        let sources = transformSources(excluding: excluded)
        guard !sources.isEmpty else {
            statusMessage = "Select objects to dilate after marking the center and ratio"
            return
        }
        // Apply the dilation.
        applied("Dilate", sources: sources,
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
            statusMessage = "Mark a vector first"
            return
        }
        // Keep everything except the vector's endpoints.
        let sources = transformSources(excluding: [vector.from, vector.to])
        guard !sources.isEmpty else {
            statusMessage = "Select objects to translate after marking the vector"
            return
        }
        // Apply the translation.
        applied("Translate", sources: sources,
                spec: TransformSpec(kind: .translate, reference: vector.from,
                                    secondReference: vector.to))
    }

}
