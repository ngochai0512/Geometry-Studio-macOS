// Inspector sections: layers, style, geometry and measurements.

import SwiftUI

/// The object browser's kind filter.
enum ObjectBrowserFilter: String, CaseIterable, Identifiable {
    case all
    case points
    case paths
    case regions
    case measures
    case hidden
    case locked

    var id: String {
        rawValue
    }

    /// The localized name shown in the Layers filter menu.
    var title: String {
        switch self {
        case .all:
            return String(localized: "All")
        case .points:
            return String(localized: "Points")
        case .paths:
            return String(localized: "Paths")
        case .regions:
            return String(localized: "Regions")
        case .measures:
            return String(localized: "Measures & Text")
        case .hidden:
            return String(localized: "Hidden")
        case .locked:
            return String(localized: "Locked")
        }
    }
}

// Inspector sections. The computed properties are internal because
// `InspectorView.body` composes them; helpers that stay in this file are
// private.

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
                            Text(verbatim: objectName.isEmpty ? type : objectName)
                                .font(.callout.weight(.semibold))
                        }
                        if definitionRepeatsHeader {
                            if !objectName.isEmpty {
                                Text(verbatim: type)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text(verbatim: definition)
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
                if case .graph(let feature) = object.kind {
                    graphControls(id, feature: feature)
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
            LabeledContent("From") {
                TextField("From", value: graphFromBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
            LabeledContent("To") {
                TextField("To", value: graphToBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
        case .tangent:
            LabeledContent("At x") {
                TextField("x", value: graphTangentXBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
        case .table:
            LabeledContent("From") {
                TextField("From", value: graphFromBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
            LabeledContent("To") {
                TextField("To", value: graphToBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
            LabeledContent("Step") {
                TextField("Step", value: graphStepBinding(id), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 64)
            }
        }
    }

    @ViewBuilder
    var actionsSection: some View {
        if !model.selection.isEmpty {
            Section("Actions") {
                // One grid keeps every direct action the same size and weight;
                // the two menus sit below as full-width rows.
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 6) {
                    actionButton("Hide", "eye.slash") {
                        model.hideSelection()
                    }
                    actionButton("Labels", "textformat.abc") {
                        model.toggleLabels(for: model.selection)
                    }
                    actionButton("Duplicate", "plus.square.on.square") {
                        model.duplicateSelection()
                    }
                    actionButton(lockLabel, selectionIsLocked ? "lock.open" : "lock") {
                        model.toggleLockSelection()
                    }
                    actionButton("Front", "chevron.up.square") {
                        model.bringSelectionToFront()
                    }
                    actionButton("Back", "chevron.down.square") {
                        model.sendSelectionToBack()
                    }
                    actionButton(model.selectionIsSingleGroup ? "Ungroup" : "Group",
                                 "square.on.square.dashed") {
                        if model.selectionIsSingleGroup {
                            model.ungroupSelection()
                        } else {
                            model.groupSelection()
                        }
                    }
                    .disabled(!model.canGroupSelection && !model.canUngroupSelection)
                    .help("Group the selection as one, or ungroup it")
                    actionButton("Delete", "trash", role: .destructive) {
                        model.deleteSelection()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()

                Menu {
                    Button("Reflect") { model.reflectSelection() }
                    Button("Rotate") { model.rotateSelection() }
                    Button("Dilate") { model.dilateSelection() }
                    Button("Translate") { model.translateSelection() }
                    Divider()
                    Button("Mark Mirror") { model.markMirror() }
                    Button("Mark Center") { model.markCenter() }
                    Button("Mark Angle") { model.markAngle() }
                    Button("Mark Ratio") { model.markRatio() }
                    Button("Mark Vector") { model.markVector() }
                    Divider()
                    Button("Clear Marks") { model.clearMarks() }
                } label: {
                    Label("Transform Selection", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()

                Menu {
                    Text("Mirror: \(model.markName(model.marks.mirror))")
                    Text("Center: \(model.markName(model.marks.center))")
                    Text("Angle: \(angleMarkName)")
                    Text("Ratio: \(ratioMarkName)")
                    Text("Vector: \(vectorMarkName)")
                    Divider()
                    Button("Clear Marks") { model.clearMarks() }
                        .disabled(model.marks.isEmpty)
                } label: {
                    Label("Marks", systemImage: "point.3.connected.trianglepath.dotted")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()
            }
        }
    }

    @ViewBuilder
    var animationSection: some View {
        if !model.selection.isEmpty {
            Section("Animation") {
                // Three labelled buttons share one row; equal widths and a small
                // scale floor keep every word visible at the narrowest width.
                HStack(spacing: 6) {
                    actionButton(model.animationPointID == nil ? "Animate" : "Pause",
                                 model.animationPointID == nil ? "play" : "pause") {
                        model.toggleAnimation()
                    }
                    actionButton("Step", "arrow.right.to.line") {
                        model.stepAnimation()
                    }
                    .disabled(model.animationPointID != nil || model.animatablePoint == nil)
                    actionButton(traceLabel,
                                 "point.topleft.down.to.point.bottomright.curvepath") {
                        model.toggleTrace()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .selectionDisabled()

                LabeledContent("Speed") {
                    Picker("Speed", selection: animationSpeedBinding) {
                        ForEach(AnimationMetrics.speedChoices, id: \.self) { speed in
                            Text(verbatim: AnimationMetrics.speedTitle(speed)).tag(speed)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                LabeledContent("Direction") {
                    Picker("Direction", selection: animationDirectionBinding) {
                        Text("Forward").tag(1.0)
                        Text("Reverse").tag(-1.0)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }
        }
    }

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

    @ViewBuilder
    var layersSection: some View {
        Section("Layers") {
            TextField("Search objects", text: $browserQuery)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search objects")
            // A bordered menu instead of a list-row picker: the row picker
            // rendered as bare text with no control affordance or chevron.
            HStack(spacing: 8) {
                Text("Filter")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                // The choices sit directly in the menu, ticked when active, so
                // clicking once shows every filter without a nested submenu.
                Menu {
                    ForEach(ObjectBrowserFilter.allCases) { filter in
                        Button {
                            browserFilter = filter
                        } label: {
                            if filter == browserFilter {
                                Label {
                                    Text(verbatim: filter.title)
                                } icon: {
                                    Image(systemName: "checkmark")
                                }
                            } else {
                                Text(verbatim: filter.title)
                            }
                        }
                    }
                } label: {
                    Text(verbatim: browserFilter.title)
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .accessibilityLabel(Text(verbatim: String(localized: "Filter objects")))
                .help(Text(verbatim: String(localized: "Filter objects")))
            }
            if filteredObjects.isEmpty {
                Text("No objects match.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }

        ForEach(objectGroups, id: \.0) { title, objects in
            if !objects.isEmpty {
                DisclosureGroup(isExpanded: expandedGroup(title)) {
                    ForEach(objects.sorted(by: { $0.order < $1.order })) { object in
                        objectRow(object, detail: disambiguatingDetail(for: object, in: objects))
                            .tag(object.id)
                    }
                } label: {
                    Text(verbatim: title)
                        .font(.caption.weight(.semibold))
                }
            }
        }
    }

    private var filteredObjects: [SketchObject] {
        var result = model.objects.filter(matchesBrowserFilter)
        let query = browserQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            result = result.filter {
                model.displayName(for: $0).localizedCaseInsensitiveContains(query)
                    || $0.label.localizedCaseInsensitiveContains(query)
            }
        }
        return result
    }

    /// Reports whether an object passes the current Layers filter. Paths mean
    /// lines or arcs; hidden and locked read visibility and the lock flag.
    private func matchesBrowserFilter(_ object: SketchObject) -> Bool {
        switch browserFilter {
        case .all:
            return true
        case .points:
            return object.isPointLike
        case .paths:
            return isLineObject(object) || isArcObject(object)
        case .regions:
            return isRegionObject(object)
        case .measures:
            return isMeasureObject(object)
        case .hidden:
            return !object.visible
        case .locked:
            return object.isLocked
        }
    }

    private var angleMarkName: String {
        guard let mark = model.marks.angle else {
            return "—"
        }
        return "\(model.markName(mark.a)) \(model.markName(mark.vertex)) \(model.markName(mark.c))"
    }

    private var ratioMarkName: String {
        guard let mark = model.marks.ratio else {
            return "—"
        }
        return "\(model.markName(mark.first)) / \(model.markName(mark.second))"
    }

    private var vectorMarkName: String {
        guard let mark = model.marks.vector else {
            return "—"
        }
        return "\(model.markName(mark.from)) → \(model.markName(mark.to))"
    }

    // MARK: - Row and section helpers

    /// The Layers groups with their localized titles, in display order.
    private var objectGroups: [(String, [SketchObject])] {
        [
            (String(localized: "Points"), filteredObjects.filter { $0.isPointLike }),
            (String(localized: "Lines"), filteredObjects.filter {
                isLineObject($0) && !isVectorObject($0) && !isConstructionObject($0)
                    && !isGraphObject($0)
            }),
            (String(localized: "Arcs"), filteredObjects.filter { isArcObject($0) }),
            (String(localized: "Circles & Regions"), filteredObjects.filter {
                isRegionObject($0) && !isGraphObject($0)
            }),
            (String(localized: "Vectors & Constructions"), filteredObjects.filter {
                isVectorObject($0) || isConstructionObject($0)
            }),
            (String(localized: "Graph"), filteredObjects.filter {
                isGraphObject($0) || isCoordinateObject($0)
            }),
            (String(localized: "Images & Loci"), filteredObjects.filter {
                isTransformedObject($0) || isLocusObject($0)
            }),
            (String(localized: "Parameters"), filteredObjects.filter { isParameterObject($0) }),
            (String(localized: "Measures & Text"), filteredObjects.filter { isMeasureObject($0) })
        ]
    }

    /// Returns the object's construction description when another row in the
    /// same group shares its display name, so two "Perpendicular" rows can be
    /// told apart; nil when the name is already unique or the definition adds
    /// nothing.
    private func disambiguatingDetail(for object: SketchObject, in group: [SketchObject]) -> String? {
        let name = model.displayName(for: object)
        guard group.filter({ model.displayName(for: $0) == name }).count > 1 else {
            return nil
        }
        let definition = model.definition(for: object)
        return definition == name ? nil : definition
    }

    private var traceLabel: LocalizedStringKey {
        !model.selection.isEmpty && model.selection.allSatisfy { model.tracedIDs.contains($0) }
            ? "Untrace" : "Trace"
    }

    private var selectionIsLocked: Bool {
        !model.selection.isEmpty && model.selectedObjects.allSatisfy(\.isLocked)
    }

    private var lockLabel: LocalizedStringKey {
        selectionIsLocked ? "Unlock" : "Lock"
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

    /// Builds one Layers row: icon, name, an optional construction detail when
    /// the name is shared, and the hidden or locked badge, with a context menu
    /// of the common actions for that object.
    private func objectRow(_ object: SketchObject, detail: String?) -> some View {
        HStack(spacing: 7) {
            Image(systemName: model.symbol(for: object))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: model.displayName(for: object))
                    .foregroundStyle(object.visible ? .primary : .secondary)
                    .lineLimit(1)
                if let detail {
                    Text(verbatim: detail)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 4)
            if object.isLocked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Locked")
            }
            if !object.visible {
                Image(systemName: "eye.slash")
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Hidden")
            }
        }
        .contextMenu {
            Button(object.isLocked ? "Unlock" : "Lock") {
                selectForRow(object.id)
                model.toggleLockSelection()
            }
            Button("Bring to Front") {
                selectForRow(object.id)
                model.bringSelectionToFront()
            }
            Button("Send to Back") {
                selectForRow(object.id)
                model.sendSelectionToBack()
            }
            Divider()
            Button("Duplicate") {
                selectForRow(object.id)
                model.duplicateSelection()
            }
            Button("Delete", role: .destructive) {
                selectForRow(object.id)
                model.deleteSelection()
            }
        }
    }

    /// Builds a leading-aligned button with a symbol and a short label that
    /// shrinks to 75% instead of truncating in the narrow inspector.
    private func actionButton(_ title: LocalizedStringKey, _ symbol: String,
                              role: ButtonRole? = nil,
                              action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: symbol)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Selects the row's object when a context action targets it, leaving an
    /// existing multi-selection that already holds the id alone.
    private func selectForRow(_ id: UUID) {
        if !model.selection.contains(id) {
            model.select(id)
        }
    }

}

/// The sample with point A selected, so each section has an object to show.
@MainActor
private func sectionsPreviewModel() -> SketchModel {
    let model = SketchModel.sample()
    if let a = model.objects.first(where: { $0.label == "A" }) {
        model.select(a.id)
    }
    return model
}

#Preview("Inspector sections") {
    let model = sectionsPreviewModel()
    List {
        InspectorView(model: model).objectSection
        InspectorView(model: model).numericSection
        InspectorView(model: model).stylingSection
        InspectorView(model: model).layersSection
    }
    .listStyle(.sidebar)
    .frame(width: 320, height: 640)
}
