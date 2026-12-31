// Smart guides, angle snapping and crossing lookups.


/// A transient alignment aid drawn while a point is being placed or dragged.
import Foundation

struct SmartGuide: Hashable {
    enum Kind: Hashable {
        case point
        case midpoint
        case intersection
        case alignment
        case parallel
        case perpendicular
        case angle
    }

    var from: Vec2
    var to: Vec2
    var kind: Kind
}

/// One crossing of two visible paths, with the parents an intersection object
/// needs.
struct PathCrossing {
    var point: Vec2
    var first: UUID
    var second: UUID
    var index: Int
}


extension SketchModel {

    // MARK: smart guides and angle snapping

    /// The visible objects smart snapping examines, in draw order. Drops the
    /// excluded ids and cuts the list at `SketchMetrics.snapObjectLimit`, a window
    /// the crossing search, click lookup and preview share.
    func snapCandidates(excluding: Set<UUID> = []) -> [SketchObject] {
        Array(objects.lazy
            .filter { $0.visible && !excluding.contains($0.id) }
            .prefix(SketchMetrics.snapObjectLimit))
    }

    /// Crossings between visible paths, optionally restricted to those near a
    /// point and within `tolerance`. Plots are sampled separately.
    func crossings(near point: Vec2? = nil,
                   tolerance: Double = 0,
                   excluding: Set<UUID> = []) -> [PathCrossing] {
        var e = evaluator()
        return crossings(near: point, tolerance: tolerance,
                         excluding: excluding, using: &e)
    }

    /// Crossings between visible paths, reusing the caller's evaluator. Serves the
    /// revision cache for an unqualified query, pairs each path with the later ones
    /// and numbers the hits within each pair.
    func crossings(near point: Vec2?,
                   tolerance: Double,
                   excluding: Set<UUID>,
                   using e: inout GeometryEval) -> [PathCrossing] {
        // Serve the cached full set while the sketch is unchanged.
        if excluding.isEmpty, point == nil, cachedCrossingsRevision == objectsRevision {
            return cachedCrossings
        }
        // Collect the candidate paths in draw order, skipping plots.
        var paths: [(id: UUID, path: EvalPath)] = []
        for object in snapCandidates(excluding: excluding) {
            if case .functionPlot = object.kind {
                continue
            }
            if let path = e.path(object.id) {
                paths.append((object.id, path))
            }
        }
        // Narrow to paths that pass near the pointer.
        if let point {
            let limit = max(tolerance, 0)
            paths = paths.filter { $0.path.distance(to: point) <= limit }
        }
        // Pair each path with the ones after it.
        var result: [PathCrossing] = []
        for i in paths.indices {
            for j in paths.indices where j > i {
                let hits = paths[i].path.intersections(with: paths[j].path)
                for (index, hit) in hits.enumerated() {
                    result.append(PathCrossing(point: hit,
                                               first: paths[i].id,
                                               second: paths[j].id,
                                               index: index))
                }
            }
        }
        // Cache the full set for the next unqualified query.
        if excluding.isEmpty, point == nil {
            cachedCrossings = result
            cachedCrossingsRevision = objectsRevision
        }
        return result
    }

    /// Snaps a point to geometry worth aligning with and returns the guides to draw.
    /// Existing points win over crossings, then midpoints and angle snapping, then
    /// alignment guides and the grid. The tolerance is never below 0.02 world units.
    func smartSnappedPoint(_ point: Vec2,
                           tolerance: Double,
                           anchor: Vec2? = nil,
                           excluding: Set<UUID> = []) -> (point: Vec2, guides: [SmartGuide]) {
        let tol = max(tolerance, 0.02)
        var e = evaluator()
        let visible = objects.filter { $0.visible && !excluding.contains($0.id) }
        let candidates = Array(visible.prefix(SketchMetrics.snapObjectLimit))

        // Prefer an existing point under the pointer.
        if settings.snapToPoints {
            var best: (point: Vec2, distance: Double)?
            for object in visible {
                var mayBePoint = object.isPointLike
                if case .transformed = object.kind {
                    mayBePoint = true
                }
                guard mayBePoint, let p = e.evaluate(object.id).point else {
                    continue
                }
                let distance = p.distance(to: point)
                if distance <= tol, distance < (best?.distance ?? .greatestFiniteMagnitude) {
                    best = (p, distance)
                }
            }
            if let best {
                return (best.point, [crosshair(at: best.point, kind: .point)])
            }
        }

        // Prefer a crossing: it is a precise target, while the grid is only a fallback.
        if settings.snapToIntersections, visible.count <= SketchMetrics.snapObjectCeiling {
            var paths: [EvalPath] = []
            var plots: [String] = []
            for object in candidates {
                if case .functionPlot(let expression) = object.kind {
                    plots.append(expression)
                } else if let path = e.evaluate(object.id).path {
                    paths.append(path)
                }
            }

            var best: (point: Vec2, distance: Double)?
            /// Keeps the closest crossing within the tolerance.
            func consider(_ candidate: Vec2) {
                let distance = candidate.distance(to: point)
                guard distance <= tol,
                      distance < (best?.distance ?? .greatestFiniteMagnitude) else {
                    return
                }
                best = (candidate, distance)
            }

            for crossing in crossings(near: point, tolerance: tol,
                                      excluding: excluding, using: &e) {
                consider(crossing.point)
            }
            // A plot has no closed form, so sample it across the tolerance
            // window only. The evaluator refines the same way the full solve
            // does, so the guide and the placed point agree.
            for hit in e.plotCrossings(plots: plots, paths: paths,
                                       near: point, tolerance: tol) {
                consider(hit)
            }

            if let best {
                return (best.point, [crosshair(at: best.point, kind: .intersection)])
            }
        }

        // Drop to the grid when smart guides are off.
        guard settings.smartGuides else {
            return (angleSnappedPoint(snapped(point), anchor: anchor), [])
        }

        // Collect nearby points and segment midpoints.
        var geometry: [(point: Vec2, distance: Double, guides: [SmartGuide])] = []

        for object in visible {
            var mayBePoint = object.isPointLike
            if case .transformed = object.kind {
                mayBePoint = true
            }
            if settings.snapToPoints, mayBePoint, let p = e.evaluate(object.id).point {
                let d = p.distance(to: point)
                if d <= tol {
                    geometry.append((p, d, [crosshair(at: p, kind: .point)]))
                }
            }
            if case .segment(let a, let b) = object.kind,
               let pa = e.evaluate(a).point,
               let pb = e.evaluate(b).point {
                let mid = pa.lerp(to: pb, 0.5)
                let d = mid.distance(to: point)
                if d <= tol {
                    geometry.append((mid, d, [crosshair(at: mid, kind: .midpoint)]))
                }
            }
        }
        if let best = geometry.min(by: { $0.distance < $1.distance }) {
            return (best.point, best.guides)
        }

        // Snap the drawing direction around the anchor.
        if anchor != nil, settings.angleSnap > 0 {
            let angled = angleSnappedPoint(point, anchor: anchor)
            return (angled, [angleGuide(from: anchor, through: angled)])
        }

        // Align with the anchor, then with nearby straight paths.
        if let anchor {
            let rect = visibleRect(size: canvasSize)
            let extent = max(rect.width, rect.height, 10)
            if abs(point.x - anchor.x) <= tol {
                let aligned = Vec2(anchor.x, point.y)
                let guide = SmartGuide(
                    from: Vec2(anchor.x, anchor.y - extent),
                    to: Vec2(anchor.x, anchor.y + extent),
                    kind: .alignment
                )
                return (aligned, [guide])
            }
            if abs(point.y - anchor.y) <= tol {
                let aligned = Vec2(point.x, anchor.y)
                let guide = SmartGuide(
                    from: Vec2(anchor.x - extent, anchor.y),
                    to: Vec2(anchor.x + extent, anchor.y),
                    kind: .alignment
                )
                return (aligned, [guide])
            }

            var lines = 0
            for object in visible where lines < 12 {
                guard let straight = e.evaluate(object.id).path?.straight else {
                    continue
                }
                lines += 1
                let direction = (straight.b - straight.a).normalized()
                for (kind, axis) in [(SmartGuide.Kind.parallel, direction),
                                     (SmartGuide.Kind.perpendicular, direction.perpendicular())] {
                    let projected = anchor + axis * (point - anchor).dot(axis)
                    if projected.distance(to: point) <= tol {
                        let guide = SmartGuide(
                            from: anchor - axis * extent,
                            to: anchor + axis * extent,
                            kind: kind
                        )
                        return (projected, [guide])
                    }
                }
            }
        }

        // Nothing aligned: use the grid and angle snapping.
        return (angleSnappedPoint(snapped(point), anchor: anchor), [])
    }

    /// Finds the nearest crossing of two visible paths within `tolerance`, with the
    /// parents and hit index an `.intersection` object needs. Nil when fewer than
    /// two paths exist or nothing is close enough.
    func crossing(near point: Vec2, tolerance: Double) -> (first: UUID, second: UUID,
                                                          index: Int, point: Vec2)? {
        var e = evaluator()
        var paths: [UUID] = []
        // Snap candidates are exactly the window the preview examined, so a
        // crossing the preview offered is found here as well.
        for object in snapCandidates() where e.path(object.id) != nil {
            paths.append(object.id)
        }
        guard paths.count >= 2 else {
            return nil
        }
        var best: (UUID, UUID, Int, Vec2, Double)?
        for i in paths.indices {
            for j in paths.indices where j > i {
                let hits = e.intersections(between: paths[i], and: paths[j])
                for (index, hit) in hits.enumerated() {
                    let distance = hit.distance(to: point)
                    if distance <= tolerance,
                       distance < (best?.4 ?? .greatestFiniteMagnitude) {
                        best = (paths[i], paths[j], index, hit, distance)
                    }
                }
            }
        }
        guard let best else {
            return nil
        }
        return (best.0, best.1, best.2, best.3)
    }

    /// Rounds the direction from `anchor` towards a point to the nearest
    /// `settings.angleSnap` degree step, keeping the pointer's distance. Leaves the
    /// point alone without an anchor or increment, or within 1e-9 of the anchor.
    func angleSnappedPoint(_ point: Vec2, anchor: Vec2?) -> Vec2 {
        guard let anchor, settings.angleSnap > 0 else {
            return point
        }
        let delta = point - anchor
        guard delta.length > 1e-9 else {
            return point
        }
        let increment = settings.angleSnap * .pi / 180
        let angle = (delta.angle / increment).rounded() * increment
        return anchor + Vec2(cos(angle), sin(angle)) * delta.length
    }

    /// Drops the guides shown on the canvas, assigning only when non-empty so an
    /// idle redraw publishes nothing.
    func clearSmartGuides() {
        if !smartGuides.isEmpty {
            smartGuides = []
        }
    }

    /// A small cross-shaped guide centred on a point, arms 0.45 world units so it
    /// keeps its size at 100% zoom.
    private func crosshair(at p: Vec2, kind: SmartGuide.Kind) -> SmartGuide {
        let arm = 0.45
        return SmartGuide(from: p - Vec2(arm, arm), to: p + Vec2(arm, arm), kind: kind)
    }

    /// A full-width guide along the ray from `anchor` through a point, spanning the
    /// visible rectangle (extent at least 10) on both sides. Falls back to the
    /// origin without an anchor.
    private func angleGuide(from anchor: Vec2?, through point: Vec2) -> SmartGuide {
        let base = anchor ?? .zero
        let direction = (point - base).normalized()
        let rect = visibleRect(size: canvasSize)
        let extent = max(rect.width, rect.height, 10)
        return SmartGuide(from: base - direction * extent,
                          to: base + direction * extent,
                          kind: .angle)
    }

}
