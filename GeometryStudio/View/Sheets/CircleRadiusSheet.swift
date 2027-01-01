// The Circle by Radius sheet: a numeric radius around the selected point.

import SwiftUI

struct CircleRadiusSheet: View {
    @Binding var radius: Double
    var centerName: String?
    var unit: String
    var onConstruct: (Double) -> Void

    private var isValid: Bool {
        centerName != nil && radius.isFinite && radius > 0
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if let centerName {
                        LabeledContent("Center") {
                            Text(verbatim: centerName)
                                .foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Radius") {
                        HStack(spacing: 6) {
                            TextField("Radius", value: $radius, format: .number)
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .frame(minWidth: 80)
                            Text(verbatim: unit)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Label("Circle by Radius", systemImage: "circle")
                } footer: {
                    if centerName == nil {
                        Text("Select a center point first.")
                            .foregroundStyle(.orange)
                    } else if !(radius.isFinite && radius > 0) {
                        Text("Enter a radius greater than zero")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Draw a circle with a fixed radius around the selected point.")
                    }
                }
            }
            .formStyle(.grouped)

            SheetFooter("Create", isEnabled: isValid) { onConstruct(radius) }
        }
        .frame(minWidth: 420, minHeight: 240)
    }
}

#Preview("Circle by Radius") {
    CircleRadiusSheet(radius: .constant(2), centerName: "A", unit: "in") { _ in }
}
