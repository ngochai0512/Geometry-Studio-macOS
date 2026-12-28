// Inspector styling: colour, line, point, fill and arc style pickers.

import SwiftUI

extension InspectorView {

    @ViewBuilder
    var stylingSection: some View {
        if !model.selection.isEmpty {
            Section("Style") {
                colorRow
                LabeledContent("Line") {
                    Picker("Line", selection: lineWidthBinding) {
                        ForEach(LineWeight.allCases) { weight in
                            Text(verbatim: weight.title).tag(weight.width)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                LabeledContent("Dash") {
                    Picker("Dash", selection: dashBinding) {
                        ForEach(DashStyle.allCases) { style in
                            Text(verbatim: style.name).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                if anySelectedIsPoint {
                    LabeledContent("Point") {
                        Picker("Point", selection: pointShapeBinding) {
                            ForEach(PointShape.allCases) { shape in
                                Text(verbatim: shape.name).tag(shape)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    LabeledContent("Size") {
                        Picker("Size", selection: pointSizeBinding) {
                            Text("Default").tag(5.5)
                            Text("Dot").tag(3.0)
                            Text("Small").tag(4.5)
                            Text("Medium").tag(6.0)
                            Text("Large").tag(8.0)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }
                if anySelectedIsSegment {
                    LabeledContent("Ticks") {
                        Picker("Ticks", selection: tickCountBinding) {
                            Text("None").tag(0)
                            Text("One").tag(1)
                            Text("Two").tag(2)
                            Text("Three").tag(3)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }
                if anySelectedIsAngle {
                    LabeledContent("Marker") {
                        Picker("Marker", selection: angleMarkerBinding) {
                            ForEach(AngleMarkerStyle.allCases) { style in
                                Text(verbatim: style.title).tag(style)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }
                if anySelectedIsRegion || anySelectedIsArc {
                    LabeledContent("Fill") {
                        Slider(value: fillBinding, in: 0...0.4)
                            .labelsHidden()
                    }
                }
                if anySelectedIsArc {
                    LabeledContent("Arc fill") {
                        Picker("Arc fill", selection: arcFillBinding) {
                            ForEach(ArcFill.allCases) { fill in
                                Text(verbatim: fill.title).tag(fill)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }
            }
        }
    }

    private var colorRow: some View {
        LabeledContent("Color") {
            HStack(spacing: 8) {
                Menu {
                    ForEach(RGBA.palette, id: \.0) { name, color in
                        Button(name) {
                            applyToSelection(Strings.Undo.changeColor) { object in
                                object.style.color = color
                            }
                        }
                    }
                } label: {
                    Label("Palette", systemImage: "paintpalette")
                        .labelStyle(.iconOnly)
                }
                .help("Palette")
                .accessibilityLabel("Palette")

                ColorPicker("Color", selection: colorBinding)
                    .labelsHidden()
            }
        }
    }
}

