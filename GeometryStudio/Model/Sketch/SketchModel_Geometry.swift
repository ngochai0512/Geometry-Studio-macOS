// Screen and world conversion, snapping, smart guides, zoom and fit.

import SwiftUI

/// A transient alignment aid drawn while a point is being placed or dragged.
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

    // MARK: geometry access

    /// Creates an evaluator over the current objects and settings. It shares the
    /// model's evaluation cache, so an unchanged sketch is not re-evaluated for
    /// every redraw; callers that resolve many objects should still keep one
    /// evaluator and pass it on.
    func evaluator() -> GeometryEval {
        GeometryEval(objects: objects,
                     settings: settings,
                     cache: evaluationCache,
                     objectsRevision: objectsRevision)
    }

    /// Evaluates one object through a fresh evaluator; a one-off lookup, so
    /// batched work should reuse a single evaluator.
    func evaluated(_ id: UUID) -> EvalResult {
        var e = evaluator()
        return e.evaluate(id)
    }

    /// Converts a world point to screen coordinates for a canvas of `size`.
    /// The world origin sits at the canvas centre and `settings.scale` gives
    /// points per world unit; y flips because screen y grows downward. The
    /// vertical axis may be stretched independently by `verticalScale`.
    func screenPoint(_ p: Vec2, size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + (p.x - settings.center.x) * scaleX,
                y: size.height / 2 - (p.y - settings.center.y) * scaleY)
    }

    /// Converts a screen point to world coordinates for a canvas of `size`.
    /// The inverse of `screenPoint`: offset from the canvas centre, divide by
    /// the axis scale, and flip y back to the mathematical orientation.
    func worldPoint(_ p: CGPoint, size: CGSize) -> Vec2 {
        Vec2(settings.center.x + (p.x - size.width / 2) / scaleX,
             settings.center.y - (p.y - size.height / 2) / scaleY)
    }

    /// Points per world unit on the horizontal axis.
    var scaleX: Double {
        settings.scale
    }

    /// Points per world unit on the vertical axis, including any independent
    /// vertical stretch. Never zero.
    var scaleY: Double {
        settings.scale * max(verticalScale, 1e-9)
    }

    /// The world rectangle covered by a canvas of `size`.
    /// Maps the two screen corners through `worldPoint` and normalises them, so
    /// the panned and zoomed view yields the same window the drawing uses.
    func visibleRect(size: CGSize) -> WorldRect {
        let tl = worldPoint(CGPoint(x: 0, y: 0), size: size)
        let br = worldPoint(CGPoint(x: size.width, y: size.height), size: size)
        return WorldRect(minX: min(tl.x, br.x), minY: min(tl.y, br.y),
                         maxX: max(tl.x, br.x), maxY: max(tl.y, br.y))
    }

    /// The world-space minor cell size of the current grid at this zoom. The
    /// spacing ladder keeps the major cell near 250 points and the minor cell
    /// near 50, so snapping follows the same lines the renderer draws.
    func gridStep() -> Double {
        GridMetrics.spacing(pointsPerWorldUnit: settings.scale,
                            worldUnitsPerDisplayUnit: settings.lengthUnit.perUnit).minor
    }

    /// Rounds a point to the nearest lattice point of the current grid, or returns
    /// it unchanged when snapping is off or the step is not finite. Triangular and
    /// isometric grids test the three nearest rows or columns; polar grids round
    /// the radius and the angle to 15° spokes.
    func snapped(_ point: Vec2) -> Vec2 {
        guard settings.snap else {
            return point
        }
        let step = gridStep()
        guard step > 0, step.isFinite else {
            return point
        }
        switch settings.gridType {
        case .orthogonal, .orthogonalDense:
            return Vec2((point.x / step).rounded() * step,
                        (point.y / step).rounded() * step)
        case .triangular:
            let height = step * sqrt(3) / 2
            guard height > 0, height.isFinite else {
                return point
            }
            let baseRow = Int((point.y / height).rounded())
            var best = point
            var bestDistance = Double.greatestFiniteMagnitude
            for row in (baseRow - 1)...(baseRow + 1) {
                let offset = ((row % 2) + 2) % 2 == 0 ? 0 : step / 2
                let x = ((point.x - offset) / step).rounded() * step + offset
                let candidate = Vec2(x, Double(row) * height)
                let distance = candidate.distance(to: point)
                if distance < bestDistance {
                    best = candidate
                    bestDistance = distance
                }
            }
            return best
        case .polar:
            let radius = (point.length / step).rounded() * step
            let spoke = Double.pi / 12
            let angle = (atan2(point.y, point.x) / spoke).rounded() * spoke
            return Vec2(cos(angle) * radius, sin(angle) * radius)
        case .isometric:
            // The isometric lattice is the triangular lattice turned 90°:
            // vertical columns with staggered rows.
            let height = step * sqrt(3) / 2
            guard height > 0, height.isFinite else {
                return point
            }
            let baseColumn = Int((point.x / height).rounded())
            var best = point
            var bestDistance = Double.greatestFiniteMagnitude
            for column in (baseColumn - 1)...(baseColumn + 1) {
                let offset = ((column % 2) + 2) % 2 == 0 ? 0 : step / 2
                let y = ((point.y - offset) / step).rounded() * step + offset
                let candidate = Vec2(Double(column) * height, y)
                let distance = candidate.distance(to: point)
                if distance < bestDistance {
                    best = candidate
                    bestDistance = distance
                }
            }
            return best
        }
    }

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

    // MARK: on-canvas selection transforms

    /// Free positions that can be moved for the current selection. Selecting a
    /// polygon, circle or measurement collects the free points its construction
    /// depends on, so handles transform the whole object rather than nothing.
    var canTransformSelection: Bool {
        movablePointIDs(for: selection).count >= 2
    }

    /// The free positions that moving the given objects would change. Walks the
    /// parents and keeps free points, captions and parameters; a locked object
    /// stops the walk.
    func movablePointIDs(for ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        var result: [UUID] = []
        var pending = ids
        while let id = pending.popLast() {
            guard !seen.contains(id), let object = objectByID(id) else {
                continue
            }
            seen.insert(id)
            guard !object.isLocked else {
                continue
            }
            switch object.kind {
            case .freePoint, .caption, .parameter:
                result.append(id)
            default:
                pending.append(contentsOf: parents(of: object))
            }
        }
        return result
    }

    /// The current positions of the free points behind one object.
    func movablePositions(for id: UUID) -> [UUID: Vec2] {
        movablePositions(for: [id])
    }

    /// The current positions of the free points behind a set of objects, dropping
    /// any without a stored position.
    func movablePositions(for ids: [UUID]) -> [UUID: Vec2] {
        var positions: [UUID: Vec2] = [:]
        for pointID in movablePointIDs(for: ids) {
            if let position = objectByID(pointID)?.position {
                positions[pointID] = position
            }
        }
        return positions
    }

    /// Whether a whole construction can be dragged by its free ancestors. Rejects
    /// locked objects and kinds that follow other state, then needs at least one
    /// movable point. Angles move as a whole through their three defining
    /// points; measurements, captions and parameters move by their label only.
    func canMoveObject(_ id: UUID) -> Bool {
        guard let object = objectByID(id), !object.isLocked else {
            return false
        }
        switch object.kind {
        case .transformed, .locus, .measurement, .calculation, .caption,
             .parameter, .graph, .functionPlot, .table:
            return false
        default:
            return !movablePositions(for: id).isEmpty
        }
    }

    /// Moves free positions by a delta from a captured starting state, so a live
    /// drag recomputes from its start rather than accumulating. Locked points are
    /// skipped and the trace samples refresh afterwards.
    func translateMovablePoints(_ base: [UUID: Vec2], by delta: Vec2) {
        for (id, start) in base {
            guard let index = index(of: id), !objects[index].isLocked else {
                continue
            }
            objects[index].position = start + delta
        }
        recordTraceSamples()
    }

    /// Nudges the free points under the selection by a world-space delta,
    /// checkpointing under "nudge-selection" so a run of arrow keys undoes as one
    /// step.
    func nudgeSelection(by delta: Vec2) {
        guard !selection.isEmpty, delta.x.isFinite, delta.y.isFinite else {
            return
        }
        let positions = movablePositions(for: selection)
        guard !positions.isEmpty else {
            return
        }
        checkpoint(String(localized: "Nudge Selection"), coalescing: "nudge-selection")
        translateMovablePoints(positions, by: delta)
    }

    /// The world rectangle around the selection's movable points, or nil without
    /// two of them. A degenerate width or height is widened to 0.6 world units so
    /// the handles stay grabbable.
    func movableSelectionBounds() -> WorldRect? {
        guard canTransformSelection else {
            return nil
        }
        let points = movablePointIDs(for: selection).compactMap { id -> Vec2? in
            objectByID(id)?.position
        }
        guard var box = points.first.map({
            WorldRect(minX: $0.x, minY: $0.y, maxX: $0.x, maxY: $0.y)
        }) else {
            return nil
        }
        for p in points.dropFirst() {
            box.minX = min(box.minX, p.x)
            box.maxX = max(box.maxX, p.x)
            box.minY = min(box.minY, p.y)
            box.maxY = max(box.maxY, p.y)
        }
        let minimum = 0.6
        if box.width < minimum {
            let mid = (box.minX + box.maxX) / 2
            box.minX = mid - minimum / 2
            box.maxX = mid + minimum / 2
        }
        if box.height < minimum {
            let mid = (box.minY + box.maxY) / 2
            box.minY = mid - minimum / 2
            box.maxY = mid + minimum / 2
        }
        return box
    }

    /// The current positions of the free points behind the selection, keyed by
    /// point id.
    func movableSelectionPositions() -> [UUID: Vec2] {
        var positions: [UUID: Vec2] = [:]
        for id in movablePointIDs(for: selection) {
            if let position = objectByID(id)?.position {
                positions[id] = position
            }
        }
        return positions
    }

    /// Applies a scale and rotation to an earlier snapshot of free positions around
    /// `center`, so a live handle drag does not compound. A scale below 0.001 is
    /// rejected, and locked points stay put.
    func applyMovableSelection(_ base: [UUID: Vec2],
                               around center: Vec2,
                               scale: Double,
                               rotation: Double) {
        guard scale.isFinite, scale > 0.001 else {
            return
        }
        for i in objects.indices {
            guard let position = base[objects[i].id], !objects[i].isLocked else {
                continue
            }
            let relative = (position - center).scaled(scale)
            objects[i].position = center + (rotation == 0 ? relative : relative.rotated(by: rotation))
        }
    }

    /// Sets the vertical stretch relative to the horizontal scale and clamps the
    /// pan so the Double-safe window still holds. One equalises the axes.
    func setVerticalScale(_ value: Double) {
        guard value.isFinite, value > 0 else {
            return
        }
        verticalScale = value
        clampCenter()
    }

    /// Returns the view to the world origin without changing the zoom.
    func centerOrigin() {
        settings.center = .zero
    }

    /// Multiplies the zoom by a factor, clamped to the documented range of
    /// `GridMetrics.minimumScale` through `GridMetrics.maximumScale`.
    func zoom(by factor: Double) {
        setZoom(settings.scale * factor)
    }

    /// Sets the zoom directly, clamped to `GridMetrics.minimumScale` through
    /// `GridMetrics.maximumScale` points per world unit.
    func setZoom(_ value: Double) {
        guard value.isFinite else {
            return
        }
        settings.scale = min(max(value, GridMetrics.minimumScale), GridMetrics.maximumScale)
        clampCenter()
    }

    /// Pans the view by a screen-space delta converted through each axis scale,
    /// moving the centre opposite so the content follows the pointer.
    func pan(dx: Double, dy: Double) {
        settings.center = settings.center - Vec2(dx / scaleX, -dy / scaleY)
        clampCenter()
    }

    /// Keeps the world origin within `GridMetrics.maximumPanPoints` screen
    /// points of the viewport. That bounds the world coordinates and keeps the
    /// Double subtraction used to build vertices exact at every allowed zoom.
    func clampCenter() {
        let maxX = GridMetrics.maximumPanPoints / max(scaleX, GridMetrics.minimumScale)
        let maxY = GridMetrics.maximumPanPoints / max(scaleY, GridMetrics.minimumScale)
        settings.center = Vec2(min(max(settings.center.x, -maxX), maxX),
                               min(max(settings.center.y, -maxY), maxY))
    }

    /// Copies the shared canvas defaults onto this sketch, replacing presentation
    /// and snapping settings but keeping the document's own zoom and pan.
    func applyCanvasDefaults(_ new: CanvasSettings) {
        var current = settings
        current.grid = new.grid
        current.gridType = new.gridType
        current.gridColor = new.gridColor
        current.gridBold = new.gridBold
        current.backgroundColor = new.backgroundColor
        current.customBackground = new.customBackground
        current.paperBackground = new.paperBackground
        current.theme = new.theme
        current.useMetalRenderer = new.useMetalRenderer
        current.axes = new.axes
        current.axesLabels = new.axesLabels
        current.axesLabelStyle = new.axesLabelStyle
        current.snap = new.snap
        current.snapToPoints = new.snapToPoints
        current.snapToIntersections = new.snapToIntersections
        current.showLabels = new.showLabels
        current.autoNamePoints = new.autoNamePoints
        current.showLengths = new.showLengths
        current.smartGuides = new.smartGuides
        current.traceLength = new.traceLength
        current.traceFade = new.traceFade
        current.angleSnap = new.angleSnap
        current.lengthUnit = new.lengthUnit
        current.angleUnit = new.angleUnit
        current.precision = new.precision
        settings = current
    }

    /// Fits the sketch to the page, collecting visible points and path bounds under
    /// 1,000 units. An empty sketch or tiny canvas falls back to the origin at
    /// `SketchMetrics.pixelsPerCentimetre`.
    func fitCanvas(size: CGSize) {
        var e = evaluator()
        var pts: [Vec2] = []
        // Collect the visible points and path bounds.
        for object in objects where object.visible {
            let r = e.evaluate(object.id)
            if let p = r.point {
                pts.append(p)
            }
            if let b = r.path?.boundingBox {
                if b.width.isFinite && b.height.isFinite && b.width < 1_000 && b.height < 1_000 {
                    pts.append(Vec2(b.minX, b.minY))
                    pts.append(Vec2(b.maxX, b.maxY))
                }
            }
        }
        // Fall back to a default view for an empty sketch or a tiny canvas.
        guard !pts.isEmpty, size.width > 40, size.height > 40 else {
            settings.center = Vec2(0, 0)
            settings.scale = SketchMetrics.pixelsPerCentimetre
            return
        }
        // Fit the collected points.
        frame(points: pts, size: size)
    }

    /// Frames the current selection. Does nothing without a selection or on a
    /// canvas no larger than 40 points; otherwise collects its visible points and
    /// bounds and fits them.
    func zoomToSelection(size: CGSize) {
        guard !selection.isEmpty, size.width > 40, size.height > 40 else {
            return
        }
        var e = evaluator()
        var pts: [Vec2] = []
        // Collect the visible points and path bounds of the selection.
        for id in selection {
            guard let object = objectByID(id), object.visible else {
                continue
            }
            let r = e.evaluate(id)
            if let p = r.point {
                pts.append(p)
            }
            if let b = r.path?.boundingBox {
                if b.width.isFinite && b.height.isFinite && b.width < 1_000 && b.height < 1_000 {
                    pts.append(Vec2(b.minX, b.minY))
                    pts.append(Vec2(b.maxX, b.maxY))
                }
            }
        }
        frame(points: pts, size: size)
    }

    /// Centres the view on a set of world points and picks a zoom that leaves a margin.
    /// Pads a degenerate box to 2 world units, fits it with a 1.35 margin inside
    /// the canvas, and clamps the scale to 18–180 points per world unit.
    private func frame(points: [Vec2], size: CGSize) {
        guard !points.isEmpty else {
            return
        }
        var box = WorldRect(minX: points[0].x, minY: points[0].y,
                            maxX: points[0].x, maxY: points[0].y)
        for p in points {
            box.minX = min(box.minX, p.x)
            box.maxX = max(box.maxX, p.x)
            box.minY = min(box.minY, p.y)
            box.maxY = max(box.maxY, p.y)
        }
        let w = max(box.width, 2)
        let h = max(box.height, 2)
        settings.center = box.center
        // Account for any vertical stretch so the fitted box still fits both axes.
        let vertical = max(verticalScale, 1e-9)
        let fit = min(size.width / (w * 1.35), size.height / (h * 1.35) / vertical)
        settings.scale = min(max(fit, 18), 180)
        clampCenter()
    }

    // MARK: hit testing

    /// The topmost visible object within `tolerance` of a world point, or nil. Tests
    /// points, then angle bodies, then paths, fills and plots (9 screen points),
    /// then parameter cards and text boxes in draw order. The tolerance is never
    /// below 0.03 world units.
    func hitTest(_ p: Vec2, tolerance: Double) -> UUID? {
        let tol = max(tolerance, 0.03)
        var e = evaluator()
        // The shared index narrows the scan once it holds an extent for every
        // object; nil means this revision has none yet, so nothing is skipped.
        // The query box covers the widest phase tolerance below.
        let nearby = e.nearbyIDs(around: p, tolerance: tol + 0.1)
        var best: (UUID, Double)?
        // Points first.
        for object in objects.reversed() where object.visible {
            if let nearby, !nearby.contains(object.id) {
                continue
            }
            if let pt = e.evaluate(object.id).point {
                let d = pt.distance(to: p)
                if d <= tol + 0.04 {
                    if best == nil || d < best!.1 {
                        best = (object.id, d)
                    }
                }
            }
        }
        if let best {
            return best.0
        }
        // Angle bodies next, so dragging the marker moves the whole angle
        // instead of falling through to a card or an underlying segment.
        // Legs win over the vertex disc; the disc keeps a small marker grabbable.
        for object in objects.reversed() where object.visible {
            if let nearby, !nearby.contains(object.id) {
                continue
            }
            guard case .angle = object.kind else {
                continue
            }
            let result = e.evaluate(object.id)
            guard let (a, v, c) = result.anglePoints else {
                continue
            }
            if EvalPath.segment(a, v).distance(to: p) <= tol {
                return object.id
            }
            if EvalPath.segment(v, c).distance(to: p) <= tol {
                return object.id
            }
            if p.distance(to: v) <= tol + 0.1 {
                return object.id
            }
        }
        // Paths.
        for object in objects.reversed() where object.visible {
            if let nearby, !nearby.contains(object.id) {
                continue
            }
            if case .functionPlot(let expression) = object.kind {
                if var parser = Expression(expression) {
                    parser.usePlotUnits()
                    if let y = parser.evaluate(x: p.x), abs(y - p.y) * settings.scale <= 9 {
                        return object.id
                    }
                }
                continue
            }
            if let path = e.evaluate(object.id).path {
                if path.distance(to: p) <= tol {
                    return object.id
                }
                // A polygon interior is a target too; the winding-number rule
                // decides.
                if path.contains(p) {
                    return object.id
                }
            }
            if let fill = e.evaluate(object.id).fill, fill.contains(p) {
                return object.id
            }
        }
        // Parameter cards are rectangles around a numeric value.
        for object in objects.sorted(by: { $0.order < $1.order }).reversed()
        where object.visible && object.showLabel {
            guard case .parameter = object.kind else {
                continue
            }
            let center = object.position ?? .zero
            let halfWidth = 64 / settings.scale
            let halfHeight = 19 / settings.scale
            let rect = WorldRect(minX: center.x - halfWidth, minY: center.y - halfHeight,
                                 maxX: center.x + halfWidth, maxY: center.y + halfHeight)
            if rect.contains(p) {
                return object.id
            }
        }
        // Measurement / caption boxes.
        let textOrder = objects.sorted { $0.order < $1.order }
        for object in textOrder.reversed() where object.visible && object.showLabel {
            if case .parameter = object.kind {
                continue
            }
            let r = e.evaluate(object.id)
            guard let text = r.text, let anchor = r.anchor else {
                continue
            }
            let base = textBounds(text: text, anchor: anchor)
            var isCaption = false
            if case .caption = object.kind {
                isCaption = true
            }
            if isCaption {
                if base.inset(-0.1).contains(p) {
                    return object.id
                }
                continue
            }
            // The drawing pass nudges overlapping cards downward. Check the
            // same possible positions so a visible card stays clickable.
            var rect = base
            for _ in 0...12 {
                if rect.inset(-0.05).contains(p) {
                    return object.id
                }
                let step = rect.height + 4 / settings.scale
                rect = WorldRect(minX: rect.minX, minY: rect.minY - step,
                                 maxX: rect.maxX, maxY: rect.maxY - step)
            }
        }
        return nil
    }

    /// The world rectangle a 12-point medium label occupies at `anchor`: the
    /// measured string plus its 14 × 8 point padding, divided by `settings.scale`.
    func textBounds(text: String, anchor: Vec2) -> WorldRect {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let size = (text as NSString).size(withAttributes: [.font: font])
        let w = (size.width + 14) / settings.scale
        let h = (size.height + 8) / settings.scale
        return WorldRect(minX: anchor.x, minY: anchor.y, maxX: anchor.x + w, maxY: anchor.y + h)
    }

}
