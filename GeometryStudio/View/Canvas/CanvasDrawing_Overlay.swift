// Canvas overlay: the floating editor cards and inline label/coordinate editing.

import SwiftUI

extension SketchCanvas {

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

#Preview("Label editor") {
    @Previewable @State var text = "A"
    LabelEditorCard(text: $text, onCommit: {}, onCancel: {})
        .padding(40)
        .background(Color(nsColor: .windowBackgroundColor))
}
