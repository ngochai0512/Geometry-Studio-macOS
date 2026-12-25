// The Add Text sheet: caption entry with live measurement tokens.

import SwiftUI

struct AddTextSheet: View {
    @Binding var text: String
    var insertableNames: [String] = []
    var onAdd: (String) -> Void

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Caption", text: $text, axis: .vertical)
                        .lineLimit(4...8)
                        .accessibilityLabel("Caption")
                    Menu("Insert Value") {
                        ForEach(insertableNames, id: \.self) { name in
                            Button(name) {
                                if !text.isEmpty, !text.hasSuffix(" ") {
                                    text += " "
                                }
                                text += "{{\(name)}}"
                            }
                        }
                    }
                    .disabled(insertableNames.isEmpty)
                } header: {
                    Label("Add Text", systemImage: "textformat")
                } footer: {
                    Text("Captions are objects on the canvas. They can be selected, moved and styled just like geometry.")
                    Text("Insert Value writes a {{name}} token, so the embedded value stays live as the sketch changes.")
                }
            }
            .formStyle(.grouped)

            SheetFooter("Add", isEnabled: !trimmedText.isEmpty) { onAdd(trimmedText) }
        }
        .frame(minWidth: 420, minHeight: 240)
    }
}

#Preview("Add Text") {
    AddTextSheet(text: .constant("Let ABC be a triangle."),
                 insertableNames: ["m AB", "Area ABCD"]) { _ in }
}
