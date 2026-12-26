// Canvas entry points: background, foreground and the Metal fallback.

import SwiftUI
import AppKit

extension SketchCanvas {

    // MARK: drawing

    /// Draws the whole sketch in draw order: grid and traces, fills under the
    /// strokes, strokes with an accent glow behind a selected path, then the
    /// interactive chrome: draft, guides, points, labels, handles and the marquee.
    func draw(context: inout GraphicsContext, size: CGSize) {
        let rect = model.visibleRect(size: size)
        drawGrid(context: &context, size: size, rect: rect)
        drawCoordinateSystems(context: &context, size: size)

        let ordered = model.objectsInDrawOrder
        var evaluator = model.evaluator()
        drawPaths(context: &context, size: size, rect: rect,
                  evaluator: &evaluator, ordered: ordered)

        // Interactive chrome sits around the geometry it edits.
        drawDraft(context: &context, size: size)
        drawSmartGuides(context: &context, size: size)
        drawAnnotations(context: &context, size: size,
                        evaluator: &evaluator, ordered: ordered)
        drawSelectionHandles(context: &context, size: size)
        drawScaleBar(context: &context, size: size)
        drawMarquee(context: &context, size: size)
    }

    /// Draws only the sketch's paths: traces, fills under the strokes, then
    /// strokes with a ghost glow behind a selected path.
    func drawPaths(context: inout GraphicsContext, size: CGSize, rect: WorldRect,
                   evaluator: inout GeometryEval, ordered: [SketchObject]) {
        drawTraces(context: &context, size: size)

        // Fills first: polygons, circles and filled arcs sit under the lines.
        for object in ordered where object.visible {
            let result = evaluator.evaluate(object.id)
            if let fill = result.fill {
                drawFill(fill, style: object.style, context: &context, size: size)
                continue
            }
            guard let path = result.path else {
                continue
            }
            drawFill(path, style: object.style, context: &context, size: size)
        }

        // Strokes, with a ghost glow under each selected path.
        for object in ordered where object.visible {
            guard let path = evaluator.evaluate(object.id).path else {
                continue
            }
            let selected = model.isSelected(object.id)
            if selected {
                stroke(path: path, style: object.style, selected: false, glow: true,
                       context: &context, size: size, rect: rect)
            }
            stroke(path: path, style: object.style, selected: selected, glow: false,
                   context: &context, size: size, rect: rect)
        }
    }

    /// Draws the objects that do not contribute a stroked path: vectors, angle
    /// marks, points, labels and parameter cards.
    func drawAnnotations(context: inout GraphicsContext, size: CGSize,
                         evaluator: inout GeometryEval, ordered: [SketchObject]) {
        drawVectors(context: &context, size: size, evaluator: &evaluator)
        drawAngles(context: &context, size: size, evaluator: &evaluator,
                   ordered: ordered)
        // Points draw their labels and hand back the rects for the cards below.
        let labelRects = drawPoints(context: &context, size: size, evaluator: &evaluator,
                                    ordered: ordered)
        drawTexts(context: &context, size: size, evaluator: &evaluator,
                  ordered: ordered, occupied: labelRects)
        drawParameters(context: &context, size: size, ordered: ordered)
    }

    /// Whether a screen point lies within `margin` points of the canvas. Points,
    /// labels and cards farther out are skipped before measuring or drawing, so
    /// panning around an empty part of the grid stays cheap.
    func isOnScreen(_ point: CGPoint, size: CGSize, margin: CGFloat = 240) -> Bool {
        point.x.isFinite && point.y.isFinite
            && point.x >= -margin && point.x <= size.width + margin
            && point.y >= -margin && point.y <= size.height + margin
    }

    /// Draws the CPU background beneath the Metal geometry: grid, axes, labels
    /// and the coordinate systems, the same background the plain canvas gets.
    func drawBackground(context: inout GraphicsContext, size: CGSize) {
        let rect = model.visibleRect(size: size)
        drawGrid(context: &context, size: size, rect: rect)
        drawCoordinateSystems(context: &context, size: size)
    }

    /// Redraws on the CPU the fills and strokes the Metal layer carries, so a
    /// sketch stays readable if the GPU layer never presents. Fills blend at half
    /// alpha until the first Metal frame; strokes are opaque and safe to overdraw.
    func drawMetalFallback(context: inout GraphicsContext, size: CGSize,
                           rect: WorldRect, ordered: [SketchObject]) {
        var evaluator = model.evaluator()
        // Fills only while the GPU layer has never presented.
        if !metalReady {
            drawTraces(context: &context, size: size)
            for object in ordered where object.visible {
                let result = evaluator.evaluate(object.id)
                if let fill = result.fill {
                    drawFill(fill, style: object.style, alphaScale: 0.5,
                             context: &context, size: size)
                    continue
                }
                guard let path = result.path else {
                    continue
                }
                drawFill(path, style: object.style, alphaScale: 0.5,
                         context: &context, size: size)
            }
        }
        // Opaque strokes are safe to overdraw when Metal is working; this
        // keeps every path visible even if the GPU layer never presents.
        for object in ordered where object.visible {
            guard let path = evaluator.evaluate(object.id).path else {
                continue
            }
            stroke(path: path,
                   style: object.style,
                   selected: model.isSelected(object.id),
                   glow: false,
                   context: &context,
                   size: size,
                   rect: rect)
        }
    }

    /// Draws the CPU layer above the Metal geometry: draft, guides, vectors,
    /// angles, points, labels, handles, the scale bar and the marquee, plus any
    /// fills and strokes the GPU never presented.
    func drawForeground(context: inout GraphicsContext, size: CGSize) {
        var e = model.evaluator()
        let ordered = model.objectsInDrawOrder
        // Repeated strokes are the safety net for a GPU layer that never draws.
        if usesMetal {
            drawMetalFallback(context: &context, size: size,
                              rect: model.visibleRect(size: size), ordered: ordered)
        }
        drawDraft(context: &context, size: size)
        drawSmartGuides(context: &context, size: size)
        drawVectors(context: &context, size: size, evaluator: &e)
        drawAngles(context: &context, size: size, evaluator: &e, ordered: ordered)
        let labelRects = drawPoints(context: &context, size: size, evaluator: &e,
                                    ordered: ordered)
        drawTexts(context: &context, size: size, evaluator: &e, ordered: ordered,
                  occupied: labelRects)
        drawParameters(context: &context, size: size, ordered: ordered)
        drawSelectionHandles(context: &context, size: size)
        drawScaleBar(context: &context, size: size)
        drawMarquee(context: &context, size: size)
    }
}

#Preview("Canvas drawing") {
    SketchCanvas(model: SketchModel.sample(), onTextAt: { _ in })
        .frame(width: 860, height: 620)
}
