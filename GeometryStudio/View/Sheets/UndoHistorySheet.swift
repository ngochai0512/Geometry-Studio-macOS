// The undo history sheet: named steps the user can travel back to.

import SwiftUI

struct UndoHistorySheet: View {
    let model: SketchModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Undo History")
                    .font(.title3.weight(.semibold))
                Text("Choose a step to return to. Steps after it can be redone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)

            Divider()

            List {
                historyRow(index: 0, title: "Initial State")
                ForEach(Array(model.undoHistory.enumerated()), id: \.element.id) { index, entry in
                    historyRow(index: index + 1, title: entry.name)
                }
            }
            .listStyle(.inset)

            SheetFooter("Done") {}
        }
        .frame(minWidth: 440, minHeight: 420)
    }

    /// Draws one undo-history row, tinted and dotted when it is the current step,
    /// and disabled for later steps unless a redo exists.
    private func historyRow(index: Int, title: String) -> some View {
        let current = index == model.undoHistoryIndex
        return Button {
            model.travelHistory(to: index)
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Text("\(index + 1)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 22, alignment: .trailing)
                Text(verbatim: title)
                    .foregroundStyle(current ? Color.primary : Color.secondary)
                Spacer()
                if current {
                    Image(systemName: "smallcircle.filled.circle")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Current state")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(index > model.undoHistoryIndex && !model.canRedo)
    }
}

#Preview("Undo History") {
    UndoHistorySheet(model: SketchModel.sample())
}
