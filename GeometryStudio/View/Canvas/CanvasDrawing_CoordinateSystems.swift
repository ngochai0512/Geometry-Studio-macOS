// Coordinate-system objects: their grids, axes and numbered cells.

import SwiftUI

extension SketchCanvas {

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

#Preview("Coordinate system: Cartesian") {
    CoordinateSystemPreviewCanvas(model: coordinateSystemPreviewModel(.cartesian))
}

#Preview("Coordinate system: Polar") {
    CoordinateSystemPreviewCanvas(model: coordinateSystemPreviewModel(.polar))
}
