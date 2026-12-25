// Screen and world conversion, viewport, zoom and fit.

import SwiftUI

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
    /// The viewport centre sits at the canvas centre and the viewport scale
    /// gives points per world unit; y flips because screen y grows downward.
    /// The vertical axis may be stretched independently by `verticalScale`.
    func screenPoint(_ p: Vec2, size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + (p.x - viewport.center.x) * scaleX,
                y: size.height / 2 - (p.y - viewport.center.y) * scaleY)
    }

    /// Converts a screen point to world coordinates for a canvas of `size`.
    /// The inverse of `screenPoint`: offset from the canvas centre, divide by
    /// the axis scale, and flip y back to the mathematical orientation.
    func worldPoint(_ p: CGPoint, size: CGSize) -> Vec2 {
        Vec2(viewport.center.x + (p.x - size.width / 2) / scaleX,
             viewport.center.y - (p.y - size.height / 2) / scaleY)
    }

    /// Points per world unit on the horizontal axis.
    var scaleX: Double {
        viewport.scale
    }

    /// Points per world unit on the vertical axis, including any independent
    /// vertical stretch. Never zero.
    var scaleY: Double {
        viewport.scale * max(verticalScale, 1e-9)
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
        GridMetrics.spacing(pointsPerWorldUnit: viewport.scale,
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
        updateViewport(center: .zero, scale: viewport.scale)
    }

    /// Multiplies the zoom by a factor, clamped to the documented range of
    /// `GridMetrics.minimumScale` through `GridMetrics.maximumScale`.
    func zoom(by factor: Double) {
        setZoom(viewport.scale * factor)
    }

    /// Sets the zoom directly, clamped to `GridMetrics.minimumScale` through
    /// `GridMetrics.maximumScale` points per world unit.
    func setZoom(_ value: Double) {
        guard value.isFinite else {
            return
        }
        updateViewport(center: viewport.center, scale: value)
    }

    /// Pans the view by a screen-space delta converted through each axis scale,
    /// moving the centre opposite so the content follows the pointer.
    func pan(dx: Double, dy: Double) {
        updateViewport(center: viewport.center - Vec2(dx / scaleX, -dy / scaleY),
                       scale: viewport.scale)
    }

    /// Keeps the world origin within `GridMetrics.maximumPanPoints` screen
    /// points of the viewport. That bounds the world coordinates and keeps the
    /// Double subtraction used to build vertices exact at every allowed zoom.
    func clampCenter() {
        updateViewport(center: viewport.center, scale: viewport.scale)
    }

    /// Copies the shared canvas defaults onto this sketch, replacing presentation
    /// and snapping settings but keeping the document's own zoom and pan. Only
    /// the document-owned fields are written; the live viewport is untouched.
    func applyCanvasDefaults(_ new: CanvasSettings) {
        var current = document.settings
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
        if current != document.settings {
            document.settings = current
        }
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
            updateViewport(center: .zero, scale: SketchMetrics.pixelsPerCentimetre)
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
        // Account for any vertical stretch so the fitted box still fits both axes.
        let vertical = max(verticalScale, 1e-9)
        let fit = min(size.width / (w * 1.35), size.height / (h * 1.35) / vertical)
        updateViewport(center: box.center, scale: min(max(fit, 18), 180))
    }

}
