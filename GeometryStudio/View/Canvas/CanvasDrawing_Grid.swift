// Grid, axes and coordinate systems.

import SwiftUI
import AppKit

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

    /// The axis rule is two device pixels on Retina and one on non-Retina,
    /// matching the previous Core Graphics stroke while staying crisp.
    var axisWidthPixels: Double {
        gridDisplayScale >= 2 ? 2 : 1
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
        let orthogonal = settings.gridType == .orthogonal || settings.gridType == .orthogonalDense
        guard orthogonal else {
            return
        }
        drawAxisTicks(context: &context, size: size, plan: plan)
        guard settings.axes, settings.axesLabels else {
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
                         worldUnitsPerDisplayUnit: model.settings.lengthUnit.perUnit)
    }

    // MARK: - orthogonal

    /// Draws thin minor lines, darker major lines and the two axes. Minor lines
    /// that coincide with a major line are skipped so the tiers never stack.
    /// Rules are one or two device pixels wide and snapped to the pixel grid.
    func drawOrthogonalGrid(context: inout GraphicsContext, size: CGSize,
                            rect: WorldRect, plan: GridMetrics.Plan) {
        let settings = model.settings
        let bold = settings.gridBold
        let subdivisions = plan.x.spacing.subdivisions
        let ySubdivisions = plan.y.spacing.subdivisions
        let minorPixels = 1.0
        let majorPixels = bold ? 2.0 : 1.0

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

    /// Draws two short ticks per minor line along each visible axis. Icons stay
    /// out of the grid path so the tick width is independent of the line tiers.
    func drawAxisTicks(context: inout GraphicsContext, size: CGSize, plan: GridMetrics.Plan) {
        guard model.settings.axes else {
            return
        }
        let origin = model.screenPoint(Vec2(0, 0), size: size)
        let xVisible = origin.y >= 0 && origin.y <= size.height
        let yVisible = origin.x >= 0 && origin.x <= size.width
        guard xVisible || yVisible else {
            return
        }
        var ticks = Path()
        let half: CGFloat = 3
        if xVisible {
            for index in plan.x.minorRange {
                let x = Double(index) * plan.x.spacing.minor
                let sx = model.screenPoint(Vec2(x, 0), size: size).x
                guard sx.isFinite else {
                    continue
                }
                ticks.addRect(verticalRuleRect(x: sx, widthPixels: 1,
                                               y: origin.y - half, height: half * 2))
            }
        }
        if yVisible {
            for index in plan.y.minorRange {
                let y = Double(index) * plan.y.spacing.minor
                let sy = model.screenPoint(Vec2(0, y), size: size).y
                guard sy.isFinite else {
                    continue
                }
                ticks.addRect(horizontalRuleRect(y: sy, widthPixels: 1,
                                                 x: origin.x - half, width: half * 2))
            }
        }
        context.fill(ticks, with: .color(opaqueGridColor(palette.ink,
                                                         alpha: GridMetrics.axisGridOpacity)))
    }

    /// Draws numbers on major lines only. Labels follow the axis when it is on
    /// screen and pin to the nearest viewport edge when it is not, so panning
    /// never leaves the canvas unlabelled. Labels that would clip at an edge or
    /// collide with the axis name are skipped.
    func drawAxisLabels(context: inout GraphicsContext, size: CGSize, plan: GridMetrics.Plan) {
        let origin = model.screenPoint(Vec2(0, 0), size: size)
        let font = axisLabelFont(model.settings.axesLabelStyle)
        let color = palette.axisLabel.color
        let perUnit = max(model.settings.lengthUnit.perUnit, 1e-9)
        let xAxisOnScreen = origin.y >= 0 && origin.y <= size.height
        let yAxisOnScreen = origin.x >= 0 && origin.x <= size.width

        // Axis names are part of the overlay and reserve their boxes below.
        var reserved: [CGRect] = []
        if xAxisOnScreen {
            reserved.append(drawAxisName("x", at: CGPoint(x: size.width - 16, y: origin.y - 7),
                                         anchor: .bottomTrailing, font: font,
                                         color: color, context: &context, size: size))
        }
        if yAxisOnScreen {
            reserved.append(drawAxisName("y", at: CGPoint(x: origin.x + 9, y: 10),
                                         anchor: .topLeading, font: font,
                                         color: color, context: &context, size: size))
        }

        // X labels: below the axis, or pinned to the top/bottom edge.
        let xLabelY: CGFloat
        let xAnchor: UnitPoint
        if xAxisOnScreen {
            xLabelY = min(max(origin.y + 14, 11), size.height - 11)
            xAnchor = .top
        } else if origin.y < 0 {
            xLabelY = 11
            xAnchor = .top
        } else {
            xLabelY = size.height - 11
            xAnchor = .bottom
        }
        for index in plan.x.majorRange where index != 0 {
            let value = Double(index) * plan.x.spacing.major
            let screen = model.screenPoint(Vec2(value, 0), size: size).x
            // A label far outside the viewport cannot fit inside it; skip it
            // before laying out any text.
            guard screen.isFinite, screen > -80, screen < size.width + 80 else {
                continue
            }
            let text = Text(verbatim: GridMetrics.formatLabel(worldValue: value,
                                                    worldUnitsPerDisplayUnit: perUnit))
                .font(font)
                .foregroundStyle(color)
            // Resolve once, measure the resolved text and draw that same value.
            let resolved = context.resolve(text)
            let box = labelBox(resolved, center: CGPoint(x: screen, y: xLabelY),
                               anchor: xAnchor, size: size)
            guard isLabelVisible(box, in: size), !reserved.contains(where: { $0.intersects(box) }) else {
                continue
            }
            context.draw(resolved, at: CGPoint(x: screen, y: xLabelY), anchor: xAnchor)
        }

        // Y labels: left of the axis, or pinned to the left/right edge.
        let yLabelX: CGFloat
        let yAnchor: UnitPoint
        if yAxisOnScreen {
            yLabelX = min(max(origin.x - 9, 11), size.width - 11)
            yAnchor = .trailing
        } else if origin.x < 0 {
            yLabelX = 11
            yAnchor = .leading
        } else {
            yLabelX = size.width - 11
            yAnchor = .trailing
        }
        for index in plan.y.majorRange where index != 0 {
            let value = Double(index) * plan.y.spacing.major
            let screen = model.screenPoint(Vec2(0, value), size: size).y
            guard screen.isFinite, screen > -40, screen < size.height + 40 else {
                continue
            }
            let text = Text(verbatim: GridMetrics.formatLabel(worldValue: value,
                                                    worldUnitsPerDisplayUnit: perUnit))
                .font(font)
                .foregroundStyle(color)
            let resolved = context.resolve(text)
            let box = labelBox(resolved, center: CGPoint(x: yLabelX, y: screen),
                               anchor: yAnchor, size: size)
            guard isLabelVisible(box, in: size), !reserved.contains(where: { $0.intersects(box) }) else {
                continue
            }
            context.draw(resolved, at: CGPoint(x: yLabelX, y: screen), anchor: yAnchor)
        }

        // The origin gets one "0" when it clears the edges, the ticks and the names.
        guard xAxisOnScreen, yAxisOnScreen,
              origin.x > 8, origin.x < size.width - 8,
              origin.y > 8, origin.y < size.height - 8 else {
            return
        }
        let zero = Text("0")
            .font(font)
            .foregroundStyle(color.opacity(0.9))
        let resolvedZero = context.resolve(zero)
        let zeroBox = labelBox(resolvedZero,
                               center: CGPoint(x: origin.x - 8, y: origin.y + 8),
                               anchor: .topTrailing, size: size)
        if isLabelVisible(zeroBox, in: size), !reserved.contains(where: { $0.intersects(zeroBox) }) {
            context.draw(resolvedZero, at: CGPoint(x: origin.x - 8, y: origin.y + 8),
                         anchor: .topTrailing)
        }
    }

    /// Draws one axis name and returns its reserved box, clamped inside the view.
    func drawAxisName(_ name: String, at point: CGPoint, anchor: UnitPoint, font: Font,
                      color: Color, context: inout GraphicsContext, size: CGSize) -> CGRect {
        let text = Text(verbatim: name)
            .font(font)
            .foregroundStyle(color.opacity(0.8))
        let resolved = context.resolve(text)
        let box = labelBox(resolved, center: point, anchor: anchor, size: size)
        context.draw(resolved, at: point, anchor: anchor)
        return box
    }

    /// Approximate screen box of an already resolved label drawn with `anchor`,
    /// including a small padding, used for edge and collision checks. Measuring
    /// the resolved text lets the caller draw that same value instead of
    /// resolving the label a second time on every redraw.
    func labelBox(_ resolved: GraphicsContext.ResolvedText, center: CGPoint,
                  anchor: UnitPoint, size: CGSize) -> CGRect {
        let measured = resolved.measure(in: CGSize(width: size.width, height: size.height))
        let width = max(measured.width, 8) + 4
        let height = max(measured.height, 8) + 2
        let origin = CGPoint(x: center.x - width * anchor.x,
                             y: center.y - height * anchor.y)
        return CGRect(origin: origin, size: CGSize(width: width, height: height))
    }

    /// True when a label box fits fully inside the viewport with a two-point margin.
    func isLabelVisible(_ box: CGRect, in size: CGSize) -> Bool {
        box.minX >= 2 && box.maxX <= size.width - 2
            && box.minY >= 2 && box.maxY <= size.height - 2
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
    /// the bold-mode widths.
    private func strokeGrid(minor: Path, major: Path, context: inout GraphicsContext) {
        let bold = model.settings.gridBold
        let color = palette.grid
        context.stroke(minor, with: .color(opaqueGridColor(color, alpha: bold
                                                          ? GridMetrics.boldMinorGridOpacity
                                                          : GridMetrics.minorGridOpacity)),
                       lineWidth: pixelLineWidth(1))
        context.stroke(major, with: .color(opaqueGridColor(color, alpha: bold
                                                          ? GridMetrics.boldMajorGridOpacity
                                                          : GridMetrics.majorGridOpacity)),
                       lineWidth: pixelLineWidth(bold ? 2 : 1))
    }

    // MARK: - coordinate systems

    /// Draws the cartesian or polar grid each visible coordinate system carries,
    /// in the object's colour, with its own axes and numbered cartesian cells.
    /// A cell only draws while it measures between 8 and 4,000 screen points.
    func drawCoordinateSystems(context: inout GraphicsContext, size: CGSize) {
        // Most sketches carry no coordinate-system objects; skip building an
        // evaluator when there is nothing to draw.
        guard model.objects.contains(where: { object in
            if case .coordinateSystem = object.kind {
                return true
            }
            return false
        }) else {
            return
        }
        var e = model.evaluator()
        for object in model.objects where object.visible {
            guard case .coordinateSystem(let kind, let originID, let step, let unit) = object.kind,
                  let origin = e.point(originID), step > 0, step.isFinite else {
                continue
            }
            let stepX = step * model.scaleX
            let stepY = step * model.scaleY
            guard stepX >= 8, stepX < 4_000, stepY >= 8, stepY < 4_000 else {
                continue
            }
            let colorRGBA = palette.resolve(object.style.color)
            let color = colorRGBA.color
            let center = model.screenPoint(origin, size: size)
            var path = Path()

            // Grid path in the object's colour, per system kind.
            switch kind {
            case .cartesian:
                let horizontal = Int(size.width / CGFloat(stepX)) + 2
                let vertical = Int(size.height / CGFloat(stepY)) + 2
                for index in -horizontal...horizontal {
                    let x = center.x + CGFloat(index) * CGFloat(stepX)
                    guard x >= 0, x <= size.width else {
                        continue
                    }
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
                for index in -vertical...vertical {
                    let y = center.y + CGFloat(index) * CGFloat(stepY)
                    guard y >= 0, y <= size.height else {
                        continue
                    }
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }

            case .polar:
                let maxRadius = hypot(size.width, size.height)
                let rings = min(60, Int(maxRadius / CGFloat(min(stepX, stepY))) + 1)
                if rings > 0 {
                    for ring in 1...rings {
                        let rx = CGFloat(ring) * CGFloat(stepX)
                        let ry = CGFloat(ring) * CGFloat(stepY)
                        path.addEllipse(in: CGRect(x: center.x - rx, y: center.y - ry,
                                                   width: rx * 2, height: ry * 2))
                    }
                }
                for index in 0..<24 {
                    let angle = Double(index) * .pi / 12
                    path.move(to: center)
                    path.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * maxRadius,
                                             y: center.y - CGFloat(sin(angle)) * maxRadius))
                }
            }

            context.stroke(path, with: .color(opaqueGridColor(colorRGBA,
                                                              alpha: GridMetrics.coordinateGridOpacity)),
                           lineWidth: pixelLineWidth(1))

            // Axes through the system's own origin, brighter than the grid.
            var axes = Path()
            axes.move(to: CGPoint(x: 0, y: center.y))
            axes.addLine(to: CGPoint(x: size.width, y: center.y))
            axes.move(to: CGPoint(x: center.x, y: 0))
            axes.addLine(to: CGPoint(x: center.x, y: size.height))
            context.stroke(axes, with: .color(opaqueGridColor(colorRGBA,
                                                              alpha: GridMetrics.coordinateAxisOpacity)),
                           lineWidth: 1)

            guard kind == .cartesian else {
                continue
            }
            // Numbers every cell at least 55 screen points apart.
            let perUnit = max(unit.perUnit, 1e-9)
            let everyX = max(1, Int((55 / stepX).rounded(.up)))
            let everyY = max(1, Int((55 / stepY).rounded(.up)))
            let horizontal = Int(size.width / CGFloat(stepX)) + 2
            let vertical = Int(size.height / CGFloat(stepY)) + 2
            let labelFont = Font.system(.caption2, design: .rounded)
            for index in stride(from: -horizontal, through: horizontal, by: everyX) where index != 0 {
                let x = center.x + CGFloat(index) * CGFloat(stepX)
                guard x >= 10, x <= size.width - 10 else {
                    continue
                }
                let text = Text(verbatim: GridMetrics.cleanNumber(Double(index) * step / perUnit))
                    .font(labelFont)
                    .foregroundStyle(color.opacity(0.7))
                context.draw(text, at: CGPoint(x: x, y: min(max(center.y + 12, 10), size.height - 10)),
                             anchor: .top)
            }
            for index in stride(from: -vertical, through: vertical, by: everyY) where index != 0 {
                let y = center.y + CGFloat(index) * CGFloat(stepY)
                guard y >= 10, y <= size.height - 10 else {
                    continue
                }
                let text = Text(verbatim: GridMetrics.cleanNumber(Double(index) * step / perUnit))
                    .font(labelFont)
                    .foregroundStyle(color.opacity(0.7))
                context.draw(text, at: CGPoint(x: min(max(center.x - 8, 10), size.width - 10), y: y),
                             anchor: .trailing)
            }
        }
    }

    /// The caption font for axis numbers: the style's design, serif when set and
    /// rounded otherwise, at its bold or regular weight.
    func axisLabelFont(_ style: AxisLabelStyle) -> Font {
        Font.system(.caption2,
                    design: style.serif ? .serif : .rounded,
                    weight: style.bold ? .bold : .regular)
    }
}

/// A blank sketch with the grid and axes on, so the grid previews have nothing
/// else in them.
@MainActor
private func gridPreviewModel(_ type: GridType = .orthogonal) -> SketchModel {
    let model = SketchModel()
    model.settings.grid = true
    model.settings.axes = true
    model.settings.gridType = type
    return model
}

/// A blank sketch carrying one coordinate system of the given kind, with the
/// document grid and axes off so only that system draws.
@MainActor
private func coordinateSystemPreviewModel(_ kind: CoordinateKind) -> SketchModel {
    let model = SketchModel()
    model.settings.grid = false
    model.settings.axes = false
    let origin = model.add(kind: .freePoint, label: "O",
                           position: .zero, silent: true)
    model.add(kind: .coordinateSystem(kind: kind, origin: origin, step: 0.5,
                                      unit: model.settings.lengthUnit),
              label: "", silent: true)
    return model
}

/// Draws only the grid for a model, used by the grid-style previews.
private struct GridPreviewCanvas: View {
    let model: SketchModel

    var body: some View {
        let canvas = SketchCanvas(model: model, onTextAt: { _ in })
        Canvas { context, size in
            canvas.drawGrid(context: &context, size: size,
                            rect: model.visibleRect(size: size))
        }
        .background(model.settings.displayBackground(systemDark: false).color)
        .frame(width: 560, height: 380)
    }
}

/// Draws only the coordinate systems for a model, used by their previews.
private struct CoordinateSystemPreviewCanvas: View {
    let model: SketchModel

    var body: some View {
        let canvas = SketchCanvas(model: model, onTextAt: { _ in })
        Canvas { context, size in
            canvas.drawCoordinateSystems(context: &context, size: size)
        }
        .background(model.settings.displayBackground(systemDark: false).color)
        .frame(width: 560, height: 380)
    }
}

#Preview("Grid") {
    GridPreviewCanvas(model: gridPreviewModel())
}

#Preview("Grid: dense") {
    GridPreviewCanvas(model: gridPreviewModel(.orthogonalDense))
}

#Preview("Grid: triangular") {
    GridPreviewCanvas(model: gridPreviewModel(.triangular))
}

#Preview("Grid: isometric") {
    GridPreviewCanvas(model: gridPreviewModel(.isometric))
}

#Preview("Grid: polar") {
    GridPreviewCanvas(model: gridPreviewModel(.polar))
}

#Preview("Coordinate system: Cartesian") {
    CoordinateSystemPreviewCanvas(model: coordinateSystemPreviewModel(.cartesian))
}

#Preview("Coordinate system: Polar") {
    CoordinateSystemPreviewCanvas(model: coordinateSystemPreviewModel(.polar))
}
