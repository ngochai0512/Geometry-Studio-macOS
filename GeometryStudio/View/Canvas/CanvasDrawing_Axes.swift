// Axis ticks, numbered labels and the axis label font.

import SwiftUI

extension SketchCanvas {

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

    /// The caption font for axis numbers: the style's design, serif when set and
    /// rounded otherwise, at its bold or regular weight.
    func axisLabelFont(_ style: AxisLabelStyle) -> Font {
        Font.system(.caption2,
                    design: style.serif ? .serif : .rounded,
                    weight: style.bold ? .bold : .regular)
    }
}
