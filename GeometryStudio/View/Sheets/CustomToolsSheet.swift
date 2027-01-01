// The custom tools sheet: save a construction as a reusable tool and apply it.

import SwiftUI

/// Manages saved construction tools: name a selection, save it, then apply it.
struct CustomToolsSheet: View {
    @Bindable var model: SketchModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    /// Creates the toolbox for one sketch model.
    init(model: SketchModel) {
        _model = Bindable(wrappedValue: model)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Tool name", text: $name)
                        .textFieldStyle(.roundedBorder)
                    Button("Save Selection as Tool") {
                        if model.createCustomTool(named: trimmedName) {
                            name = ""
                        }
                    }
                    .disabled(!model.canCreateCustomTool || trimmedName.isEmpty)
                } header: {
                    Label("Save a Tool", systemImage: "hammer")
                } footer: {
                    Text("Select the construction you want to reuse; its free points become the tool's inputs. Apply it by selecting one point per input.")
                    if !model.canCreateCustomTool, !trimmedName.isEmpty {
                        Text("Select a construction with at least one free point and one step")
                            .foregroundStyle(.orange)
                    }
                }

                Section("Tools") {
                    if model.customTools.isEmpty {
                        Text("No saved tools yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.customTools) { tool in
                            toolRow(tool)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Group {
                    if model.customTools.count == 1 {
                        Text("1 tool")
                    } else {
                        Text("\(model.customTools.count) tools")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 480, minHeight: 420)
    }

    /// One toolbox row: name, inputs, and Apply/Delete.
    @ViewBuilder
    private func toolRow(_ tool: CustomTool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: tool.name)
                    .font(.headline)
                Text(verbatim: inputSummary(tool))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apply") {
                if model.applyCustomTool(tool.id) {
                    dismiss()
                }
            }
            .disabled(!model.canApplyCustomTool(tool))
            .help(model.canApplyCustomTool(tool)
                  ? "Apply this tool to the selected points"
                  : "Select one point for each tool input")
            Button(role: .destructive) {
                model.deleteCustomTool(tool.id)
            } label: {
                Image(systemName: "trash")
            }
            .accessibilityLabel("Delete \(tool.name)")
            .help("Delete this tool")
        }
    }

    /// "2 inputs: A, B", or just the count when no input has a name.
    private func inputSummary(_ tool: CustomTool) -> String {
        let names = tool.inputs.map(\.name).joined(separator: ", ")
        let count = tool.inputs.count
        let summary = count == 1
            ? String(format: String(localized: "%lld input"), count)
            : String(format: String(localized: "%lld inputs"), count)
        return names.isEmpty ? summary : "\(summary): \(names)"
    }
}

#Preview("Custom Tools") {
    CustomToolsSheet(model: SketchModel.sample())
        .frame(width: 520, height: 460)
}
