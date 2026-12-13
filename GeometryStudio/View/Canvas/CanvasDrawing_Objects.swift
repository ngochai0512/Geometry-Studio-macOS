// Object drawing: fills, strokes, points, angles, texts and vectors.

import SwiftUI
import AppKit

extension SketchCanvas {

    /// Fills a closed shape with the object's colour: polygons at
    /// `fillOpacity * alphaScale` and circles at 70% of that, so a disc reads
    /// lighter than a flat polygon. `alphaScale` quietens the Metal fallback.
    func drawFill(_ path: EvalPath, style: ObjectStyle, alphaScale: Double = 1,
                          context: inout GraphicsContext, size: CGSize) {
        switch path {
        // A polygon fill follows its outline and closes the loop.
        case .polygon(let points):
            guard points.count >= 3 else {
                return
            }
            var fill = Path()
            fill.move(to: model.screenPoint(points[0], size: size))
            for point in points.dropFirst() {
                fill.addLine(to: model.screenPoint(point, size: size))
            }
            fill.closeSubpath()
            context.fill(fill, with: .color(palette.resolve(style.color).color.opacity(style.fillOpacity * alphaScale)))
        // A circle fill is a screen-space ellipse at the zoomed radius.
        case .circle(let center, let radius):
            let point = model.screenPoint(center, size: size)
            let scaledRadius = radius * model.settings.scale
            let box = CGRect(
                x: point.x - scaledRadius,
                y: point.y - scaledRadius,
                width: scaledRadius * 2,
                height: scaledRadius * 2
            )
            context.fill(Path(ellipseIn: box),
                         with: .color(palette.resolve(style.color).color.opacity(style.fillOpacity * alphaScale * 0.7)))
        default:
            break
        }
    }

    /// Draws each animated object's sampled history as a thin line, flat at
    /// `SketchMetrics.traceOpacity` or fading toward its head, skipping owners
    /// that are hidden or hold a single sample.
    func drawTraces(context: inout GraphicsContext, size: CGSize) {
        for (id, points) in model.tracePaths where points.count > 1 {
            guard let object = model.objectByID(id), object.visible else {
                continue
            }
            let color = palette.resolve(object.style.color).color
            let style = StrokeStyle(lineWidth: SketchMetrics.traceLineWidth,
                                    lineCap: .round,
                                    lineJoin: .round)
            // A short trace or fading off keeps the even, single-stroke look.
            if !model.settings.traceFade || points.count < 4 {
                var path = Path()
                path.move(to: model.screenPoint(points[0], size: size))
                for point in points.dropFirst() {
                    path.addLine(to: model.screenPoint(point, size: size))
                }
                context.stroke(path,
                               with: .color(color.opacity(SketchMetrics.traceOpacity)),
                               style: style)
                continue
            }
            // Chunk the trail so opacity can rise toward the head without one
            // stroke per sample; chunks share their boundary points.
            let chunks = min(SketchMetrics.traceFadeChunks, points.count - 1)
            for chunk in 0..<chunks {
                let first = chunk * (points.count - 1) / chunks
                let last = (chunk + 1) * (points.count - 1) / chunks
                guard last > first else {
                    continue
                }
                var path = Path()
                path.move(to: model.screenPoint(points[first], size: size))
                for index in (first + 1)...last {
                    path.addLine(to: model.screenPoint(points[index], size: size))
                }
                let progress = Double(last) / Double(points.count - 1)
                let opacity = SketchMetrics.traceTailOpacity
                    + (SketchMetrics.traceHeadOpacity - SketchMetrics.traceTailOpacity) * progress
                context.stroke(path, with: .color(color.opacity(opacity)), style: style)
            }
        }
    }

    /// Strokes one evaluated path in its style, with optional selection or glow.
    /// Both switch to the accent colour; glow adds 5 points at 0.22 opacity and
    /// selection adds 1.2. Rays and lines clip to `rect`, dashes follow
    /// `DashStyle.pattern`, and arcs flatten to at most 512 chords.
    func stroke(path: EvalPath, style: ObjectStyle, selected: Bool, glow: Bool,
                        context: inout GraphicsContext, size: CGSize, rect: WorldRect) {
        // Resolve colour, width and dash from the style and selection.
        let color = glow ? accent : (selected ? accent : palette.resolve(style.color).color)
        let width = glow ? style.lineWidth + 5 : (selected ? style.lineWidth + 1.2 : style.lineWidth)
        let dash = style.dash.pattern
        let strokeStyle = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash)

        switch path {
        case .segment(let a, let b):
            var p = Path()
            p.move(to: model.screenPoint(a, size: size))
            p.addLine(to: model.screenPoint(b, size: size))
            context.stroke(p, with: .color(color.opacity(glow ? 0.22 : 1)), style: strokeStyle)
            if !glow, style.tickCount > 0 {
                drawTickMarks(a, b, count: style.tickCount, color: color,
                              context: &context, size: size)
            }

        case .ray(let a, let b):
            let d = (b - a).normalized()
            let end = a + d * max(rect.width, rect.height) * 3
            if let (ca, cb) = clipLine(a, end, to: rect) {
                var p = Path()
                p.move(to: model.screenPoint(ca, size: size))
                p.addLine(to: model.screenPoint(cb, size: size))
                context.stroke(p, with: .color(color.opacity(glow ? 0.22 : 1)), style: strokeStyle)
            }

        case .line(let a, let b):
            let d = (b - a).normalized()
            let far = max(rect.width, rect.height) * 4
            if let (ca, cb) = clipLine(a - d * far, b + d * far, to: rect) {
                var p = Path()
                p.move(to: model.screenPoint(ca, size: size))
                p.addLine(to: model.screenPoint(cb, size: size))
                context.stroke(p, with: .color(color.opacity(glow ? 0.22 : 1)), style: strokeStyle)
            }

        case .circle(let c, let r):
            let center = model.screenPoint(c, size: size)
            let rr = r * model.settings.scale
            guard rr.isFinite, rr < 200_000 else {
                return
            }
            let box = CGRect(x: center.x - rr, y: center.y - rr, width: rr * 2, height: rr * 2)
            context.stroke(Path(ellipseIn: box),
                           with: .color(color.opacity(glow ? 0.22 : 1)), style: strokeStyle)

        case .arc(let c, let r, let start, let sweep):
            guard r.isFinite, r > 0 else {
                return
            }
            let steps = min(512, max(8, Int(abs(sweep) / (2 * Double.pi) * 180)))
            var p = Path()
            for i in 0...steps {
                let t = Double(i) / Double(steps)
                let angle = start + sweep * t
                let world = c + Vec2(cos(angle), sin(angle)) * r
                let point = model.screenPoint(world, size: size)
                if i == 0 {
                    p.move(to: point)
                } else {
                    p.addLine(to: point)
                }
            }
            context.stroke(p, with: .color(color.opacity(glow ? 0.22 : 1)), style: strokeStyle)

        case .polygon(let pts):
            guard pts.count >= 2 else {
                return
            }
            var p = Path()
            p.move(to: model.screenPoint(pts[0], size: size))
            for pt in pts.dropFirst() {
                p.addLine(to: model.screenPoint(pt, size: size))
            }
            p.closeSubpath()
            context.stroke(p, with: .color(color.opacity(glow ? 0.22 : 1)), style: strokeStyle)

        case .polyline(let pts):
            guard pts.count > 1 else {
                break
            }
            var p = Path()
            p.move(to: model.screenPoint(pts[0], size: size))
            for pt in pts.dropFirst() {
                p.addLine(to: model.screenPoint(pt, size: size))
            }
            context.stroke(p, with: .color(color.opacity(glow ? 0.18 : 1)), style: strokeStyle)

        case .functionPlot(let expression):
            // Plots are sampled curves, so they have their own routine.
            drawFunction(expression: expression, style: style, selected: selected, glow: glow,
                         context: &context, size: size, rect: rect)
        }
    }

    /// Plots `y = f(x)` across the visible rectangle in 2-point steps. A non-finite
    /// or huge sample (beyond ±1e7), or one outside two screen heights above the
    /// canvas to three below, breaks the run so asymptotes stay open. Glow draws
    /// 4 points wider at 0.2 opacity.
    func drawFunction(expression: String, style: ObjectStyle, selected: Bool, glow: Bool,
                              context: inout GraphicsContext, size: CGSize, rect: WorldRect) {
        var parser = Expression(expression)
        parser?.usePlotUnits()
        guard var p = parser else {
            return
        }
        let stepPx = 2.0
        let dx = stepPx / model.settings.scale
        var x = rect.minX
        var current: Path?
        var path = Path()
        var began = false
        // Walk the visible x range in two-point steps.
        while x <= rect.maxX {
            if let y = p.evaluate(x: x), y.isFinite, abs(y) < 1e7 {
                let pt = model.screenPoint(Vec2(x, y), size: size)
                if pt.y > -size.height * 2 && pt.y < size.height * 3 {
                    if !began {
                        path.move(to: pt)
                        began = true
                    } else {
                        path.addLine(to: pt)
                    }
                } else {
                    began = false
                }
            } else {
                began = false
            }
            x += dx
        }
        current = path
        guard let final = current else {
            return
        }
        let color = glow ? accent : (selected ? accent : palette.resolve(style.color).color)
        // Stroke the accumulated curve, widened by 4 points for a glow pass.
        // The dash runs through the wire's pattern, so a dashed plot reads the
        // same here as it does in the Metal layer and on export.
        context.stroke(final, with: .color(color.opacity(glow ? 0.2 : 1)),
                       style: StrokeStyle(lineWidth: glow ? style.lineWidth + 4 : style.lineWidth,
                                          lineCap: .round, lineJoin: .round,
                                          dash: style.dash.pattern))
    }

    /// Draws an arrow head for every visible vector or directed measure:
    /// `SketchMetrics.arrowHeadLength(for:)` long and `SketchMetrics.arrowHalfAngle`
    /// either side of the shaft, skipped on arrows shorter than one point.
    func drawVectors(context: inout GraphicsContext, size: CGSize,
                             evaluator: inout GeometryEval) {
        for object in model.objects where object.visible {
            guard let arrow = evaluator.evaluate(object.id).arrow else {
                continue
            }
            let from = model.screenPoint(arrow.from, size: size)
            let to = model.screenPoint(arrow.to, size: size)
            let angle = atan2(Double(to.y - from.y), Double(to.x - from.x))
            let length = hypot(Double(to.x - from.x), Double(to.y - from.y))
            guard length > 1 else {
                continue
            }
            let head = SketchMetrics.arrowHeadLength(for: length)
            let spread = SketchMetrics.arrowHalfAngle
            var path = Path()
            path.move(to: to)
            path.addLine(to: CGPoint(x: to.x - CGFloat(cos(angle - spread) * head),
                                     y: to.y - CGFloat(sin(angle - spread) * head)))
            path.addLine(to: CGPoint(x: to.x - CGFloat(cos(angle + spread) * head),
                                     y: to.y - CGFloat(sin(angle + spread) * head)))
            path.closeSubpath()
            context.fill(path, with: .color(palette.resolve(object.style.color).color))
        }
    }

    /// Draws a 128 by 38 point value card for each visible parameter, centred on
    /// its position, showing the label (or "x") and the value at the sketch
    /// precision, capped at six decimals. A selected card takes an accent border.
    func drawParameters(context: inout GraphicsContext, size: CGSize,
                        ordered: [SketchObject]) {
        let precision = max(0, min(model.settings.precision, 6))
        for object in ordered
        where object.visible && object.showLabel {
            guard case .parameter(let value, _, _) = object.kind else {
                continue
            }
            let position = model.screenPoint(object.position ?? .zero, size: size)
            let name = object.label.isEmpty ? "x" : object.label
            let valueText = String(format: "%.\(precision)f", value)
            let text = mathLabelText("\(name) = \(valueText)",
                                     base: .system(.callout, design: .rounded, weight: .semibold),
                                     script: .system(.caption2, design: .rounded, weight: .semibold))
                .foregroundStyle(palette.resolve(object.style.color).color)
            let width: CGFloat = 128
            let height: CGFloat = 38
            let rect = CGRect(x: position.x - width / 2, y: position.y - height / 2,
                              width: width, height: height)
            context.fill(Path(roundedRect: rect, cornerRadius: 7),
                         with: .color(palette.card.color))
            context.stroke(Path(roundedRect: rect, cornerRadius: 7),
                           with: .color(model.isSelected(object.id) ? accent : palette.cardBorder.color),
                           lineWidth: model.isSelected(object.id) ? 1.5 : 0.8)
            context.draw(text, at: CGPoint(x: rect.minX + 9, y: rect.minY + 7), anchor: .topLeading)
        }
    }

    /// Draws up to three perpendicular ticks along a segment, evenly spaced, each
    /// arm 3–5 points so a mark spans 6–10 points.
    func drawTickMarks(_ a: Vec2, _ b: Vec2, count: Int, color: Color,
                               context: inout GraphicsContext, size: CGSize) {
        let start = model.screenPoint(a, size: size)
        let end = model.screenPoint(b, size: size)
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 1 else {
            return
        }
        let ux = dx / length
        let uy = dy / length
        let half = min(5, max(3, length / 12))
        var ticks = Path()
        for index in 0..<max(0, min(count, 3)) {
            let t = Double(index + 1) / Double(count + 1)
            let center = CGPoint(x: start.x + dx * t, y: start.y + dy * t)
            ticks.move(to: CGPoint(x: center.x - uy * half, y: center.y + ux * half))
            ticks.addLine(to: CGPoint(x: center.x + uy * half, y: center.y - ux * half))
        }
        context.stroke(ticks, with: .color(color), lineWidth: 1.2)
    }

    /// Draws the marker each visible angle asks for, sweeping from the first arm to
    /// the second by the signed turn wrapped to ±π. A right angle is a square of
    /// side 0.22 world units; arcs sit at radius 0.62, plus 0.74 for `.doubleArc`.
    func drawAngles(context: inout GraphicsContext, size: CGSize,
                    evaluator: inout GeometryEval, ordered: [SketchObject]) {
        for object in ordered where object.visible {
            let result = evaluator.evaluate(object.id)
            guard let (a, v, c) = result.anglePoints else {
                continue
            }
            let start = atan2(a.y - v.y, a.x - v.x)
            var delta = atan2(c.y - v.y, c.x - v.x) - start
            // Normalise the sweep to the short way round the vertex.
            while delta > .pi {
                delta -= .pi * 2
            }
            while delta < -.pi {
                delta += .pi * 2
            }
            let selected = model.isSelected(object.id)
            let color = selected ? accent : palette.resolve(object.style.color).color
            // The two legs join the three defining points in their stored order:
            // first point → vertex → second point.
            var legs = Path()
            legs.move(to: model.screenPoint(a, size: size))
            legs.addLine(to: model.screenPoint(v, size: size))
            legs.addLine(to: model.screenPoint(c, size: size))
            context.stroke(legs, with: .color(color.opacity(0.9)),
                           style: StrokeStyle(lineWidth: selected ? 2 : 1.3,
                                              lineCap: .round))
            // Draw the marker the style asks for.
            switch object.style.angleMarker {
            case .none:
                continue

            case .rightAngle:
                let markerSize = 0.22
                let first = v + Vec2(cos(start), sin(start)) * markerSize
                let second = v + Vec2(cos(start + delta), sin(start + delta)) * markerSize
                let corner = first + second - v
                var square = Path()
                square.move(to: model.screenPoint(v, size: size))
                square.addLine(to: model.screenPoint(first, size: size))
                square.addLine(to: model.screenPoint(corner, size: size))
                square.addLine(to: model.screenPoint(second, size: size))
                square.closeSubpath()
                context.stroke(square, with: .color(color.opacity(0.9)),
                               style: StrokeStyle(lineWidth: selected ? 2 : 1.3, lineCap: .round))

            case .arc, .doubleArc:
                let radii: [Double] = object.style.angleMarker == .doubleArc ? [0.62, 0.74] : [0.62]
                for radius in radii {
                    var arc = Path()
                    for i in 0...30 {
                        let t = Double(i) / 30.0
                        let angle = start + delta * t
                        let point = v + Vec2(cos(angle), sin(angle)) * radius
                        let screen = model.screenPoint(point, size: size)
                        if i == 0 {
                            arc.move(to: screen)
                        } else {
                            arc.addLine(to: screen)
                        }
                    }
                    context.stroke(arc, with: .color(color.opacity(0.9)),
                                   style: StrokeStyle(lineWidth: selected ? 2 : 1.3, lineCap: .round))
                }
            }
        }
    }

    /// Draws every visible point with its style shape, a small halo and its label.
    /// Selection rings it at 4.5 points and hover at 3; the label sits at the
    /// object's offset, in the accent colour while selected.
    func drawPoints(context: inout GraphicsContext, size: CGSize,
                    evaluator: inout GeometryEval, ordered: [SketchObject]) {
        for object in ordered where object.visible {
            guard let p = evaluator.evaluate(object.id).point else {
                continue
            }
            let s = model.screenPoint(p, size: size)
            let selected = model.isSelected(object.id)
            let r = object.style.pointSize
            let color = selected ? accent : palette.resolve(object.style.color).color

            // Ring the point when it is selected or hovered.
            if selected {
                let ring = CGRect(x: s.x - r - 4.5, y: s.y - r - 4.5,
                                  width: (r + 4.5) * 2, height: (r + 4.5) * 2)
                context.fill(Path(ellipseIn: ring), with: .color(accent.opacity(0.18)))
                context.stroke(Path(ellipseIn: ring), with: .color(accent.opacity(0.85)), lineWidth: 1.2)
            } else if object.id == hoveredObjectID {
                let ring = CGRect(x: s.x - r - 3, y: s.y - r - 3,
                                  width: (r + 3) * 2, height: (r + 3) * 2)
                context.stroke(Path(ellipseIn: ring),
                               with: .color(accent.opacity(0.4)),
                               lineWidth: 1)
            }

            // A small white halo keeps points legible where many objects meet.
            let halo = CGRect(x: s.x - r - 1.5, y: s.y - r - 1.5,
                              width: (r + 1.5) * 2, height: (r + 1.5) * 2)
            context.fill(Path(ellipseIn: halo), with: .color(palette.halo.color))

            // Draw the marker in the shape the style asks for.
            switch object.style.pointShape {
            case .filled:
                let box = CGRect(x: s.x - r / 2, y: s.y - r / 2, width: r, height: r)
                context.fill(Path(ellipseIn: box), with: .color(color))
            case .hollow:
                let box = CGRect(x: s.x - r / 2, y: s.y - r / 2, width: r, height: r)
                context.fill(Path(ellipseIn: box), with: .color(palette.halo.color))
                context.stroke(Path(ellipseIn: box), with: .color(color), lineWidth: 1.5)
            case .square:
                let box = CGRect(x: s.x - r / 2, y: s.y - r / 2, width: r, height: r)
                context.fill(Path(roundedRect: box, cornerRadius: 0.8), with: .color(color))
            case .cross:
                var cross = Path()
                cross.move(to: CGPoint(x: s.x - r / 2, y: s.y - r / 2))
                cross.addLine(to: CGPoint(x: s.x + r / 2, y: s.y + r / 2))
                cross.move(to: CGPoint(x: s.x + r / 2, y: s.y - r / 2))
                cross.addLine(to: CGPoint(x: s.x - r / 2, y: s.y + r / 2))
                context.stroke(cross, with: .color(color), lineWidth: 1.5)
            case .diamond:
                var diamond = Path()
                diamond.move(to: CGPoint(x: s.x, y: s.y - r * 0.7))
                diamond.addLine(to: CGPoint(x: s.x + r * 0.7, y: s.y))
                diamond.addLine(to: CGPoint(x: s.x, y: s.y + r * 0.7))
                diamond.addLine(to: CGPoint(x: s.x - r * 0.7, y: s.y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(color))
            case .triangle:
                var triangle = Path()
                triangle.move(to: CGPoint(x: s.x, y: s.y - r * 0.75))
                triangle.addLine(to: CGPoint(x: s.x + r * 0.7, y: s.y + r * 0.55))
                triangle.addLine(to: CGPoint(x: s.x - r * 0.7, y: s.y + r * 0.55))
                triangle.closeSubpath()
                context.fill(triangle, with: .color(color))
            case .plus:
                let arm = r * 0.64
                let thickness = r * 0.28
                var plus = Path()
                plus.addRect(CGRect(x: s.x - thickness / 2, y: s.y - arm / 2,
                                    width: thickness, height: arm))
                plus.addRect(CGRect(x: s.x - arm / 2, y: s.y - thickness / 2,
                                    width: arm, height: thickness))
                context.fill(plus, with: .color(color))
            case .star:
                var star = Path()
                for index in 0..<10 {
                    let angle = -Double.pi / 2 + Double(index) * Double.pi / 5
                    let radius = index.isMultiple(of: 2) ? r * 0.68 : r * 0.29
                    let point = CGPoint(x: s.x + CGFloat(cos(angle)) * radius,
                                        y: s.y + CGFloat(sin(angle)) * radius)
                    if index == 0 {
                        star.move(to: point)
                    } else {
                        star.addLine(to: point)
                    }
                }
                star.closeSubpath()
                context.fill(star, with: .color(color))
            case .pentagon, .hexagon:
                let sides = object.style.pointShape == .pentagon ? 5 : 6
                var polygon = Path()
                for index in 0..<sides {
                    let angle = -Double.pi / 2 + Double(index) * 2 * Double.pi / Double(sides)
                    let point = CGPoint(x: s.x + CGFloat(cos(angle)) * r * 0.62,
                                        y: s.y + CGFloat(sin(angle)) * r * 0.62)
                    if index == 0 {
                        polygon.move(to: point)
                    } else {
                        polygon.addLine(to: point)
                    }
                }
                polygon.closeSubpath()
                context.fill(polygon, with: .color(color))
            }

            if object.showLabel && model.settings.showLabels && !object.label.isEmpty {
                let labelPoint = model.screenPoint(p + object.offset, size: size)
                // Selection is shown on the letter, not with a grip dot: a dot
                // at the point size reads as a second point once the label is
                // dragged away from its point.
                let text = mathLabelText(object.label,
                                         base: .system(.callout, design: .rounded, weight: .semibold),
                                         script: .system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(selected ? accent : palette.resolve(object.style.color).color.opacity(0.95))
                context.draw(text, at: CGPoint(x: labelPoint.x + 7, y: labelPoint.y - 7),
                             anchor: .bottomLeading)
            }
        }
    }

    /// Draws measure cards and captions, nudging a card down by its own height plus
    /// 4, at most 12 times, to step around the drawn point labels. Cards get a
    /// 6-point corner and an accent border when selected or hovered; captions draw
    /// italic on a borderless plate.
    func drawTexts(context: inout GraphicsContext, size: CGSize,
                   evaluator: inout GeometryEval, ordered: [SketchObject]) {
        var occupied = pointLabelRects(context: &context, size: size)
        for object in ordered where object.visible && object.showLabel {
            if case .parameter = object.kind {
                continue
            }
            let r = evaluator.evaluate(object.id)
            guard let text = r.text, let anchor = r.anchor else {
                continue
            }
            let selected = model.isSelected(object.id)
            let isCaption = {
                if case .caption = object.kind {
                    return true
                }
                return false
            }()

            // Resolve the font, colour and padding for this label kind.
            let isTable = {
                if case .table = object.kind {
                    return true
                }
                return false
            }()
            let style: Font.TextStyle = isCaption ? .body : .callout
            var font = Font.system(style, design: .rounded, weight: .medium)
            var scriptFont = Font.system(.caption2, design: .rounded, weight: .medium)
            if case .caption = object.kind {
                font = font.italic()
                scriptFont = scriptFont.italic()
            }
            // A table's columns are padded with spaces, so it needs a fixed
            // pitch to line up.
            if isTable {
                font = Font.system(.caption, design: .monospaced, weight: .regular)
                scriptFont = Font.system(.caption2, design: .monospaced, weight: .regular)
            }
            let fg = selected ? accent : (isCaption ? secondaryInk : palette.resolve(object.style.color).color)
            let resolved = context.resolve(
                mathLabelText(text, base: font, script: scriptFont)
                    .foregroundStyle(fg)
            )
            // Measure the label so the card can wrap it.
            let measured = resolved.measure(in: CGSize(width: 800, height: 200))
            let padX: CGFloat = isCaption ? 7 : 7
            let padY: CGFloat = isCaption ? 4 : 4
            let w = measured.width + padX * 2
            let h = measured.height + padY * 2
            let sp = model.screenPoint(anchor, size: size)
            var rect = CGRect(x: sp.x, y: sp.y - h, width: w, height: h)

            // Keep measure cards from covering each other. Twelve nudges is
            // enough for a dense sketch and keeps the loop bounded.
            var attempts = 0
            while attempts < 12, occupied.contains(where: {
                $0.insetBy(dx: -4, dy: -2).intersects(rect)
            }) {
                rect.origin.y += h + 4
                attempts += 1
            }
            occupied.append(rect)

            // Draw the card, or the lighter caption plate.
            if !isCaption {
                context.fill(Path(roundedRect: rect, cornerRadius: 6),
                             with: .color(palette.card.color))
                let border = selected ? accent.opacity(0.75)
                    : (object.id == hoveredObjectID ? accent.opacity(0.45)
                       : palette.cardBorder.color)
                context.stroke(Path(roundedRect: rect, cornerRadius: 6),
                               with: .color(border),
                               lineWidth: selected || object.id == hoveredObjectID ? 1.2 : 0.8)
            } else {
                context.fill(Path(roundedRect: rect.insetBy(dx: -2, dy: 0), cornerRadius: 5),
                             with: .color(palette.card.color.opacity(0.7)))
            }
            context.draw(resolved, at: CGPoint(x: rect.minX + padX, y: rect.minY + padY),
                         anchor: .topLeading)
            if selected {
                let grip = CGRect(x: rect.maxX - 6, y: rect.maxY - 6, width: 5, height: 5)
                context.fill(Path(ellipseIn: grip), with: .color(accent.opacity(0.8)))
            }
        }
    }

    /// Renders label markup with math scripts at the requested fonts.
    func mathLabelText(_ source: String, base: Font, script: Font) -> Text {
        Text.init(MathLabel.attributed(source,
                                  base: base,
                                  script: script,
                                  superscriptOffset: 5,
                                  subscriptOffset: -2))
    }

    /// The screen rects of the point labels already drawn, so measure cards can
    /// step around them instead of covering a letter.
    func pointLabelRects(context: inout GraphicsContext,
                                 size: CGSize) -> [CGRect] {
        guard model.settings.showLabels else {
            return []
        }
        var rects: [CGRect] = []
        var evaluator = model.evaluator()
        for object in model.objects where object.visible && object.showLabel {
            guard !object.label.isEmpty,
                  let p = evaluator.evaluate(object.id).point else {
                continue
            }
            let labelPoint = model.screenPoint(p + object.offset, size: size)
            let resolved = context.resolve(
                mathLabelText(object.label,
                              base: .system(.callout, design: .rounded, weight: .semibold),
                              script: .system(.caption2, design: .rounded, weight: .semibold))
            )
            let measured = resolved.measure(in: CGSize(width: 400, height: 80))
            rects.append(CGRect(x: labelPoint.x + 7 - 2,
                                y: labelPoint.y - 7 - measured.height - 2,
                                width: measured.width + 4,
                                height: measured.height + 4))
        }
        return rects
    }
}

/// An empty sketch holding one point of each marker shape, laid out in two rows.
@MainActor
private func pointsPreviewModel() -> SketchModel {
    let model = SketchModel()
    for (index, shape) in PointShape.allCases.enumerated() {
        let column = index % 5
        let row = index / 5
        let id = model.add(kind: .freePoint, label: "",
                           position: Vec2(Double(column) * 1.55 - 3.1,
                                          Double(row) * -1.8 + 0.9),
                           silent: true)
        if let position = model.index(of: id) {
            model.objects[position].style.pointShape = shape
        }
    }
    return model
}

/// A small sketch holding a caption, a length card and two labels.
@MainActor
private func labelsPreviewModel() -> SketchModel {
    let model = SketchModel()
    let a = model.add(kind: .freePoint, label: "A",
                      position: Vec2(-2.6, -1.2), silent: true)
    let b = model.add(kind: .freePoint, label: "B",
                      position: Vec2(2.2, -0.6), silent: true)
    let segment = model.add(kind: .segment(a: a, b: b), silent: true)
    model.add(kind: .measurement(.length, refs: [segment]), silent: true)
    model.add(kind: .caption("Labels, values and math: x^{2} + \\alpha"),
              position: Vec2(0, 1.4), silent: true)
    return model
}

/// Two vectors built from four points, so their shafts and arrowheads show.
@MainActor
private func vectorsPreviewModel() -> SketchModel {
    let model = SketchModel()
    let a = model.add(kind: .freePoint, label: "A",
                      position: Vec2(-3.2, -1.6), silent: true)
    let b = model.add(kind: .freePoint, label: "B",
                      position: Vec2(-0.4, 1.4), silent: true)
    let c = model.add(kind: .freePoint, label: "C",
                      position: Vec2(0.4, -1.4), silent: true)
    let d = model.add(kind: .freePoint, label: "D",
                      position: Vec2(3.2, 1.0), silent: true)
    model.add(kind: .vector(.fromPoints(from: a, to: b)), silent: true)
    model.add(kind: .vector(.fromPoints(from: c, to: d)), silent: true)
    return model
}

/// Three points defining one angle, so its legs and marker show on their own.
@MainActor
private func anglePreviewModel() -> SketchModel {
    let model = SketchModel()
    let a = model.add(kind: .freePoint, label: "A",
                      position: Vec2(-2.2, -1.0), silent: true)
    let vertex = model.add(kind: .freePoint, label: "B",
                           position: Vec2(0.2, -1.4), silent: true)
    let c = model.add(kind: .freePoint, label: "C",
                      position: Vec2(1.4, 1.0), silent: true)
    model.add(kind: .angle(a: a, vertex: vertex, c: c), silent: true)
    return model
}

/// A blank sketch holding one parameter card.
@MainActor
private func parameterPreviewModel() -> SketchModel {
    let model = SketchModel()
    model.add(kind: .parameter(value: 2.5, minimum: -5, maximum: 5),
              label: "t", position: .zero, silent: true)
    return model
}

/// A point with a traced orbit, so the trace path draws as its own layer.
@MainActor
private func tracePreviewModel() -> SketchModel {
    let model = SketchModel()
    let id = model.add(kind: .freePoint, label: "P", position: .zero, silent: true)
    model.tracePaths[id] = (0...90).map { step in
        let t = Double(step) / 90 * 4 * Double.pi
        return Vec2(cos(t) * 2.6, sin(t) * 1.6)
    }
    return model
}

#Preview("Objects") {
    let model = SketchModel.sample()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        var evaluator = model.evaluator()
        canvas.drawPaths(context: &context, size: size,
                         rect: model.visibleRect(size: size),
                         evaluator: &evaluator,
                         ordered: model.objectsInDrawOrder)
        canvas.drawAnnotations(context: &context, size: size,
                               evaluator: &evaluator,
                               ordered: model.objectsInDrawOrder)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 860, height: 620)
}

#Preview("Points") {
    let model = pointsPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        var evaluator = model.evaluator()
        canvas.drawPoints(context: &context, size: size, evaluator: &evaluator,
                          ordered: model.objectsInDrawOrder)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Labels") {
    let model = labelsPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        var evaluator = model.evaluator()
        canvas.drawTexts(context: &context, size: size, evaluator: &evaluator,
                         ordered: model.objectsInDrawOrder)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Vectors") {
    let model = vectorsPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        var evaluator = model.evaluator()
        canvas.drawPaths(context: &context, size: size,
                         rect: model.visibleRect(size: size),
                         evaluator: &evaluator,
                         ordered: model.objectsInDrawOrder)
        canvas.drawVectors(context: &context, size: size, evaluator: &evaluator)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Angle marker") {
    let model = anglePreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        var evaluator = model.evaluator()
        canvas.drawAngles(context: &context, size: size, evaluator: &evaluator,
                          ordered: model.objectsInDrawOrder)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Parameter card") {
    let model = parameterPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawParameters(context: &context, size: size,
                              ordered: model.objectsInDrawOrder)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Trace") {
    let model = tracePreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawTraces(context: &context, size: size)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}
