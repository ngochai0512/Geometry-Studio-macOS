// Canvas drawing previews: one sketch per object layer, drawn in isolation.

import SwiftUI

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

/// Renders one canvas layer for the previews below: the model's background,
/// a canvas bound to the model, and the preview's own draw calls. Each preview
/// stays focused on the one layer it exercises.
@MainActor
private struct PreviewCanvas: View {
    let model: SketchModel
    var width: CGFloat = 560
    var height: CGFloat = 380
    let draw: @MainActor (SketchCanvas, inout GraphicsContext, inout GeometryEval, CGSize) -> Void

    var body: some View {
        let canvas = SketchCanvas(model: model, onTextAt: { _ in })
        Canvas { context, size in
            var evaluator = model.evaluator()
            draw(canvas, &context, &evaluator, size)
        }
        .background(model.settings.displayBackground(systemDark: false).color)
        .frame(width: width, height: height)
    }
}

#Preview("Objects") {
    let model = SketchModel.sample()
    PreviewCanvas(model: model, width: 860, height: 620) { canvas, context, evaluator, size in
        canvas.drawPaths(context: &context, size: size,
                         rect: model.visibleRect(size: size),
                         evaluator: &evaluator,
                         ordered: model.objectsInDrawOrder)
        canvas.drawAnnotations(context: &context, size: size,
                               evaluator: &evaluator,
                               ordered: model.objectsInDrawOrder)
    }
}

#Preview("Points") {
    let model = pointsPreviewModel()
    PreviewCanvas(model: model) { canvas, context, evaluator, size in
        canvas.drawPoints(context: &context, size: size, evaluator: &evaluator,
                          ordered: model.objectsInDrawOrder)
    }
}

#Preview("Labels") {
    let model = labelsPreviewModel()
    PreviewCanvas(model: model) { canvas, context, evaluator, size in
        canvas.drawTexts(context: &context, size: size, evaluator: &evaluator,
                         ordered: model.objectsInDrawOrder)
    }
}

#Preview("Vectors") {
    let model = vectorsPreviewModel()
    PreviewCanvas(model: model) { canvas, context, evaluator, size in
        canvas.drawPaths(context: &context, size: size,
                         rect: model.visibleRect(size: size),
                         evaluator: &evaluator,
                         ordered: model.objectsInDrawOrder)
        canvas.drawVectors(context: &context, size: size, evaluator: &evaluator)
    }
}

#Preview("Angle marker") {
    let model = anglePreviewModel()
    PreviewCanvas(model: model) { canvas, context, evaluator, size in
        canvas.drawAngles(context: &context, size: size, evaluator: &evaluator,
                          ordered: model.objectsInDrawOrder)
    }
}

#Preview("Parameter card") {
    let model = parameterPreviewModel()
    PreviewCanvas(model: model) { canvas, context, _, size in
        canvas.drawParameters(context: &context, size: size,
                              ordered: model.objectsInDrawOrder)
    }
}

#Preview("Trace") {
    let model = tracePreviewModel()
    PreviewCanvas(model: model) { canvas, context, _, size in
        canvas.drawTraces(context: &context, size: size)
    }
}
