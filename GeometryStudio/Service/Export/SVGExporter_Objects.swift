// SVG elements for objects, labels and measurements.

import AppKit
import Foundation

extension SVGExporter {
    // MARK: - Object elements

    /// Emits the filled shape for a path, or nil when the path cannot be filled.
    /// Polygons need three points; circles use `SVGMetrics.circleFillOpacity` on top
    /// of the style's own opacity. Everything else is fill-free.
    func fillElement(_ path: EvalPath, style: ObjectStyle) -> String? {
        switch path {
        case .polygon(let points):
            guard points.count >= 3 else {
                return nil
            }
            return element("polygon", [("points", pointList(points)),
                                       ("fill", hex(style.color)),
                                       ("fill-opacity", opacity(style.fillOpacity))])
        case .circle(let center, let radius):
            return worldCircleElement(center: center, radius: radius, attributes: [
                ("fill", hex(style.color)),
                ("fill-opacity", opacity(style.fillOpacity * SVGMetrics.circleFillOpacity))
            ])
        default:
            return nil
        }
    }

    /// Emits the stroked outline for a path, or nil when nothing should draw.
    /// Rays and lines extend 3× and 4× the page span past their points, then clip
    /// to the visible rect; other paths map to their matching SVG element.
    func strokeElement(_ path: EvalPath, style: ObjectStyle) -> String? {
        let stroke = strokeAttributes(style)
        switch path {
        case .segment(let a, let b):
            var parts = [lineElement(a, b, attributes: stroke)]
            if style.tickCount > 0 {
                let start = screen(a)
                let end = screen(b)
                let dx = end.x - start.x
                let dy = end.y - start.y
                let length = hypot(dx, dy)
                if length > 1 {
                    let ux = dx / length
                    let uy = dy / length
                    let half = min(5, max(3, length / 12))
                    var d = ""
                    // Draw up to three tick marks, evenly spaced along the run.
                    for index in 0..<max(0, min(style.tickCount, 3)) {
                        let t = Double(index + 1) / Double(style.tickCount + 1)
                        let cx = start.x + dx * t
                        let cy = start.y + dy * t
                        d += "M \(num(cx - uy * half)) \(num(cy + ux * half)) "
                        d += "L \(num(cx + uy * half)) \(num(cy - ux * half)) "
                    }
                    parts.append(element("path", [("d", d), ("fill", "none"),
                                                  ("stroke", hex(style.color)),
                                                  ("stroke-width", "1.2")]))
                }
            }
            return parts.joined(separator: "\n")
        case .ray(let a, let b):
            let direction = (b - a).normalized()
            let end = a + direction * max(visibleRect.width, visibleRect.height) * 3
            guard let (ca, cb) = clipLine(a, end, to: visibleRect) else {
                return nil
            }
            return lineElement(ca, cb, attributes: stroke)
        case .line(let a, let b):
            let direction = (b - a).normalized()
            let far = max(visibleRect.width, visibleRect.height) * 4
            guard let (ca, cb) = clipLine(a - direction * far, b + direction * far,
                                          to: visibleRect) else {
                return nil
            }
            return lineElement(ca, cb, attributes: stroke)
        case .circle(let center, let radius):
            return worldCircleElement(center: center, radius: radius,
                                      attributes: [("fill", "none")] + stroke)
        case .arc(let center, let radius, let start, let sweep):
            let r = radius * settings.scale
            guard r.isFinite, r > 0 else {
                return nil
            }
            let startPoint = screen(center + Vec2(cos(start), sin(start)) * radius)
            let endPoint = screen(center + Vec2(cos(start + sweep), sin(start + sweep)) * radius)
            let largeArc = abs(sweep) > .pi ? 1 : 0
            // Screen y is flipped, so a positive world sweep is SVG sweep 0.
            let sweepFlag = sweep >= 0 ? 0 : 1
            let d = "M \(num(startPoint.x)) \(num(startPoint.y)) "
                + "A \(num(r)) \(num(r)) 0 \(largeArc) \(sweepFlag) "
                + "\(num(endPoint.x)) \(num(endPoint.y))"
            return element("path", [("d", d), ("fill", "none")] + stroke)
        case .polygon(let points):
            guard points.count >= 2 else {
                return nil
            }
            return element("polygon", [("points", pointList(points)), ("fill", "none")] + stroke)
        case .polyline(let points):
            guard points.count > 1 else {
                return nil
            }
            return element("polyline", [("points", pointList(points)), ("fill", "none")] + stroke)
        case .functionPlot(let expression):
            guard let d = functionPath(expression) else {
                return nil
            }
            return element("path", [("d", d), ("fill", "none")] + stroke)
        }
    }

    /// Emits a `<line>` between two world points.
    /// Projects both ends with `screen` and appends the given attributes as-is.
    private func lineElement(_ a: Vec2, _ b: Vec2,
                             attributes: [(String, String)]) -> String {
        let p = screen(a)
        let q = screen(b)
        return element("line", [("x1", num(p.x)), ("y1", num(p.y)),
                                ("x2", num(q.x)), ("y2", num(q.y))] + attributes)
    }

    /// A scaled world circle, capped so a damaged document cannot emit an
    /// enormous radius into the SVG.
    private func worldCircleElement(center: Vec2, radius: Double,
                                    attributes: [(String, String)]) -> String? {
        let p = screen(center)
        let r = radius * settings.scale
        guard r.isFinite, r < SVGMetrics.maximumCircleRadius else {
            return nil
        }
        return element("circle", [("cx", num(p.x)), ("cy", num(p.y)), ("r", num(r))] + attributes)
    }

    /// Emits the angle marker for a measurement's three points.
    /// The sweep is normalised into −π…π; a right angle becomes a 0.22-unit square
    /// corner, while single and double arcs sample `SVGMetrics.angleSamples` steps
    /// at `SVGMetrics.angleRadius` and 0.12 more.
    func angleElement(_ object: SketchObject, result: EvalResult) -> String? {
        guard let (a, vertex, c) = result.anglePoints else {
            return nil
        }
        let start = atan2(a.y - vertex.y, a.x - vertex.x)
        var delta = atan2(c.y - vertex.y, c.x - vertex.x) - start
        while delta > .pi {
            delta -= .pi * 2
        }
        while delta < -.pi {
            delta += .pi * 2
        }
        let marker = object.style.angleMarker
        switch marker {
        case .none:
            return nil
        case .rightAngle:
            let markerSize = 0.22
            let first = vertex + Vec2(cos(start), sin(start)) * markerSize
            let second = vertex + Vec2(cos(start + delta), sin(start + delta)) * markerSize
            let corner = first + second - vertex
            return element("polyline", [("points", pointList([vertex, first, corner, second, vertex])),
                                        ("fill", "none"),
                                        ("stroke-opacity", "0.9")]
                           + strokeAttributes(object.style, width: SVGMetrics.angleLineWidth))
        case .arc, .doubleArc:
            let radii = marker == .doubleArc
                ? [SVGMetrics.angleRadius, SVGMetrics.angleRadius + 0.12]
                : [SVGMetrics.angleRadius]
            return radii.map { radius in
                var points: [Vec2] = []
                // Sample the arc from the first ray to the second.
                for i in 0...SVGMetrics.angleSamples {
                    let t = Double(i) / Double(SVGMetrics.angleSamples)
                    let angle = start + delta * t
                    points.append(vertex + Vec2(cos(angle), sin(angle)) * radius)
                }
                return element("polyline", [("points", pointList(points)), ("fill", "none"),
                                            ("stroke-opacity", "0.9")]
                               + strokeAttributes(object.style, width: SVGMetrics.angleLineWidth))
            }
            .joined(separator: "\n")
        }
    }

    /// Emits a point's halo, its shape and its label.
    /// The label sits 7 points right and 10 up when the object shows one, the canvas
    /// shows labels and the label is non-empty.
    func pointElements(_ object: SketchObject, at position: Vec2) -> [String] {
        let p = screen(position)
        let r = object.style.pointSize
        let color = hex(object.style.color)
        var parts: [String] = [pointHaloElement(at: p, radius: r)]
        parts.append(pointShapeElement(object.style.pointShape, at: p, radius: r, color: color))

        if object.showLabel && settings.showLabels && !object.label.isEmpty {
            parts.append(textElement(
                [("x", num(p.x + 7)), ("y", num(p.y - 10)),
                 ("font-family", svgFontFamily), ("font-size", "12.5"),
                 ("font-weight", "600"), ("fill", color),
                 ("fill-opacity", "0.95")],
                content: mathLabelContent(object.label)))
        }
        return parts
    }

    /// Label markup becomes SVG tspans, so scripts keep their position on the
    /// exported page. Overlines and arcs travel as combining characters.
    private func mathLabelContent(_ source: String) -> String {
        MathLabel.parse(source).map { run in
            let text = escape(run.text)
            switch run.script {
            case .normal:
                return text
            case .superscript:
                return "<tspan baseline-shift=\"super\" font-size=\"8\">\(text)</tspan>"
            case .sub:
                return "<tspan baseline-shift=\"sub\" font-size=\"8\">\(text)</tspan>"
            }
        }.joined()
    }

    /// Wraps pre-escaped content in a `<text>` element with the given attributes.
    /// Unlike `element`, the content is already markup, so it is not escaped again.
    private func textElement(_ attributes: [(String, String)], content: String) -> String {
        var out = "<text"
        for (key, value) in attributes {
            out += " \(key)=\"\(value)\""
        }
        return out + ">" + content + "</text>"
    }

    /// Emits the white disc behind a point so overlapping strokes stay legible.
    /// Pads the point radius by `SVGMetrics.pointHaloPadding` and draws it at
    /// 0.9 opacity.
    private func pointHaloElement(at p: (x: Double, y: Double), radius: Double) -> String {
        screenCircleElement(at: p, radius: radius + SVGMetrics.pointHaloPadding, attributes: [
            ("fill", "#ffffff"),
            ("fill-opacity", "0.9")
        ])
    }

    /// Emits the visible marker for a point shape at half the point radius.
    /// Filled and hollow shapes use circles, square a rounded rect, and cross,
    /// diamond and triangle are drawn as paths.
    private func pointShapeElement(_ shape: PointShape, at p: (x: Double, y: Double),
                                   radius: Double, color: String) -> String {
        switch shape {
        case .filled:
            return screenCircleElement(at: p, radius: radius / 2, attributes: [("fill", color)])
        case .hollow:
            return screenCircleElement(at: p, radius: radius / 2, attributes: [
                ("fill", "#ffffff"),
                ("stroke", color),
                ("stroke-width", "1.5")
            ])
        case .square:
            return element("rect", [("x", num(p.x - radius / 2)),
                                    ("y", num(p.y - radius / 2)),
                                    ("width", num(radius)),
                                    ("height", num(radius)),
                                    ("rx", "0.8"),
                                    ("fill", color)])
        case .cross:
            let half = radius / 2
            let d = "M \(num(p.x - half)) \(num(p.y - half)) "
                + "L \(num(p.x + half)) \(num(p.y + half)) "
                + "M \(num(p.x + half)) \(num(p.y - half)) "
                + "L \(num(p.x - half)) \(num(p.y + half))"
            return element("path", [("d", d), ("fill", "none"), ("stroke", color),
                                    ("stroke-width", "1.5"), ("stroke-linecap", "round")])
        case .diamond:
            let d = "M \(num(p.x)) \(num(p.y - radius * 0.7)) "
                + "L \(num(p.x + radius * 0.7)) \(num(p.y)) "
                + "L \(num(p.x)) \(num(p.y + radius * 0.7)) "
                + "L \(num(p.x - radius * 0.7)) \(num(p.y)) Z"
            return element("path", [("d", d), ("fill", color)])
        case .triangle:
            let d = "M \(num(p.x)) \(num(p.y - radius * 0.75)) "
                + "L \(num(p.x + radius * 0.7)) \(num(p.y + radius * 0.55)) "
                + "L \(num(p.x - radius * 0.7)) \(num(p.y + radius * 0.55)) Z"
            return element("path", [("d", d), ("fill", color)])
        case .plus:
            let arm = radius * 0.64
            let thickness = radius * 0.28
            let d = "M \(num(p.x - thickness / 2)) \(num(p.y - arm / 2)) "
                + "L \(num(p.x + thickness / 2)) \(num(p.y - arm / 2)) "
                + "L \(num(p.x + thickness / 2)) \(num(p.y + arm / 2)) "
                + "L \(num(p.x - thickness / 2)) \(num(p.y + arm / 2)) Z "
                + "M \(num(p.x - arm / 2)) \(num(p.y - thickness / 2)) "
                + "L \(num(p.x + arm / 2)) \(num(p.y - thickness / 2)) "
                + "L \(num(p.x + arm / 2)) \(num(p.y + thickness / 2)) "
                + "L \(num(p.x - arm / 2)) \(num(p.y + thickness / 2)) Z"
            return element("path", [("d", d), ("fill", color)])
        case .star:
            var d = ""
            for index in 0..<10 {
                let angle = -Double.pi / 2 + Double(index) * Double.pi / 5
                let length = index.isMultiple(of: 2) ? radius * 0.68 : radius * 0.29
                let point = (p.x + cos(angle) * length, p.y + sin(angle) * length)
                d += index == 0 ? "M \(num(point.0)) \(num(point.1)) "
                    : "L \(num(point.0)) \(num(point.1)) "
            }
            return element("path", [("d", d + "Z"), ("fill", color)])
        case .pentagon, .hexagon:
            let sides = shape == .pentagon ? 5 : 6
            var d = ""
            for index in 0..<sides {
                let angle = -Double.pi / 2 + Double(index) * 2 * Double.pi / Double(sides)
                let point = (p.x + cos(angle) * radius * 0.62,
                             p.y + sin(angle) * radius * 0.62)
                d += index == 0 ? "M \(num(point.0)) \(num(point.1)) "
                    : "L \(num(point.0)) \(num(point.1)) "
            }
            return element("path", [("d", d + "Z"), ("fill", color)])
        }
    }

    /// Emits a `<circle>` at an already-projected screen position.
    /// Used for point halos and markers, where no world conversion is needed.
    private func screenCircleElement(at p: (x: Double, y: Double), radius: Double,
                                     attributes: [(String, String)]) -> String {
        element("circle", [("cx", num(p.x)), ("cy", num(p.y)), ("r", num(radius))] + attributes)
    }

    /// Emits a text object or caption, with its measured background box.
    /// Captions are 13-point italic in a 0.55-opacity box; text objects are 12-point
    /// upright in a 0.92-opacity box with a hairline border. Padding is 7 by 4 points.
    func textElement(_ object: SketchObject, result: EvalResult) -> String? {
        guard let text = result.text, !text.isEmpty, let anchor = result.anchor else {
            return nil
        }
        let isCaption: Bool
        if case .caption = object.kind {
            isCaption = true
        } else {
            isCaption = false
        }

        let fontSize = isCaption ? 13.0 : 12.0
        let metrics = textMetrics(text, size: fontSize, italic: isCaption)
        let padX = 7.0
        let padY = 4.0
        let boxWidth = metrics.width + padX * 2
        let boxHeight = metrics.height + padY * 2
        let origin = screen(anchor)
        let minX = origin.x
        let minY = origin.y - boxHeight
        let background = textBackgroundElement(isCaption: isCaption, minX: minX, minY: minY,
                                               width: boxWidth, height: boxHeight)
        let attributes = textAttributes(isCaption: isCaption, object: object, minX: minX,
                                        minY: minY, padX: padX, padY: padY,
                                        fontSize: fontSize, metrics: metrics)
        return [background, element("text", attributes, text: text)].joined(separator: "\n")
    }

    /// Emits the rounded background behind a text object.
    /// Captions get a white box at 0.55 opacity without a border; text objects get
    /// 0.92 opacity and a 0.8-point ink border at 0.10 opacity.
    private func textBackgroundElement(isCaption: Bool, minX: Double, minY: Double,
                                       width: Double, height: Double) -> String {
        if isCaption {
            return element("rect", [("x", num(minX - 2)), ("y", num(minY)),
                                    ("width", num(width + 4)),
                                    ("height", num(height)),
                                    ("rx", "5"), ("fill", "#ffffff"),
                                    ("fill-opacity", "0.55")])
        }
        return element("rect", [("x", num(minX)), ("y", num(minY)),
                                ("width", num(width)),
                                ("height", num(height)),
                                ("rx", "6"), ("fill", "#ffffff"),
                                ("fill-opacity", "0.92"),
                                ("stroke", hex(RGBA.ink)),
                                ("stroke-opacity", "0.10"),
                                ("stroke-width", "0.8")])
    }

    /// Builds the `<text>` attributes for a text object.
    /// The baseline sits at the box top plus the padding and the font ascent;
    /// captions are italic in secondary ink, other text uses the object colour.
    private func textAttributes(isCaption: Bool, object: SketchObject, minX: Double,
                                minY: Double, padX: Double, padY: Double, fontSize: Double,
                                metrics: (width: Double, height: Double, ascent: Double))
        -> [(String, String)] {
        var attributes: [(String, String)] = [
            ("x", num(minX + padX)),
            ("y", num(minY + padY + metrics.ascent)),
            ("font-family", svgFontFamily),
            ("font-size", num(fontSize)),
            ("font-weight", "500"),
            ("fill", isCaption ? hex(RGBA.secondaryInk) : hex(object.style.color))
        ]
        if isCaption {
            attributes.append(("font-style", "italic"))
        }
        return attributes
    }

    // MARK: - Function plots

    /// Builds the SVG path data for a function plot across the visible range.
    /// Samples every `2 / settings.scale` world units, skips non-finite or huge
    /// values, and breaks the subpath at gaps so asymptotes draw no false line.
    private func functionPath(_ expression: String) -> String? {
        guard var parser = Expression(expression) else {
            return nil
        }
        parser.setAngleUnit(settings.angleUnit)
        let rect = visibleRect
        let dx = 2.0 / settings.scale
        var x = rect.minX
        var began = false
        var d = ""
        while x <= rect.maxX {
            if let y = parser.evaluate(x: x), y.isFinite, abs(y) < 1e7 {
                let p = screen(Vec2(x, y))
                if p.y > -height * 2 && p.y < height * 3 {
                    d += began ? " L \(num(p.x)) \(num(p.y))" : "M \(num(p.x)) \(num(p.y))"
                    began = true
                } else {
                    began = false
                }
            } else {
                began = false
            }
            x += dx
        }
        return d.isEmpty ? nil : d
    }

    // MARK: - Text metrics

    /// Measures a string in the medium system font, italic for captions.
    /// Returns the rounded-up width and height plus the ascent, in points, so the
    /// background box can be sized to fit.
    private func textMetrics(_ text: String, size: Double,
                             italic: Bool) -> (width: Double, height: Double, ascent: Double) {
        var font = NSFont.systemFont(ofSize: size, weight: .medium)
        if italic {
            let descriptor = font.fontDescriptor.withSymbolicTraits(.italic)
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        let measured = (text as NSString).size(withAttributes: [.font: font])
        return (Double(measured.width.rounded(.up)),
                Double(measured.height.rounded(.up)),
                Double(font.ascender))
    }
}
