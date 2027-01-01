// The Plot Function sheet: an expression in x, validated before plotting.

import SwiftUI

struct FunctionSheet: View {
    @Binding var text: String
    var onPlot: (String) -> Void

    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("f(x) =", text: $text)
                        .textFieldStyle(.bordered)
                        .textInputBorderShape(.roundedRectangle)
                        .font(.system(.body, design: .monospaced))
                        .focused($fieldFocused)
                } header: {
                    Label("Plot a Function", systemImage: "function")
                } footer: {
                    Text("Type an expression in x. Examples: sin(x), sin x, 2x + 1, x^2 - 2, 3cos(2x) + 1. Plots use radians.")
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       Expression(text) == nil {
                        Text("Enter a valid expression")
                            .foregroundStyle(.orange)
                    }
                }
            }
            .formStyle(.grouped)

            SheetFooter("Plot", isEnabled: Expression(text) != nil) { onPlot(text) }
        }
        .frame(minWidth: 420, minHeight: 240)
        .onAppear {
            fieldFocused = true
        }
    }
}

#Preview("Plot Function") {
    FunctionSheet(text: .constant("sin(x)")) { _ in }
}
