// Preview sketches for draft, smart guides and selection handles.

import SwiftUI

/// A blank sketch with a segment draft between two placed points and a hover
/// target, so the draft preview shows its rubber band and live readout.
@MainActor
private func draftPreviewModel() -> SketchModel {
    let model = SketchModel()
    let a = model.add(kind: .freePoint, label: "A",
                      position: Vec2(-2.4, -0.9), silent: true)
    let b = model.add(kind: .freePoint, label: "B",
                      position: Vec2(0.9, 1.1), silent: true)
    model.tool = .segment
    model.draft = [a, b]
    model.hoverWorld = Vec2(2.9, -1.3)
    return model
}

/// A blank sketch carrying one guide of each drawn style, so the guides preview
/// shows both the point ring and the dashed alignment lines.
@MainActor
private func guidesPreviewModel() -> SketchModel {
    let model = SketchModel()
    model.smartGuides = [
        SmartGuide(from: Vec2(-2.6, -1.4), to: Vec2(-2.6, -1.4), kind: .point),
        SmartGuide(from: Vec2(-3.4, 1.8), to: Vec2(3.4, 1.8), kind: .alignment),
        SmartGuide(from: Vec2(-1.2, -2.2), to: Vec2(2.4, 2.4), kind: .perpendicular)
    ]
    return model
}

/// A small selection near the origin, so the handles preview shows the bounds,
/// scale corners and rotate handle without a whole sketch behind them.
@MainActor
private func handlesPreviewModel() -> SketchModel {
    let model = SketchModel()
    let a = model.add(kind: .freePoint, label: "A",
                      position: Vec2(-2.4, -1.2), silent: true)
    let b = model.add(kind: .freePoint, label: "B",
                      position: Vec2(2.6, 1.4), silent: true)
    model.select(a)
    model.select(b, additive: true)
    return model
}

#Preview("Draft") {
    let model = draftPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawDraft(context: &context, size: size)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Guides") {
    let model = guidesPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawSmartGuides(context: &context, size: size)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Selection handles") {
    let model = handlesPreviewModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawSelectionHandles(context: &context, size: size)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 860, height: 620)
}

#Preview("Marquee") {
    let model = SketchModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawMarquee(from: CGPoint(x: 130, y: 96),
                           to: CGPoint(x: 430, y: 286),
                           context: &context)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}

#Preview("Scale bar") {
    let model = SketchModel()
    let canvas = SketchCanvas(model: model, onTextAt: { _ in })
    Canvas { context, size in
        canvas.drawScaleBar(context: &context, size: size)
    }
    .background(model.settings.displayBackground(systemDark: false).color)
    .frame(width: 560, height: 380)
}
