// Units settings pane: length unit, angle unit and decimal places.

import SwiftUI

struct SettingsUnitsTab: View {
    @Binding var settings: CanvasSettings

    var body: some View {
        Form {
            Section {
                Picker("Length unit", selection: $settings.lengthUnit) {
                    ForEach(LengthUnit.allCases) { unit in
                        Text(verbatim: unit.name).tag(unit)
                    }
                }
                .pickerStyle(.menu)

                Picker("Angle unit", selection: $settings.angleUnit) {
                    ForEach(AngleUnit.allCases) { unit in
                        Text(verbatim: unit.name).tag(unit)
                    }
                }
                .pickerStyle(.menu)

                Picker("Decimal places", selection: $settings.precision) {
                    ForEach(0...5, id: \.self) { places in
                        Text("\(places)").tag(places)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("Unit System")
            } footer: {
                Text("These settings apply to the active sketch and become the defaults for new sketches.")
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }
}

#Preview("Units settings") {
    @Previewable @State var settings = CanvasSettings()
    SettingsUnitsTab(settings: $settings)
        .frame(width: 500, height: 430)
}
