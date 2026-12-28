// Grid and axes drawing: adaptive lines, ticks, labels and axis styling.

import SwiftUI

extension SketchCanvas {

    // MARK: - entry points

    /// Draws the complete grid: lines, axes, ticks and labels. Used by the
    /// canvas, printing and export.
    func drawGrid(context: inout GraphicsContext, size: CGSize, rect: WorldRect) {
        guard model.settings.grid || model.settings.axes else {
            return
        }
        guard rect.minX.isFinite, rect.maxX.isFinite,
              rect.minY.isFinite, rect.maxY.isFinite,
              rect.maxX > rect.minX, rect.maxY > rect.minY else {
            return
        }
        let plan = gridPlan(rect: rect)
        if model.settings.grid {
            drawGridLines(context: &context, size: size, rect: rect, plan: plan)
        }
        if model.settings.axes {
            drawAxesLines(context: &context, size: size)
        }
        drawGridOverlay(context: &context, size: size, rect: rect, plan: plan)
    }

    /// The axis rule is three device pixels on Retina and two on non-Retina,
    /// keeping it clearly heavier than the major grid lines.
    var axisWidthPixels: Double {
        gridDisplayScale >= 2 ? 3 : 2
    }

    /// Draws the two world axes in the thickest tier, wherever the origin is.
    /// They are filled rectangles, not strokes, so their edges sit exactly on
    /// device-pixel boundaries.
    func drawAxesLines(context: inout GraphicsContext, size: CGSize) {
        let origin = model.screenPoint(Vec2(0, 0), size: size)
        var axes = Path()
        if origin.y >= 0, origin.y <= size.height {
            axes.addRect(horizontalRuleRect(y: origin.y, widthPixels: axisWidthPixels,
                                            x: 0, width: size.width))
        }
        if origin.x >= 0, origin.x <= size.width {
            axes.addRect(verticalRuleRect(x: origin.x, widthPixels: axisWidthPixels,
                                          y: 0, height: size.height))
        }
        context.fill(axes, with: .color(opaqueGridColor(palette.ink,
                                                        alpha: GridMetrics.axisGridOpacity)))
        if model.settings.axesArrows {
            drawAxisArrows(context: &context, size: size, origin: origin)
        }
    }

    /// Draws only the grid rules. Printing, export and the plain SwiftUI canvas
    /// all use this path; labels and ticks follow in the overlay.
    func drawGridLines(context: inout GraphicsContext, size: CGSize,
                       rect: WorldRect, plan: GridMetrics.Plan) {
        switch model.settings.gridType {
        case .orthogonal, .orthogonalDense:
            drawOrthogonalGrid(context: &context, size: size, rect: rect, plan: plan)
        case .triangular:
            drawTriangularGrid(context: &context, size: size, rect: rect, plan: plan)
        case .polar:
            drawPolarGrid(context: &context, size: size, rect: rect, plan: plan)
        case .isometric:
            drawIsometricGrid(context: &context, size: size, rect: rect, plan: plan)
        }
    }

    /// Draws the axis ticks, axis names, origin mark and numbered labels. This
    /// is the SwiftUI text overlay; it reads the same visible plan as the rules,
    /// so numbers always sit on major lines.
    func drawGridOverlay(context: inout GraphicsContext, size: CGSize,
                         rect: WorldRect, plan: GridMetrics.Plan) {
        let settings = model.settings
        // Ticks belong to the axes themselves, so every grid type draws them.
        drawAxisTicks(context: &context, size: size, plan: plan)
        let orthogonal = settings.gridType == .orthogonal || settings.gridType == .orthogonalDense
        guard orthogonal, settings.axes, settings.axesLabels else {
            return
        }
        drawAxisLabels(context: &context, size: size, plan: plan)
    }

    // MARK: - device pixels

    /// The current display scale, floored at one so the canvas never divides by
    /// zero before a window exists.
    var gridDisplayScale: CGFloat {
        max(displayScale, 1)
    }

    /// A line width in points that rounds to exactly `pixels` device pixels.
    func pixelLineWidth(_ pixels: Double) -> CGFloat {
        CGFloat(GridMetrics.PixelAlignment.deviceWidth(pixels)) / gridDisplayScale
    }

    /// The canvas background the grid is composited over, used to pre-blend
    /// low-alpha grid colours so the drawn pixels are opaque.
    var gridBackground: RGBA {
        printing ? RGBA(1, 1, 1)
            : model.settings.displayBackground(systemDark: palette.isDark)
    }

    /// Blends a colour against the canvas background once, returning an opaque
    /// colour. Drawing opaque avoids faint half-covered pixels and matches the
    /// old SwiftUI appearance without relying on layer alpha.
    func opaqueGridColor(_ color: RGBA, alpha: Double) -> Color {
        let bg = gridBackground
        let t = min(max(alpha, 0), 1)
        return RGBA(bg.r + (color.r - bg.r) * t,
                    bg.g + (color.g - bg.g) * t,
                    bg.b + (color.b - bg.b) * t,
                    1).color
    }

    /// Snaps a screen coordinate to a device-pixel centre (odd width) or pixel
    /// boundary (even width), returned in points.
    func snappedScreen(_ coordinate: CGFloat, widthPixels: Double) -> CGFloat {
        let device = Double(coordinate) * Double(gridDisplayScale)
        let snapped = GridMetrics.PixelAlignment.center(device, width: widthPixels)
        return CGFloat(snapped) / gridDisplayScale
    }

    /// A vertical rule as a rectangle whose edges land on whole device pixels.
    func verticalRuleRect(x: CGFloat, widthPixels: Double, y: CGFloat,
                          height: CGFloat) -> CGRect {
        let width = CGFloat(GridMetrics.PixelAlignment.deviceWidth(widthPixels)) / gridDisplayScale
        let center = snappedScreen(x, widthPixels: widthPixels)
        return CGRect(x: center - width / 2, y: y, width: width, height: height)
    }

    /// A horizontal rule as a rectangle whose edges land on whole device pixels.
    func horizontalRuleRect(y: CGFloat, widthPixels: Double, x: CGFloat,
                            width: CGFloat) -> CGRect {
        let height = CGFloat(GridMetrics.PixelAlignment.deviceWidth(widthPixels)) / gridDisplayScale
        let center = snappedScreen(y, widthPixels: widthPixels)
        return CGRect(x: x, y: center - height / 2, width: width, height: height)
    }

    /// The visible plan shared by the rules, ticks and labels. Each axis uses its
    /// own scale, so unlinked x and y scales choose different steps.
    func gridPlan(rect: WorldRect) -> GridMetrics.Plan {
        GridMetrics.plan(rect: rect,
                         scaleX: model.scaleX,
                         scaleY: model.scaleY,
                         worldUnitsPerDisplayUnit: model.settings.lengthUnit.perUnit,
                         targetSpacing: model.settings.gridTargetSpacing)
    }

    // MARK: - orthogonal

    /// Draws thin minor lines, darker major lines and the two axes. Minor lines
    /// that coincide with a major line are skipped so the tiers never stack.
    /// Rules are one to three device pixels wide and snapped to the pixel grid.
    func drawOrthogonalGrid(context: inout GraphicsContext, size: CGSize,
                            rect: WorldRect, plan: GridMetrics.Plan) {
        let settings = model.settings
        let bold = settings.gridBold
        let subdivisions = plan.x.spacing.subdivisions
        let ySubdivisions = plan.y.spacing.subdivisions
        let minorPixels = bold ? 2.0 : 1.0
        let majorPixels = bold ? 3.0 : 2.0

        // Minor tier: filled one-pixel rectangles, opaque against the background.
        var minor = Path()
        for index in plan.x.minorRange where index % subdivisions != 0 {
            let x = Double(index) * plan.x.spacing.minor
            let sx = model.screenPoint(Vec2(x, 0), size: size).x
            guard sx.isFinite else {
                continue
            }
            minor.addRect(verticalRuleRect(x: sx, widthPixels: minorPixels,
                                           y: 0, height: size.height))
        }
        for index in plan.y.minorRange where index % ySubdivisions != 0 {
            let y = Double(index) * plan.y.spacing.minor
            let sy = model.screenPoint(Vec2(0, y), size: size).y
            guard sy.isFinite else {
                continue
            }
            minor.addRect(horizontalRuleRect(y: sy, widthPixels: minorPixels,
                                             x: 0, width: size.width))
        }
        context.fill(minor, with: .color(opaqueGridColor(palette.grid,
                                                         alpha: bold
                                                             ? GridMetrics.boldMinorGridOpacity
                                                             : GridMetrics.minorGridOpacity)))

        // Major tier: same one-pixel width, darker colour.
        var major = Path()
        for index in plan.x.majorRange {
            let x = Double(index) * plan.x.spacing.major
            let sx = model.screenPoint(Vec2(x, 0), size: size).x
            guard sx.isFinite else {
                continue
            }
            major.addRect(verticalRuleRect(x: sx, widthPixels: majorPixels,
                                           y: 0, height: size.height))
        }
        for index in plan.y.majorRange {
            let y = Double(index) * plan.y.spacing.major
            let sy = model.screenPoint(Vec2(0, y), size: size).y
            guard sy.isFinite else {
                continue
            }
            major.addRect(horizontalRuleRect(y: sy, widthPixels: majorPixels,
                                             x: 0, width: size.width))
        }
        context.fill(major, with: .color(opaqueGridColor(palette.grid,
                                                         alpha: bold
                                                             ? GridMetrics.boldMajorGridOpacity
                                                             : GridMetrics.majorGridOpacity)))
    }


    // MARK: - triangular

    /// Draws a triangular grid from the shared world-space rules: horizontal
    /// rows plus two diagonal families at slopes ±√3.
    func drawTriangularGrid(context: inout GraphicsContext, size: CGSize,
                            rect: WorldRect, plan: GridMetrics.Plan) {
        strokeGrid(GridMetrics.triangularLines(rect: rect, plan: plan),
                   context: &context, size: size)
    }

    // MARK: - isometric

    /// Draws an isometric grid from the shared world-space rules: vertical
    /// columns plus two shallow diagonal families at slopes ±1/√3.
    func drawIsometricGrid(context: inout GraphicsContext, size: CGSize,
                           rect: WorldRect, plan: GridMetrics.Plan) {
        strokeGrid(GridMetrics.isometricLines(rect: rect, plan: plan),
                   context: &context, size: size)
    }

    // MARK: - polar

    /// Draws the shared polar rings and spokes around the world origin, using
    /// the canvas's axis scales for each ellipse and the visible corners for the
    /// spoke length.
    func drawPolarGrid(context: inout GraphicsContext, size: CGSize,
                       rect: WorldRect, plan: GridMetrics.Plan) {
        guard let grid = GridMetrics.polarGrid(rect: rect, plan: plan) else {
            return
        }
        let center = model.screenPoint(Vec2(0, 0), size: size)
        var minor = Path()
        var major = Path()
        for ring in grid.rings {
            let rx = CGFloat(ring.radius * model.scaleX)
            let ry = CGFloat(ring.radius * model.scaleY)
            guard rx.isFinite, ry.isFinite, rx < 1e9, ry < 1e9 else {
                continue
            }
            let ellipse = CGRect(x: center.x - rx, y: center.y - ry,
                                 width: rx * 2, height: ry * 2)
            if ring.major {
                major.addEllipse(in: ellipse)
            } else {
                minor.addEllipse(in: ellipse)
            }
        }
        let corners = [
            Vec2(rect.minX, rect.minY),
            Vec2(rect.minX, rect.maxY),
            Vec2(rect.maxX, rect.minY),
            Vec2(rect.maxX, rect.maxY)
        ]
        let maxScreenRadius = corners.map { corner -> Double in
            let p = model.screenPoint(corner, size: size)
            return hypot(Double(p.x - center.x), Double(p.y - center.y))
        }.max() ?? 0
        let spokeLength = maxScreenRadius + 32
        for spoke in grid.spokes {
            let end = CGPoint(x: center.x + cos(spoke.angle) * spokeLength,
                              y: center.y - sin(spoke.angle) * spokeLength)
            if spoke.major {
                major.move(to: center)
                major.addLine(to: end)
            } else {
                minor.move(to: center)
                minor.addLine(to: end)
            }
        }
        strokeGrid(minor: minor, major: major, context: &context)
    }

    /// Projects world-space grid rules into the canvas and groups them into the
    /// minor and major tiers.
    private func strokeGrid(_ rules: [GridMetrics.Line],
                            context: inout GraphicsContext, size: CGSize) {
        var minor = Path()
        var major = Path()
        for rule in rules {
            let a = model.screenPoint(rule.from, size: size)
            let b = model.screenPoint(rule.to, size: size)
            if rule.major {
                major.move(to: a)
                major.addLine(to: b)
            } else {
                minor.move(to: a)
                minor.addLine(to: b)
            }
        }
        strokeGrid(minor: minor, major: major, context: &context)
    }

    /// Strokes the grid's minor and major paths with the theme's opacities and
    /// the normal or bold line widths.
    private func strokeGrid(minor: Path, major: Path, context: inout GraphicsContext) {
        let bold = model.settings.gridBold
        let color = palette.grid
        context.stroke(minor, with: .color(opaqueGridColor(color, alpha: bold
                                                          ? GridMetrics.boldMinorGridOpacity
                                                          : GridMetrics.minorGridOpacity)),
                       lineWidth: pixelLineWidth(bold ? 2 : 1))
        context.stroke(major, with: .color(opaqueGridColor(color, alpha: bold
                                                          ? GridMetrics.boldMajorGridOpacity
                                                          : GridMetrics.majorGridOpacity)),
                       lineWidth: pixelLineWidth(bold ? 3 : 2))
    }
}
