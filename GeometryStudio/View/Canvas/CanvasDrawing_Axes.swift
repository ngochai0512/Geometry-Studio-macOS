// Axis ticks, numbered labels and the axis label font.

import SwiftUI

extension SketchCanvas {

    /// Draws arrowheads at both ends of each visible axis: the left and right
    /// ends of the x-axis and the top and bottom ends of the y-axis. Each axis
    /// keeps its arrows only while its line is on screen.
    func drawAxisArrows(context: inout GraphicsContext, size: CGSize, origin: CGPoint) {
        let length = CGFloat(GridMetrics.axisArrowLength)
        let halfWidth = CGFloat(GridMetrics.axisArrowHalfWidth)
        let inset = CGFloat(GridMetrics.axisArrowTipInset)
        var heads = Path()
        if origin.y >= 0, origin.y <= size.height {
            let leftTip = inset
            heads.move(to: CGPoint(x: leftTip, y: origin.y))
            heads.addLine(to: CGPoint(x: leftTip + length, y: origin.y - halfWidth))
            heads.addLine(to: CGPoint(x: leftTip + length, y: origin.y + halfWidth))
            heads.closeSubpath()
            let rightTip = size.width - inset
            heads.move(to: CGPoint(x: rightTip, y: origin.y))
            heads.addLine(to: CGPoint(x: rightTip - length, y: origin.y - halfWidth))
            heads.addLine(to: CGPoint(x: rightTip - length, y: origin.y + halfWidth))
            heads.closeSubpath()
        }
        if origin.x >= 0, origin.x <= size.width {
            let topTip = inset
            heads.move(to: CGPoint(x: origin.x, y: topTip))
            heads.addLine(to: CGPoint(x: origin.x - halfWidth, y: topTip + length))
            heads.addLine(to: CGPoint(x: origin.x + halfWidth, y: topTip + length))
            heads.closeSubpath()
            let bottomTip = size.height - inset
            heads.move(to: CGPoint(x: origin.x, y: bottomTip))
            heads.addLine(to: CGPoint(x: origin.x - halfWidth, y: bottomTip - length))
            heads.addLine(to: CGPoint(x: origin.x + halfWidth, y: bottomTip - length))
            heads.closeSubpath()
        }
        context.fill(heads, with: .color(opaqueGridColor(palette.grid,
                                                         alpha: GridMetrics.axisGridOpacity)))
    }

    /// Draws major and minor ticks along both axes, pinned to the nearest
    /// viewport edge when an axis itself is off screen. Ticks that would sit
    /// under an axis arrowhead are skipped so the two never overlap.
    func drawAxisTicks(context: inout GraphicsContext, size: CGSize, plan: GridMetrics.Plan) {
        let settings = model.settings
        guard settings.axes, settings.axesTicks else {
            return
        }
        let origin = model.screenPoint(Vec2(0, 0), size: size)
        let xOnScreen = origin.y >= 0 && origin.y <= size.height
        let yOnScreen = origin.x >= 0 && origin.x <= size.width
        let xBase: CGFloat = xOnScreen ? origin.y : (origin.y < 0 ? 0 : size.height)
        let yBase: CGFloat = yOnScreen ? origin.x : (origin.x < 0 ? 0 : size.width)
        let inset = CGFloat(GridMetrics.axisArrowTipInset)
        let arrowClearance = CGFloat(GridMetrics.axisArrowLength
                                     + GridMetrics.axisArrowTickClearance)
        var minor = Path()
        var major = Path()

        // X-axis ticks are vertical rules at each visible x value.
        for tick in GridMetrics.ticks(for: plan.x) {
            let sx = model.screenPoint(Vec2(tick.value, 0), size: size).x
            guard sx.isFinite, sx >= 0, sx <= size.width else {
                continue
            }
            if xOnScreen, settings.axesArrows,
               sx <= inset + arrowClearance
                || sx >= size.width - inset - arrowClearance {
                continue
            }
            let half = CGFloat(tick.major
                ? GridMetrics.majorTickHalfLength : GridMetrics.minorTickHalfLength)
            let top: CGFloat
            if xOnScreen {
                top = xBase - half
            } else if origin.y < 0 {
                top = 0
            } else {
                top = size.height - half * 2
            }
            let rect = verticalRuleRect(x: sx,
                                        widthPixels: tick.major
                                            ? GridMetrics.majorTickWidthPixels
                                            : GridMetrics.minorTickWidthPixels,
                                        y: top, height: half * 2)
            if tick.major {
                major.addRect(rect)
            } else {
                minor.addRect(rect)
            }
        }

        // Y-axis ticks are horizontal rules at each visible y value.
        for tick in GridMetrics.ticks(for: plan.y) {
            let sy = model.screenPoint(Vec2(0, tick.value), size: size).y
            guard sy.isFinite, sy >= 0, sy <= size.height else {
                continue
            }
            if yOnScreen, settings.axesArrows,
               sy <= inset + arrowClearance
                || sy >= size.height - inset - arrowClearance {
                continue
            }
            let half = CGFloat(tick.major
                ? GridMetrics.majorTickHalfLength : GridMetrics.minorTickHalfLength)
            let left: CGFloat
            if yOnScreen {
                left = yBase - half
            } else if origin.x < 0 {
                left = 0
            } else {
                left = size.width - half * 2
            }
            let rect = horizontalRuleRect(y: sy,
                                          widthPixels: tick.major
                                              ? GridMetrics.majorTickWidthPixels
                                              : GridMetrics.minorTickWidthPixels,
                                          x: left, width: half * 2)
            if tick.major {
                major.addRect(rect)
            } else {
                minor.addRect(rect)
            }
        }
        let color = opaqueGridColor(palette.ink, alpha: GridMetrics.axisTickOpacity)
        context.fill(minor, with: .color(color))
        context.fill(major, with: .color(color))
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
