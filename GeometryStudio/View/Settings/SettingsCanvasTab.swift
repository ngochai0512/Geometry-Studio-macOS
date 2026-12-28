// Canvas settings pane: background, grid, axes, snapping, labels and tracing.

import AppKit
import SwiftUI

struct SettingsCanvasTab: View {
    @Binding var settings: CanvasSettings

    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: themeBinding) {
                    ForEach(CanvasTheme.allCases) { theme in
                        Text(verbatim: theme.title).tag(theme)
                    }
                }
                .pickerStyle(.menu)
                backgroundControl
            } header: {
                Text("Background")
            } footer: {
                Text("A dark background switches ink, labels, cards and halos to their light tokens automatically.")
            }

            Section {
                Toggle("Show grid", isOn: $settings.grid)
                if settings.grid {
                    Picker("Grid style", selection: $settings.gridType) {
                        ForEach(GridType.allCases) { type in
                            Text(verbatim: type.title).tag(type)
                        }
                    }
                    .pickerStyle(.menu)
                    LabeledContent("Grid color") {
                        palettePicker(title: "Grid color", selection: $settings.gridColor)
                    }
                    Toggle("Bold grid", isOn: $settings.gridBold)
                }
            } header: {
                Text("Grid")
            }

            Section {
                Toggle("Show axes", isOn: $settings.axes)
                if settings.axes {
                    Toggle("Axes numbers", isOn: $settings.axesLabels)
                    Toggle("Show ticks", isOn: $settings.axesTicks)
                    Toggle("Show arrows", isOn: $settings.axesArrows)
                    LabeledContent("Label style") {
                        Picker("Label style", selection: $settings.axesLabelStyle) {
                            ForEach(AxisLabelStyle.presets, id: \.self) { style in
                                Text(verbatim: style.title).tag(style)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }
            } header: {
                Text("Axes")
            }

            Section {
                Toggle("Snap to points", isOn: $settings.snapToPoints)
                Toggle("Snap to intersections", isOn: $settings.snapToIntersections)
                Toggle("Snap points to grid", isOn: $settings.snap)
                Toggle("Smart guides", isOn: $settings.smartGuides)
                LabeledContent("Angle snap") {
                    Picker("Angle snap", selection: $settings.angleSnap) {
                        ForEach(CanvasSettings.angleSnapChoices, id: \.self) { angle in
                            Text(verbatim: angleSnapTitle(angle)).tag(angle)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                Toggle("Show labels", isOn: $settings.showLabels)
                Toggle("Show lengths", isOn: $settings.showLengths)
            } header: {
                Text("Canvas")
            } footer: {
                Text("These settings apply to the active sketch and become the defaults for new sketches.")
            }

            Section {
                Toggle("Fade old samples", isOn: $settings.traceFade)
                LabeledContent("Trace length") {
                    HStack {
                        Slider(value: traceLengthBinding, in: 100...3000, step: 100)
                        Text("\(settings.traceLength)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Tracing")
            } footer: {
                Text("A trace keeps this many recent samples; with fading on, older samples fade toward the tail.")
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    /// The trace-length slider works in whole samples.
    private var traceLengthBinding: Binding<Double> {
        Binding(
            get: { Double(settings.traceLength) },
            set: { settings.traceLength = Int($0.rounded()) }
        )
    }

    /// Labels one angle-snap choice: zero reads as off, anything else as whole degrees.
    private func angleSnapTitle(_ value: Double) -> String {
        value == 0 ? String(localized: "Off") : "\(Int(value))°"
    }

    private var themeBinding: Binding<CanvasTheme> {
        Binding(
            get: { settings.theme },
            set: { theme in
                var updated = settings
                updated.theme = theme
                switch theme {
                case .light, .dark:
                    updated.backgroundColor = theme.background
                case .paper:
                    updated.backgroundColor = updated.paperBackground
                case .custom:
                    updated.backgroundColor = updated.customBackground
                case .automatic:
                    break
                }
                settings = updated
            }
        )
    }

    /// Builds a menu over the neutral grid palette, each row showing a colour
    /// swatch and its name, for the grid colour picker.
    private func palettePicker(title: LocalizedStringKey,
                               selection: Binding<RGBA>) -> some View {
        Picker(title, selection: selection) {
            ForEach(RGBA.gridPalette, id: \.0) { name, color in
                HStack(spacing: 6) {
                    Circle()
                        .fill(color.color)
                        .frame(width: 10, height: 10)
                    Text(verbatim: name)
                }
                .tag(color)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
    }

    /// The background control only appears where the user can change it: a
    /// fixed preset hides it, Custom shows the colour well, Paper shows tints.
    @ViewBuilder
    private var backgroundControl: some View {
        switch settings.theme {
        case .automatic:
            Text("Follows the system appearance.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .light, .dark:
            Text("This theme has a fixed background.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .custom:
            ColorPicker("Background colour", selection: backgroundColorBinding)
        case .paper:
            LabeledContent("Paper") {
                HStack(spacing: 8) {
                    ForEach(CanvasTheme.paperTints, id: \.0) { name, colour in
                        paperSwatch(name: name, colour: colour)
                    }
                }
            }
        }
    }

    /// Draws one paper tint as a 20 pt swatch, ringed at 2 pt in the accent colour
    /// when selected and 1 pt in secondary otherwise.
    private func paperSwatch(name: String, colour: RGBA) -> some View {
        let selected = settings.backgroundColor == colour
        return Button {
            applyPaperTint(colour)
        } label: {
            Circle()
                .fill(colour.color)
                .frame(width: 20, height: 20)
                .overlay {
                    Circle()
                        .stroke(selected ? Color.accentColor
                                : Color.secondary.opacity(0.35),
                                lineWidth: selected ? 2 : 1)
                }
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(selected ? "\(name), selected" : name)
    }

    /// Switches the canvas to the paper theme with the chosen tint, stored as both
    /// the paper background and the live background colour.
    private func applyPaperTint(_ tint: RGBA) {
        var updated = settings
        updated.theme = .paper
        updated.paperBackground = tint
        updated.backgroundColor = tint
        settings = updated
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: { settings.backgroundColor.color },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? .white
                let colour = RGBA(Double(ns.redComponent),
                                  Double(ns.greenComponent),
                                  Double(ns.blueComponent),
                                  Double(ns.alphaComponent))
                var updated = settings
                updated.theme = .custom
                updated.customBackground = colour
                updated.backgroundColor = colour
                settings = updated
            }
        )
    }
}

#Preview("Canvas settings") {
    @Previewable @State var settings = CanvasSettings()
    SettingsCanvasTab(settings: $settings)
        .frame(width: 500, height: 520)
}
