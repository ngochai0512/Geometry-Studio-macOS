// Canvas paths: fills, traces, strokes and function plots.

import SwiftUI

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
}

