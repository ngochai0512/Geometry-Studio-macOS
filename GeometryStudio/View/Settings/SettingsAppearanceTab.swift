// Appearance settings pane: default object colours and graph styling.

import AppKit
import SwiftUI

struct SettingsAppearanceTab: View {
    @Binding var appearance: AppearancePreferences

    var body: some View {
        Form {
            Section {
                ForEach(AppearanceFamily.allCases) { family in
                    LabeledContent(family.title) {
                        ColorPicker(family.title,
                                    selection: appearanceColorBinding(family))
                            .labelsHidden()
                            .accessibilityLabel(family.title)
                    }
                }
                LabeledContent("Point shape") {
                    Picker("Point shape", selection: $appearance.pointShape) {
                        ForEach(PointShape.allCases) { shape in
                            Text(verbatim: shape.name).tag(shape)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            } header: {
                Text("Default Object Colors")
            } footer: {
                Text("Applied to newly created objects. Existing objects keep their own colors and point shape.")
            }

            Section {
                LabeledContent("Thickness") {
                    Picker("Thickness", selection: $appearance.graphLineWidth) {
                        ForEach(LineWeight.allCases) { weight in
                            Text(verbatim: weight.title).tag(weight.width)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                LabeledContent("Style") {
                    Picker("Style", selection: $appearance.graphDash) {
                        ForEach(DashStyle.allCases) { dash in
                            Text(verbatim: dash.name).tag(dash)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            } header: {
                Text("Graphs")
            } footer: {
                Text("Applied to graphs in the open sketch and used for newly plotted ones. Each graph's own style can still be changed in the inspector.")
            }

            Section {
                Button("Restore Default Colors") {
                    appearance = AppearancePreferences()
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    /// Builds the colour picker binding for one object family.
    /// Reads the stored `RGBA` and writes the picked colour back as sRGB, falling
    /// back to black when the picker gives no sRGB form.
    private func appearanceColorBinding(_ family: AppearanceFamily) -> Binding<Color> {
        Binding(
            get: { appearance.color(for: family).color },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? .black
                var updated = appearance
                updated.setColor(RGBA(Double(ns.redComponent),
                                      Double(ns.greenComponent),
                                      Double(ns.blueComponent),
                                      Double(ns.alphaComponent)),
                                 for: family)
                appearance = updated
            }
        )
    }
}

#Preview("Appearance settings") {
    @Previewable @State var appearance = AppearancePreferences()
    SettingsAppearanceTab(appearance: $appearance)
        .frame(width: 500, height: 430)
}
