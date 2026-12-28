// Draft, handles, marquee, guides and the scale bar.

import SwiftUI

extension SketchCanvas {

    /// Draws the marquee between its live drag corners.
    func drawMarquee(context: inout GraphicsContext, size: CGSize) {
        drawMarquee(from: marqueeStart, to: marqueeCurrent, context: &context)
    }

    /// Draws a marquee between two screen corners as a 2-point rounded
    /// rectangle, filled with the accent at 0.08 and stroked at 0.7.
    func drawMarquee(from start: CGPoint?, to current: CGPoint?,
                     context: inout GraphicsContext) {
        guard let start, let current else {
            return
        }
        let rect = CGRect(x: min(start.x, current.x), y: min(start.y, current.y),
                          width: abs(current.x - start.x),
                          height: abs(current.y - start.y))
        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(accent.opacity(0.08)))
        context.stroke(Path(roundedRect: rect, cornerRadius: 2), with: .color(accent.opacity(0.7)), lineWidth: 1)
    }

    /// Draws the model's current smart guides, unless this canvas is printing:
    /// they are transient alignment aids and stay off the printed page.
    func drawSmartGuides(context: inout GraphicsContext, size: CGSize) {
        guard !printing else {
            return
        }
        drawGuides(model.smartGuides, context: &context, size: size)
    }

    /// Strokes each smart guide at its screen position. Point, midpoint and
    /// intersection guides take a 10-point accent circle at 0.85 opacity; alignment,
    /// parallel, perpendicular and angle guides take a 5-4 dashed line at 0.45.
    func drawGuides(_ guides: [SmartGuide], context: inout GraphicsContext, size: CGSize) {
        for guide in guides {
            switch guide.kind {
            case .point, .midpoint, .intersection:
                let center = Vec2((guide.from.x + guide.to.x) / 2,
                                  (guide.from.y + guide.to.y) / 2)
                let s = model.screenPoint(center, size: size)
                let box = CGRect(x: s.x - 5, y: s.y - 5, width: 10, height: 10)
                context.stroke(Path(ellipseIn: box),
                               with: .color(accent.opacity(0.85)),
                               lineWidth: 1.3)
            case .alignment, .parallel, .perpendicular, .angle:
                var path = Path()
                path.move(to: model.screenPoint(guide.from, size: size))
                path.addLine(to: model.screenPoint(guide.to, size: size))
                context.stroke(path, with: .color(accent.opacity(0.45)),
                               style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
        }
    }

    /// Draws the 4-3 dashed bounds, four 8-point corner handles and the rotate
    /// handle for the movable selection, unless printing. The rotate handle is a
    /// 10-point circle on a stem 20 points above the top edge.
    func drawSelectionHandles(context: inout GraphicsContext, size: CGSize) {
        guard !printing, let box = model.movableSelectionBounds() else {
            return
        }
        let a = model.screenPoint(Vec2(box.minX, box.minY), size: size)
        let b = model.screenPoint(Vec2(box.maxX, box.maxY), size: size)
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                          width: abs(b.x - a.x), height: abs(b.y - a.y))
        // Dashed bounds around the movable selection.
        context.stroke(Path(roundedRect: rect, cornerRadius: 2),
                       with: .color(accent.opacity(0.45)),
                       style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

        // Square scale handles at the four corners.
        let corners = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY)
        ]
        for corner in corners {
            let handle = CGRect(x: corner.x - 4, y: corner.y - 4, width: 8, height: 8)
            context.fill(Path(roundedRect: handle, cornerRadius: 1.5),
                         with: .color(palette.card.color))
            context.stroke(Path(roundedRect: handle, cornerRadius: 1.5),
                           with: .color(accent.opacity(0.8)), lineWidth: 1.2)
        }

        // Stem and round rotate handle above the top edge.
        let rotate = CGPoint(x: rect.midX, y: rect.minY - 20)
        var stem = Path()
        stem.move(to: CGPoint(x: rect.midX, y: rect.minY))
        stem.addLine(to: rotate)
        context.stroke(stem, with: .color(accent.opacity(0.6)), lineWidth: 1)
        let rotateHandle = CGRect(x: rotate.x - 5, y: rotate.y - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: rotateHandle), with: .color(palette.card.color))
        context.stroke(Path(ellipseIn: rotateHandle),
                       with: .color(accent.opacity(0.85)), lineWidth: 1.3)
    }

    /// The snap a pending draft would use for a pointer at `world`, shared by the
    /// drawn preview and the hover haptic so they can never disagree.
    func draftSnap(at world: Vec2, anchor: Vec2?) -> (point: Vec2, guides: [SmartGuide]) {
        let exclusions: Set<UUID> = (model.tool == .polygon || model.tool == .angle)
            ? []
            : Set(model.draft)
        return model.smartSnappedPoint(world,
                                       tolerance: 9 / model.settings.scale,
                                       anchor: anchor,
                                       excluding: exclusions)
    }

    /// The snap a point click would use at the pointer, shown before the click.
    func drawPointSnapPreview(context: inout GraphicsContext, size: CGSize) {
        guard let hover = model.hoverWorld else {
            return
        }
        drawGuides(draftSnap(at: hover, anchor: nil).guides, context: &context, size: size)
    }

    /// Draws the in-progress shape from the committed draft points to the snapped
    /// pointer: a 1.4-point dashed rubber band, a preview radius circle, a
    /// 0.07-opacity polygon fill and a live length or angle readout. The preview
    /// uses `draftSnap`, so it matches what the click will place.
    func drawDraft(context: inout GraphicsContext, size: CGSize) {
        // Nothing is being drawn: only the idle point tool shows its snap
        // preview. Returning here first keeps panning and hovering from
        // building an evaluator on every redraw.
        if model.draft.isEmpty, dragPreviewStart == nil {
            if model.tool == .point {
                drawPointSnapPreview(context: &context, size: size)
            }
            return
        }
        // Resolve the committed draft points, falling back to the drag preview.
        var evaluator = model.evaluator()
        var pending = model.draft.compactMap { evaluator.evaluate($0).point }
        var previewAnchor: Vec2?
        if pending.isEmpty {
            previewAnchor = dragPreviewStart
            if let start = dragPreviewStart {
                pending = [start]
            }
        }
        guard let first = pending.first else {
            return
        }

        let anchor = previewAnchor ?? pending.last
        // Snap the pointer target so the preview matches the click.
        let hover = dragPreviewStart == nil ? model.hoverWorld : dragPreviewCurrent
        var target = hover
        var guides: [SmartGuide] = []
        if let hover {
            let snap = draftSnap(at: hover, anchor: anchor)
            target = snap.point
            guides = snap.guides
        }
        drawGuides(guides, context: &context, size: size)

        // Dashed rubber band through the committed points to the target.
        var p = Path()
        p.move(to: model.screenPoint(first, size: size))
        for point in pending.dropFirst() {
            p.addLine(to: model.screenPoint(point, size: size))
        }
        if let target {
            p.addLine(to: model.screenPoint(target, size: size))
        }
        context.stroke(p, with: .color(accent.opacity(0.7)),
                       style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [6, 4]))

        // Circle tools also preview the radius as a dashed circle.
        if model.tool == .circle {
            let c = model.screenPoint(first, size: size)
            let edge = target ?? first
            let edgeScreen = model.screenPoint(edge, size: size)
            let r = hypot(edgeScreen.x - c.x, edgeScreen.y - c.y)
            let box = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            context.stroke(Path(ellipseIn: box), with: .color(accent.opacity(0.6)),
                           style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
        }

        // A polygon preview fills its three or more committed vertices.
        if pending.count >= 3 && model.tool == .polygon {
            var fill = Path()
            fill.move(to: model.screenPoint(pending[0], size: size))
            for point in pending.dropFirst() {
                fill.addLine(to: model.screenPoint(point, size: size))
            }
            fill.closeSubpath()
            context.fill(fill, with: .color(accent.opacity(0.07)))
        }

        // Print the live length or angle at the target.
        if let target {
            let readout: String?
            switch model.tool {
            case .segment, .ray, .line, .polygon:
                let origin = pending.last ?? first
                readout = evaluator.formatLength(origin.distance(to: target))
            case .circle:
                readout = "r " + evaluator.formatLength(first.distance(to: target))
            case .angle where pending.count >= 2:
                let vertex = pending[pending.count - 1]
                let start = pending[pending.count - 2]
                var delta = atan2(target.y - vertex.y, target.x - vertex.x)
                    - atan2(start.y - vertex.y, start.x - vertex.x)
                while delta > .pi {
                    delta -= .pi * 2
                }
                while delta < -.pi {
                    delta += .pi * 2
                }
                readout = evaluator.formatAngle(abs(delta))
            default:
                readout = nil
            }
            if let readout, !readout.isEmpty {
                drawDraftReadout(readout,
                                 at: model.screenPoint(target, size: size),
                                 context: &context,
                                 size: size)
            }
        }
    }

    /// The live dimension chip shown while a tool is drawing.
    func drawDraftReadout(_ text: String, at point: CGPoint,
                                  context: inout GraphicsContext, size: CGSize) {
        let resolved = context.resolve(
            Text(verbatim: text)
                .font(.system(.caption, design: .monospaced, weight: .medium))
                .foregroundStyle(palette.ink.color)
        )
        let measured = resolved.measure(in: CGSize(width: 240, height: 40))
        let width = measured.width + 14
        let height = measured.height + 8
        var origin = CGPoint(x: point.x + 14, y: point.y - 14 - height)
        if origin.x + width > size.width - 6 {
            origin.x = point.x - 14 - width
        }
        if origin.y < 6 {
            origin.y = point.y + 16
        }
        let rect = CGRect(origin: origin, size: CGSize(width: width, height: height))
        context.fill(Path(roundedRect: rect, cornerRadius: 5),
                     with: .color(palette.card.color))
        context.stroke(Path(roundedRect: rect, cornerRadius: 5),
                       with: .color(palette.cardBorder.color),
                       lineWidth: 0.8)
        context.draw(resolved, at: CGPoint(x: rect.minX + 7, y: rect.minY + 4),
                     anchor: .topLeading)
    }

    /// Draws the scale bar and unit label in the lower-left corner. One length
    /// unit's on-page length is doubled or halved until it falls between 46 and 140
    /// points, then drawn 20 points up from the bottom with 3-point end ticks.
    func drawScaleBar(context: inout GraphicsContext, size: CGSize) {
        // A quiet scale reference in the lower-left corner.
        let scale = model.settings.scale
        let unit = model.settings.lengthUnit
        let oneUnit = scale * unit.perUnit
        guard oneUnit > 0, oneUnit.isFinite else {
            return
        }
        let target = oneUnit
        // Keep the bar between 46 and 140 points long.
        var length = target
        while length < 46 {
            length *= 2
        }
        while length > 140 {
            length /= 2
        }
        let x: CGFloat = 18
        let y = size.height - 20
        // Bar with 3-point end ticks, then the measured value above it.
        var p = Path()
        p.move(to: CGPoint(x: x, y: y))
        p.addLine(to: CGPoint(x: x + length, y: y))
        p.move(to: CGPoint(x: x, y: y - 3))
        p.addLine(to: CGPoint(x: x, y: y + 3))
        p.move(to: CGPoint(x: x + length, y: y - 3))
        p.addLine(to: CGPoint(x: x + length, y: y + 3))
        context.stroke(p, with: .color(secondaryInk.opacity(0.5)), lineWidth: 1)
        let value = length / scale / unit.perUnit
        let label = Text("\(GridMetrics.cleanNumber(value)) \(unit.short)")
            .font(.system(.caption2, design: .rounded, weight: .medium))
            .foregroundStyle(secondaryInk.opacity(0.65))
        context.draw(label, at: CGPoint(x: x, y: y - 6), anchor: .bottomLeading)
    }
}
