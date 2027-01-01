// Inspector sections: the selection header, geometry and measurement editors.

import SwiftUI

// Inspector sections. The computed properties are internal because
// `InspectorView.body` composes them; helpers are private to their file.

extension InspectorView {

    @ViewBuilder
    var objectSection: some View {
        Section("Selection") {
            if model.selection.count == 1, let id = model.selection.first, let object = model.objectByID(id) {
                let objectName = model.shortName(for: object)
                let type = typeDescription(object)
                let definition = model.headerDefinition(for: object)
                // Segments, rays, lines and polygons have no definition beyond
                // their kind and name, so that line would only repeat the header.
                let definitionRepeatsHeader: Bool = {
                    switch object.kind {
                    case .segment, .ray, .line, .polygon:
                        return true
                    default:
                        return definition == type || definition == "\(type) \(objectName)"
                    }
                }()
                // The title an unlabelled object shows is its kind; compare
                // against that displayed title so a fallback never repeats it.
                let titleText: String = {
                    if needsLabel(object) {
                        return object.label.isEmpty ? type : object.label
                    }
                    return objectName.isEmpty ? type : objectName
                }()
                let subtitleText: String? = {
                    let candidate: String
                    if definitionRepeatsHeader {
                        guard !objectName.isEmpty else {
                            return nil
                        }
                        candidate = type
                    } else {
                        candidate = definition
                    }
                    let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty || candidate == titleText ? nil : candidate
                }()
                HStack(spacing: 8) {
                    Image(systemName: model.symbol(for: object))
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 1) {
                        if needsLabel(object) {
                            // The header is the rename field for every labelled
                            // object, so the separate Label row is gone.
                            TextField(type, text: labelBinding(id))
                                .textFieldStyle(.plain)
                                .font(.callout.weight(.semibold))
                                .frame(minWidth: 48, maxWidth: 180, alignment: .leading)
                                .help("Math: ^{2}, _{1}, \\alpha, \\overline{AB}, \\widehat{AB}")
                        } else {
                            Text(verbatim: titleText)
                                .font(.callout.weight(.semibold))
                        }
                        if let subtitleText {
                            Text(verbatim: subtitleText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }

                if case .caption = object.kind {
                    TextField("Text", text: captionBinding(id), axis: .vertical)
                        .lineLimit(2...5)
                        .font(.subheadline)
                }

                let measurement = model.evaluated(id).text
                if let measurement, !measurement.isEmpty, isMeasurement(object) {
                    Text(verbatim: measurement)
                        .font(.system(.callout, design: .rounded, weight: .medium))
                        .textSelection(.enabled)
                }

                if case .parameter(_, let minimum, let maximum) = object.kind {
                    parameterControls(id, minimum: minimum, maximum: maximum)
                }
                if case .coordinateSystem(_, _, _, let unit) = object.kind {
                    coordinateControls(id, unit: unit)
                }
                if case .functionPlot = object.kind {
                    expressionRow(id)
                }
                if case .calculation = object.kind {
                    expressionRow(id)
                }
                if case .graph(let feature) = object.kind {
                    expressionRow(id)
                    graphControls(id, feature: feature)
                }
                if case .transformed(_, let spec) = object.kind {
                    transformControls(id, spec: spec)
                }
                if case .locus = object.kind {
                    locusControls(id)
                }
            } else if model.selection.count > 1 {
                Text(verbatim: model.selectionIsSingleGroup
                     ? String(localized: "Group")
                     : String(format: String(localized: "%lld objects selected"),
                              model.selection.count))
                    .font(.callout.weight(.medium))
                Text(verbatim: model.selectionIsSingleGroup
                     ? String(format: String(localized: "%lld objects select and move as one."),
                              model.selection.count)
                     : String(localized: "Change their colour, line style or visibility together, or use Construct to build from them."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Nothing selected")
                    .font(.callout.weight(.medium))
            }
        }
    }

    @ViewBuilder
    var numericSection: some View {
        if model.selection.count == 1, let id = model.selection.first,
           let object = model.objectByID(id) {
            if case .freePoint = object.kind {
                Section("Position") {
                    coordinateField("x", pointXBinding(id))
                    coordinateField("y", pointYBinding(id))
                }
            } else if case .circleRadius = object.kind {
                Section("Geometry") {
                    lengthField("Radius", circleRadiusBinding(id))
                }
            } else if case .segment = object.kind, segmentLengthEditable(id),
                      model.settings.showLengths {
                Section("Geometry") {
                    lengthField("Length", segmentLengthBinding(id))
                }
            } else if case .angle = object.kind, angleEditable(id) {
                Section("Geometry") {
                    LabeledContent("Angle") {
                        HStack(spacing: 6) {
                            TextField("Angle", value: angleBinding(id), format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(minWidth: 72)
                            Text(verbatim: model.settings.angleUnit == .radians
                                 ? String(localized: "rad")
                                 : "°")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    /// Builds a labelled number field for a length with its unit after it,
    /// keeping a 72-point minimum so the digits stay visible.
    private func lengthField(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: value, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 72)
                Text(verbatim: model.settings.lengthUnit.short)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Builds a labelled coordinate field with no unit suffix: a coordinate
    /// pair is dimensionless on screen even though it is stored in the canvas
    /// unit.
    private func coordinateField(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 72)
        }
    }

    /// Builds a parameter's value slider and its minimum and maximum fields.
    /// The slider spans the stored bounds in either order.
    @ViewBuilder
    private func parameterControls(_ id: UUID, minimum: Double, maximum: Double) -> some View {
        LabeledContent("Value") {
            Slider(value: parameterValueBinding(id),
                   in: min(minimum, maximum)...max(minimum, maximum))
        }
        LabeledContent("Range") {
            HStack(spacing: 6) {
                TextField("Min", value: parameterMinimumBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
                Text("to")
                    .foregroundStyle(.secondary)
                TextField("Max", value: parameterMaximumBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
        }
    }

    /// Builds a coordinate system's kind, unit and step controls. The step is
    /// typed in the chosen unit, whose short name follows the field.
    @ViewBuilder
    private func coordinateControls(_ id: UUID, unit: LengthUnit) -> some View {
        LabeledContent("Type") {
            Picker("Type", selection: coordinateKindBinding(id)) {
                ForEach(CoordinateKind.allCases) { kind in
                    Text(verbatim: kind.title).tag(kind)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
        LabeledContent("Unit") {
            Picker("Unit", selection: coordinateUnitBinding(id)) {
                ForEach(LengthUnit.allCases) { unit in
                    Text(verbatim: unit.name).tag(unit)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
        LabeledContent("Step") {
            HStack(spacing: 6) {
                TextField("Step", value: coordinateStepBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
                Text(verbatim: unit.short)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Builds the numeric fields for a graph feature: a from/to range for
    /// integrals, that range plus a step for tables, and an x for tangents.
    /// Derivatives take none.
    @ViewBuilder
    private func graphControls(_ id: UUID, feature: GraphFeature) -> some View {
        switch feature {
        case .derivative:
            EmptyView()
        case .integral:
            graphField("From", field: "From", value: graphFromBinding(id))
            graphField("To", field: "To", value: graphToBinding(id))
        case .tangent:
            graphField("At x", field: "x", value: graphTangentXBinding(id))
        case .table:
            graphField("From", field: "From", value: graphFromBinding(id))
            graphField("To", field: "To", value: graphToBinding(id))
            graphField("Step", field: "Step", value: graphStepBinding(id))
        }
    }

    /// Editable source expression for function plots, calculations and graph
    /// features; invalid text is rejected by the binding.
    private func expressionRow(_ id: UUID) -> some View {
        LabeledContent("Source Expression") {
            TextField("Source Expression", text: sourceExpressionBinding(id))
                .textFieldStyle(.roundedBorder)
                .font(.system(.caption, design: .monospaced))
                .frame(minWidth: 120)
        }
    }

    /// Editable transform parameters for a transformed image.
    @ViewBuilder
    private func transformControls(_ id: UUID, spec: TransformSpec) -> some View {
        switch spec.kind {
        case .reflect:
            EmptyView()
        case .rotate:
            graphField("Angle", field: "Angle",
                       value: transformParameterBinding(id, field: "angle"))
        case .dilate:
            graphField("Factor", field: "Factor",
                       value: transformParameterBinding(id, field: "factor"))
        case .translate:
            graphField("dx", field: "dx",
                       value: transformParameterBinding(id, field: "dx"))
            graphField("dy", field: "dy",
                       value: transformParameterBinding(id, field: "dy"))
        }
    }

    /// Shows and edits the locus driver's path parameter.
    private func locusControls(_ id: UUID) -> some View {
        graphField("Driver parameter", field: "Parameter",
                   value: locusParameterBinding(id))
    }

    /// One labelled numeric field for a graph feature's range or step.
    private func graphField(_ title: LocalizedStringKey, field: LocalizedStringKey,
                            value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(field, value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 64)
        }
    }
}

#Preview("Inspector sections") {
    let model = selectedPointPreviewModel()
    List {
        InspectorView(model: model).objectSection
        InspectorView(model: model).numericSection
        InspectorView(model: model).stylingSection
        InspectorView(model: model).layersSection
    }
    .listStyle(.sidebar)
    .frame(width: 320, height: 640)
}
