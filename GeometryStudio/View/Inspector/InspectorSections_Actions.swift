// Inspector actions: visibility, ordering, animation, tracing and delete.

import SwiftUI

extension InspectorView {

    @ViewBuilder
    var actionsSection: some View {
        if !model.selection.isEmpty {
            Section("Actions") {
                // One grid keeps every direct action the same size and weight;
                // the two menus sit below as full-width rows.
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 6) {
                    actionButton("Hide", "eye.slash") {
                        model.hideSelection()
                    }
                    actionButton("Labels", "textformat.abc") {
                        model.toggleLabels(for: model.selection)
                    }
                    actionButton("Duplicate", "plus.square.on.square") {
                        model.duplicateSelection()
                    }
                    actionButton(lockLabel, selectionIsLocked ? "lock.open" : "lock") {
                        model.toggleLockSelection()
                    }
                    actionButton("Front", "chevron.up.square") {
                        model.bringSelectionToFront()
                    }
                    actionButton("Back", "chevron.down.square") {
                        model.sendSelectionToBack()
                    }
                    actionButton(model.selectionIsSingleGroup ? "Ungroup" : "Group",
                                 "square.on.square.dashed") {
                        if model.selectionIsSingleGroup {
                            model.ungroupSelection()
                        } else {
                            model.groupSelection()
                        }
                    }
                    .disabled(!model.canGroupSelection && !model.canUngroupSelection)
                    .help("Group the selection as one, or ungroup it")
                    actionButton("Delete", "trash", role: .destructive) {
                        model.deleteSelection()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()

                Menu {
                    Button("Reflect") { model.reflectSelection() }
                    Button("Rotate") { model.rotateSelection() }
                    Button("Dilate") { model.dilateSelection() }
                    Button("Translate") { model.translateSelection() }
                    Divider()
                    Button("Mark Mirror") { model.markMirror() }
                    Button("Mark Center") { model.markCenter() }
                    Button("Mark Angle") { model.markAngle() }
                    Button("Mark Ratio") { model.markRatio() }
                    Button("Mark Vector") { model.markVector() }
                    Divider()
                    Button("Clear Marks") { model.clearMarks() }
                } label: {
                    Label("Transform Selection", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()

                Menu {
                    Text("Mirror: \(model.markName(model.marks.mirror))")
                    Text("Center: \(model.markName(model.marks.center))")
                    Text("Angle: \(angleMarkName)")
                    Text("Ratio: \(ratioMarkName)")
                    Text("Vector: \(vectorMarkName)")
                    Divider()
                    Button("Clear Marks") { model.clearMarks() }
                        .disabled(model.marks.isEmpty)
                } label: {
                    Label("Marks", systemImage: "point.3.connected.trianglepath.dotted")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()
            }
        }
    }

    @ViewBuilder
    var animationSection: some View {
        if !model.selection.isEmpty {
            Section("Animation") {
                // Three labelled buttons share one row; equal widths and a small
                // scale floor keep every word visible at the narrowest width.
                HStack(spacing: 6) {
                    actionButton(model.animationPointID == nil ? "Animate" : "Pause",
                                 model.animationPointID == nil ? "play" : "pause") {
                        model.toggleAnimation()
                    }
                    actionButton("Step", "arrow.right.to.line") {
                        model.stepAnimation()
                    }
                    .disabled(model.animationPointID != nil || model.animatablePoint == nil)
                    actionButton(traceLabel,
                                 "point.topleft.down.to.point.bottomright.curvepath") {
                        model.toggleTrace()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()

                LabeledContent("Speed") {
                    Picker("Speed", selection: animationSpeedBinding) {
                        ForEach(AnimationMetrics.speedChoices, id: \.self) { speed in
                            Text(verbatim: AnimationMetrics.speedTitle(speed)).tag(speed)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                LabeledContent("Direction") {
                    Picker("Direction", selection: animationDirectionBinding) {
                        Text("Forward").tag(1.0)
                        Text("Reverse").tag(-1.0)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private var angleMarkName: String {
        guard let mark = model.marks.angle else {
            return "—"
        }
        return "\(model.markName(mark.a)) \(model.markName(mark.vertex)) \(model.markName(mark.c))"
    }

    private var ratioMarkName: String {
        guard let mark = model.marks.ratio else {
            return "—"
        }
        return "\(model.markName(mark.first)) / \(model.markName(mark.second))"
    }

    private var vectorMarkName: String {
        guard let mark = model.marks.vector else {
            return "—"
        }
        return "\(model.markName(mark.from)) → \(model.markName(mark.to))"
    }

    private var traceLabel: LocalizedStringKey {
        !model.selection.isEmpty && model.selection.allSatisfy { model.tracedIDs.contains($0) }
            ? "Untrace" : "Trace"
    }

    private var selectionIsLocked: Bool {
        !model.selection.isEmpty && model.selectedObjects.allSatisfy(\.isLocked)
    }

    private var lockLabel: LocalizedStringKey {
        selectionIsLocked ? "Unlock" : "Lock"
    }

    /// Builds a leading-aligned button with a symbol and a short label that
    /// shrinks to 75% instead of truncating in the narrow inspector.
    private func actionButton(_ title: LocalizedStringKey, _ symbol: String,
                              role: ButtonRole? = nil,
                              action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: symbol)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

