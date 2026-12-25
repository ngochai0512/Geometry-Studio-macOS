// Draft, labels, handles, marquee, guides and the scale bar.

import SwiftUI
import AppKit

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

    /// Builds the floating editor cards drawn over the canvas: the drag readout,
    /// the label field and the x/y coordinate fields. Each sits off its screen
    /// anchor and is clamped inside the canvas, 100–130 points from the sides and
    /// at least 26 from the top.
    @ViewBuilder
    func canvasOverlay(size: CGSize) -> some View {
        // Drag readout beside the moving point.
        if let id = dragPointID, didMove, let screen = hudScreen {
            let rows = model.dragReadout(for: id)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack(spacing: 6) {
                        Text(verbatim: rows[index].0)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Text(verbatim: rows[index].1)
                            .monospacedDigit()
                    }
                    .font(.caption)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .stroke(accent.opacity(0.25), lineWidth: 0.8)
            }
            .frame(width: 190)
            .position(
                x: min(max(screen.x + 106, 100), max(size.width - 100, 100)),
                y: max(screen.y - 44, 34)
            )
            .allowsHitTesting(false)
        }

        // Label field anchored to the object's label point.
        if let id = editingLabelID,
           let object = model.objectByID(id),
           let anchor = model.labelAnchor(for: object) {
            let point = model.screenPoint(anchor, size: size)
            LabelEditorCard(text: $labelDraft,
                            onCommit: { commitLabelEdit() },
                            onCancel: { editingLabelID = nil })
                .position(
                    x: min(max(point.x + 90, 110), max(size.width - 110, 110)),
                    y: min(max(point.y - 26, 26), max(size.height - 26, 26))
                )
        }

        // Coordinate fields anchored to the edited point.
        if let id = editingCoordinateID,
           let object = model.objectByID(id),
           let position = object.position {
            let point = model.screenPoint(position, size: size)
            HStack(spacing: 5) {
                TextField("x", text: $coordinateDraftX)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 62)
                    .focused($coordinateFieldFocused)
                    .onSubmit { commitCoordinateEdit() }
                TextField("y", text: $coordinateDraftY)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 62)
                    .onSubmit { commitCoordinateEdit() }
                Button {
                    commitCoordinateEdit()
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .help("Apply coordinates")
                .accessibilityLabel("Apply coordinates")
            }
            .padding(6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(accent.opacity(0.35), lineWidth: 0.8)
            }
            .position(
                x: min(max(point.x + 110, 130), max(size.width - 130, 130)),
                y: min(max(point.y - 26, 26), max(size.height - 26, 26))
            )
            .onAppear {
                DispatchQueue.main.async {
                    coordinateFieldFocused = true
                }
            }
            .onExitCommand {
                editingCoordinateID = nil
                coordinateFieldFocused = false
            }
        }
    }

    /// Opens the x/y editor for an unlocked free point, seeding both drafts in
    /// `settings.lengthUnit.perUnit` with `settings.precision` decimals, clamped to
    /// 0…6. Selects the point and closes any open label editor.
    func beginCoordinateEditing(_ id: UUID) {
        guard let object = model.objectByID(id), !object.isLocked,
              case .freePoint = object.kind,
              let position = object.position else {
            return
        }
        // Seed both drafts in the displayed unit.
        let unit = model.settings.lengthUnit.perUnit
        let digits = max(0, min(model.settings.precision, 6))
        coordinateDraftX = String(format: "%.\(digits)f", position.x / unit)
        coordinateDraftY = String(format: "%.\(digits)f", position.y / unit)
        // Select the point and close any label editor in favour of this one.
        model.selection = [id]
        editingLabelID = nil
        editingCoordinateID = id
    }

    /// Applies the x/y drafts to the free point and closes the editor, scaling by
    /// `settings.lengthUnit.perUnit` and moving under a per-point coalescing key so
    /// repeated edits fold into one undo step. A comma works as the decimal point;
    /// unparsable text leaves the editor open for correction.
    func commitCoordinateEdit() {
        guard let id = editingCoordinateID, let object = model.objectByID(id),
              case .freePoint = object.kind else {
            editingCoordinateID = nil
            return
        }
        /// Parses one coordinate draft: trims whitespace, accepts a comma in place
        /// of the decimal point and rejects anything that is not a finite `Double`.
        func number(_ text: String) -> Double? {
            let normalized = text
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
            guard let value = Double(normalized), value.isFinite else {
                return nil
            }
            return value
        }
        guard let x = number(coordinateDraftX), let y = number(coordinateDraftY) else {
            return
        }
        let unit = model.settings.lengthUnit.perUnit
        // Move the point once, in world units.
        model.moveFreePoint(id, to: Vec2(x * unit, y * unit), coalescing: "inline-point-\(id)")
        // Close the editor now that the point has moved.
        editingCoordinateID = nil
        coordinateFieldFocused = false
    }

    /// Opens the label editor for an unlocked, labelled object; measurement,
    /// calculation, function-plot and graph cards are skipped because they show a
    /// computed value. Captions seed the draft with their text, others with the
    /// label, and the coordinate editor closes.
    func beginLabelEditing(_ id: UUID) {
        guard let object = model.objectByID(id), !object.isLocked else {
            return
        }
        switch object.kind {
        case .measurement, .calculation, .functionPlot, .graph, .table:
            // These cards show a computed value, not an editable label.
            return
        default:
            break
        }
        guard model.labelAnchor(for: object) != nil else {
            return
        }
        model.selection = [id]
        if case .caption(let text) = object.kind {
            labelDraft = text
        } else {
            labelDraft = object.label
        }
        editingCoordinateID = nil
        editingLabelID = id
    }

    /// Writes the label draft back to the edited object and closes the field. A
    /// caption that trims to empty is left unchanged; any other object stores the
    /// untrimmed text.
    func commitLabelEdit() {
        guard let id = editingLabelID, let object = model.objectByID(id) else {
            editingLabelID = nil
            return
        }
        let trimmed = labelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        var isCaption = false
        if case .caption = object.kind {
            isCaption = true
        }
        if !trimmed.isEmpty || !isCaption {
            model.setLabelText(id, isCaption ? trimmed : labelDraft)
        }
        editingLabelID = nil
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

/// The floating label editor shown over the canvas: a text field, an apply
/// button and the focus handling that commits on blur and cancels on Escape.
private struct LabelEditorCard: View {
    @Binding var text: String
    var onCommit: () -> Void
    var onCancel: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 5) {
            TextField("Label", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .frame(width: 170)
                .onSubmit(onCommit)
            Button {
                onCommit()
            } label: {
                Image(systemName: "checkmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .help("Apply label")
            .accessibilityLabel("Apply label")
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor.opacity(0.35), lineWidth: 0.8)
        }
        .onAppear {
            DispatchQueue.main.async {
                focused = true
            }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused {
                onCommit()
            }
        }
        .onExitCommand {
            onCancel()
            focused = false
        }
    }
}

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

#Preview("Label editor") {
    @Previewable @State var text = "A"
    LabelEditorCard(text: $text, onCommit: {}, onCancel: {})
        .padding(40)
        .background(Color(nsColor: .windowBackgroundColor))
}
