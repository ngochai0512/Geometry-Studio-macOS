// The Cancel/confirm footer shared by the input sheets.

import SwiftUI

/// The Cancel/confirm pair every sheet closes with.
struct SheetFooter: View {
    var title: String
    var isEnabled: Bool
    var action: () -> Void

    @Environment(\.dismiss) private var dismiss

    /// Creates the footer for a sheet; `isEnabled` defaults to true, so the confirm
    /// button starts active when the sheet has nothing to validate.
    init(_ title: String, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(title) {
                    action()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isEnabled)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
    }
}

#Preview("Sheet Footer") {
    SheetFooter("Save") {}
        .frame(width: 360)
}
