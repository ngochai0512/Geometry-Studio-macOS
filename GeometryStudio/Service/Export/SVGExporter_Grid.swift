// SVG grid, axes and scale bar.

import Foundation

extension SVGExporter {
    // MARK: - Grid and scale bar

    /// Emits the grid, axes and axis labels as SVG parts.
    /// The spacing comes from `GridMetrics.spacing`, so the export uses the same
    /// 1-2-5 steps and minor/major tiers as the canvas. Returns nothing when grid
    /// and axes are both off.
    func gridParts() -> [String] {
        guard settings.grid || settings.axes else {
            return []
        }
        let plan = GridMetrics.plan(rect: visibleRect,
                                    scaleX: settings.scale,
                                    scaleY: settings.scale,
                                    worldUnitsPerDisplayUnit: settings.lengthUnit.perUnit)
        var parts: [String] = []

        // Grid lines: minor plus major for orthogonal, one path for the rest.
        if settings.grid {
            let gridColor = hex(settings.gridColor)
            let bold = settings.gridBold
            switch settings.gridType {
            case .orthogonal, .orthogonalDense:
                parts.append(element("path", [("d", gridLines(plan: plan, major: false)),
                                              ("fill", "none"),
                                              ("stroke", gridColor),
                                              ("stroke-opacity", opacity(bold
                                                  ? GridMetrics.boldMinorGridOpacity
                                                  : GridMetrics.minorGridOpacity)),
                                              ("stroke-width", bold ? "1" : "0.7")]))
                parts.append(element("path", [("d", gridLines(plan: plan, major: true)),
                                              ("fill", "none"),
                                              ("stroke", gridColor),
                                              ("stroke-opacity", opacity(bold
                                                  ? GridMetrics.boldMajorGridOpacity
                                                  : GridMetrics.majorGridOpacity)),
                                              ("stroke-width", bold ? "1.4" : "0.8")]))
            case .triangular:
                parts.append(element("path", [("d", triangularGridPath(plan: plan)),
                                              ("fill", "none"),
                                              ("stroke", gridColor),
                                              ("stroke-opacity", opacity(bold
                                                  ? GridMetrics.boldMinorGridOpacity
                                                  : GridMetrics.minorGridOpacity)),
                                              ("stroke-width", bold ? "1" : "0.7")]))
            case .polar:
                parts.append(element("path", [("d", polarGridPath(plan: plan)),
                                              ("fill", "none"),
                                              ("stroke", gridColor),
                                              ("stroke-opacity", opacity(bold
                                                  ? GridMetrics.boldMinorGridOpacity
                                                  : GridMetrics.minorGridOpacity)),
                                              ("stroke-width", bold ? "1" : "0.7")]))
            case .isometric:
                parts.append(element("path", [("d", isometricGridPath(plan: plan)),
                                              ("fill", "none"),
                                              ("stroke", gridColor),
                                              ("stroke-opacity", opacity(bold
                                                  ? GridMetrics.boldMinorGridOpacity
                                                  : GridMetrics.minorGridOpacity)),
                                              ("stroke-width", bold ? "1" : "0.7")]))
            }
        }

        // Axes through the origin, clipped to the page, plus numeric labels.
        if settings.axes {
            let origin = screen(.zero)
            var d = ""
            if origin.y >= 0 && origin.y <= height {
                d += "M 0 \(num(origin.y)) L \(num(width)) \(num(origin.y)) "
            }
            if origin.x >= 0 && origin.x <= width {
                d += "M \(num(origin.x)) 0 L \(num(origin.x)) \(num(height)) "
            }
            if !d.isEmpty {
                parts.append(element("path", [("d", d), ("fill", "none"),
                                              ("stroke", hex(RGBA.ink)),
                                              ("stroke-opacity", opacity(GridMetrics.axisGridOpacity)),
                                              ("stroke-width", "1")]))
            }
            if settings.axesLabels,
               settings.gridType == .orthogonal || settings.gridType == .orthogonalDense {
                parts.append(contentsOf: axisLabelParts(plan: plan, origin: origin))
            }
        }
        return parts
    }

    /// Builds the path for a triangular grid.
    /// Rows sit `plan.y`'s minor step apart; two sloped families at ±√3
    /// complete the triangles, offset by twice the row height.
    private func triangularGridPath(plan: GridMetrics.Plan) -> String {
        let rect = visibleRect
        let side = plan.x.spacing.minor
        let height = max(plan.y.spacing.minor, side * sqrt(3) / 2 * 0.5)
        guard height > 0, height.isFinite else {
            return ""
        }
        var d = ""
        // Horizontal rows across the visible rectangle.
        let firstRow = Int(floor(rect.minY / height)) - 1
        let lastRow = Int(ceil(rect.maxY / height)) + 1
        guard firstRow <= lastRow else {
            return ""
        }
        for row in firstRow...lastRow {
            let y = Double(row) * height
            let a = screen(Vec2(rect.minX, y))
            let b = screen(Vec2(rect.maxX, y))
            d += "M \(num(a.x)) \(num(a.y)) L \(num(b.x)) \(num(b.y)) "
        }

        // The two sloped families complete the triangles.
        let slope = sqrt(3.0)
        let corners = [
            Vec2(rect.minX, rect.minY),
            Vec2(rect.minX, rect.maxY),
            Vec2(rect.maxX, rect.minY),
            Vec2(rect.maxX, rect.maxY)
        ]
        for family in [slope, -slope] {
            let offsets = corners.map { $0.y - family * $0.x }
            guard let minOffset = offsets.min(), let maxOffset = offsets.max() else {
                continue
            }
            let rootStep = 2 * height
            let first = Int(floor(minOffset / rootStep)) - 1
            let last = Int(ceil(maxOffset / rootStep)) + 1
            guard first <= last else {
                continue
            }
            for index in first...last {
                let offset = Double(index) * rootStep
                let a = screen(Vec2(rect.minX, family * rect.minX + offset))
                let b = screen(Vec2(rect.maxX, family * rect.maxX + offset))
                d += "M \(num(a.x)) \(num(a.y)) L \(num(b.x)) \(num(b.y)) "
            }
        }
        return d
    }

    /// Builds the path for an isometric grid.
    /// Columns sit `plan.x`'s minor step × √3/2 apart on x; two sloped families
    /// at ±1/√3 cross them, so the result reads as 30° isometric paper.
    private func isometricGridPath(plan: GridMetrics.Plan) -> String {
        let rect = visibleRect
        let columnSpacing = plan.x.spacing.minor * sqrt(3) / 2
        let offsetStep = plan.y.spacing.minor
        guard columnSpacing > 0, offsetStep > 0,
              columnSpacing.isFinite, offsetStep.isFinite else {
            return ""
        }
        var d = ""
        // Vertical columns across the visible rectangle.
        let firstColumn = Int(floor(rect.minX / columnSpacing)) - 1
        let lastColumn = Int(ceil(rect.maxX / columnSpacing)) + 1
        guard firstColumn <= lastColumn else {
            return ""
        }
        for column in firstColumn...lastColumn {
            let x = Double(column) * columnSpacing
            let a = screen(Vec2(x, rect.minY))
            let b = screen(Vec2(x, rect.maxY))
            d += "M \(num(a.x)) \(num(a.y)) L \(num(b.x)) \(num(b.y)) "
        }

        // The two gentle families cross the columns at 30°.
        let slope = 1 / sqrt(3.0)
        let corners = [
            Vec2(rect.minX, rect.minY),
            Vec2(rect.minX, rect.maxY),
            Vec2(rect.maxX, rect.minY),
            Vec2(rect.maxX, rect.maxY)
        ]
        for family in [slope, -slope] {
            let offsets = corners.map { $0.y - family * $0.x }
            guard let minOffset = offsets.min(), let maxOffset = offsets.max() else {
                continue
            }
            let first = Int(floor(minOffset / offsetStep)) - 1
            let last = Int(ceil(maxOffset / offsetStep)) + 1
            guard first <= last else {
                continue
            }
            for index in first...last {
                let offset = Double(index) * offsetStep
                let a = screen(Vec2(rect.minX, family * rect.minX + offset))
                let b = screen(Vec2(rect.maxX, family * rect.maxX + offset))
                d += "M \(num(a.x)) \(num(a.y)) L \(num(b.x)) \(num(b.y)) "
            }
        }
        return d
    }

    /// Builds the path for a polar grid of rings and spokes around the origin.
    /// Rings step out by the minor spacing and are built only from the nearest
    /// and farthest visible radius; 24 spokes at π/12 intervals run past the
    /// farthest visible corner.
    private func polarGridPath(plan: GridMetrics.Plan) -> String {
        let rect = visibleRect
        let center = screen(.zero)
        let step = plan.x.spacing.minor
        guard step > 0, step.isFinite else {
            return ""
        }
        let corners = [
            Vec2(rect.minX, rect.minY),
            Vec2(rect.minX, rect.maxY),
            Vec2(rect.maxX, rect.minY),
            Vec2(rect.maxX, rect.maxY)
        ]
        let maxRadius = corners.map(\.length).max() ?? 0
        let minRadius = corners.map(\.length).min() ?? 0
        guard maxRadius > 0, maxRadius.isFinite else {
            return ""
        }
        let firstRing = max(0, Int(floor(minRadius / step)))
        let lastRing = max(firstRing, Int(ceil(maxRadius / step)))
        var d = ""
        // Concentric rings, each drawn as two half-circle arcs.
        for ring in firstRing...lastRing {
            let radius = Double(ring) * step
            let rx = radius * settings.scale
            let ry = radius * settings.scale
            d += "M \(num(center.x - rx)) \(num(center.y)) "
            d += "A \(num(rx)) \(num(ry)) 0 1 0 \(num(center.x + rx)) \(num(center.y)) "
            d += "A \(num(rx)) \(num(ry)) 0 1 0 \(num(center.x - rx)) \(num(center.y)) "
        }
        // Spokes out past the farthest corner.
        let spokeLength = maxRadius * settings.scale + 24
        for index in 0..<24 {
            let angle = Double(index) * .pi / 12
            d += "M \(num(center.x)) \(num(center.y)) L "
            d += "\(num(center.x + cos(angle) * spokeLength)) \(num(center.y - sin(angle) * spokeLength)) "
        }
        return d
    }

    /// Builds vertical and horizontal grid lines at the integer indices the
    /// visible plan names, so a huge pan never materialises a huge line count.
    private func gridLines(plan: GridMetrics.Plan, major: Bool) -> String {
        let xStep = major ? plan.x.spacing.major : plan.x.spacing.minor
        let yStep = major ? plan.y.spacing.major : plan.y.spacing.minor
        let xRange = major ? plan.x.majorRange : plan.x.minorRange
        let yRange = major ? plan.y.majorRange : plan.y.minorRange
        let subdivisions = plan.x.spacing.subdivisions
        let ySubdivisions = plan.y.spacing.subdivisions
        var d = ""
        for index in xRange where major || index % subdivisions != 0 {
            let sx = screen(Vec2(Double(index) * xStep, 0)).x
            d += "M \(num(sx)) 0 L \(num(sx)) \(num(height)) "
        }
        for index in yRange where major || index % ySubdivisions != 0 {
            let sy = screen(Vec2(0, Double(index) * yStep)).y
            d += "M 0 \(num(sy)) L \(num(width)) \(num(sy)) "
        }
        return d
    }

    /// Emits numeric labels along both axes, plus an origin "0".
    /// Labels appear on major lines only, skip the origin, and pin to the
    /// nearest page edge when the axis itself is off-page.
    private func axisLabelParts(plan: GridMetrics.Plan, origin: (x: Double, y: Double)) -> [String] {
        let unit = max(settings.lengthUnit.perUnit, 1e-9)
        let attributes: [(String, String)] = [
            ("font-family", settings.axesLabelStyle.serif
                ? "Georgia, 'Times New Roman', serif"
                : svgFontFamily),
            ("font-size", "10"),
            ("font-weight", settings.axesLabelStyle.bold ? "700" : "400"),
            ("fill", hex(RGBA.secondaryInk)),
            ("fill-opacity", "0.8")
        ]
        var parts: [String] = []

        // X labels below the horizontal axis, or pinned to top/bottom.
        let xTop: Double
        if origin.y >= 0 && origin.y <= height {
            xTop = min(max(origin.y + 13, 12), height - 10)
        } else if origin.y < 0 {
            xTop = 12
        } else {
            xTop = height - 22
        }
        for index in plan.x.majorRange where index != 0 {
            let value = Double(index) * plan.x.spacing.major
            let p = screen(Vec2(value, 0))
            guard p.x >= 6, p.x <= width - 6 else {
                continue
            }
            parts.append(element("text", [("x", num(p.x)), ("y", num(xTop + 10)),
                                          ("text-anchor", "middle")] + attributes,
                                 text: GridMetrics.formatLabel(worldValue: value,
                                                               worldUnitsPerDisplayUnit: unit)))
        }

        // Y labels left of the vertical axis, or pinned to left/right.
        let yRight: Double
        if origin.x >= 0 && origin.x <= width {
            yRight = min(max(origin.x - 8, 10), width - 10)
        } else if origin.x < 0 {
            yRight = 24
        } else {
            yRight = width - 10
        }
        for index in plan.y.majorRange where index != 0 {
            let value = Double(index) * plan.y.spacing.major
            let p = screen(Vec2(0, value))
            guard p.y >= 8, p.y <= height - 8 else {
                continue
            }
            parts.append(element("text", [("x", num(yRight)), ("y", num(p.y + 3.5)),
                                          ("text-anchor", "end")] + attributes,
                                 text: GridMetrics.formatLabel(worldValue: value,
                                                               worldUnitsPerDisplayUnit: unit)))
        }

        // A "0" at the origin when it sits clear of the page edges.
        let clamp = 8.0
        if origin.x > clamp && origin.x < width - clamp
            && origin.y > clamp && origin.y < height - clamp {
            parts.append(element("text", [("x", num(origin.x - 7)), ("y", num(origin.y + 17)),
                                          ("text-anchor", "end")] + attributes, text: "0"))
        }
        return parts
    }

    /// Emits the scale bar and its label in the lower-left corner.
    /// Doubles or halves one length unit's on-page length until it falls between
    /// `SVGMetrics.scaleBarMinimum` and `scaleBarMaximum`, then labels that value.
    func scaleBarElement() -> String? {
        let unit = settings.lengthUnit
        let oneUnit = settings.scale * unit.perUnit
        guard oneUnit > 0, oneUnit.isFinite else {
            return nil
        }
        var length = oneUnit
        while length < SVGMetrics.scaleBarMinimum {
            length *= 2
        }
        while length > SVGMetrics.scaleBarMaximum {
            length /= 2
        }
        let x = 18.0
        let y = height - 20
        let d = "M \(num(x)) \(num(y)) L \(num(x + length)) \(num(y)) "
            + "M \(num(x)) \(num(y - 3)) L \(num(x)) \(num(y + 3)) "
            + "M \(num(x + length)) \(num(y - 3)) L \(num(x + length)) \(num(y + 3))"
        let value = length / settings.scale / unit.perUnit
        let label = element("text", [("x", num(x)), ("y", num(y - 8.5)),
                                     ("font-family", svgFontFamily),
                                     ("font-size", "9.5"),
                                     ("font-weight", "500"),
                                     ("fill", hex(RGBA.secondaryInk)),
                                     ("fill-opacity", "0.65")],
                            text: "\(GridMetrics.cleanNumber(value)) \(unit.short)")
        return element("path", [("d", d), ("fill", "none"),
                                ("stroke", hex(RGBA.secondaryInk)),
                                ("stroke-opacity", "0.5"),
                                ("stroke-width", "1")]) + "\n" + label
    }
}
