// Inspector layers: the searchable object browser, its filters and rows.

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

extension InspectorView {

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

    /// Builds one Layers row: icon, name, an optional construction detail when
    /// the name is shared, and the hidden or locked badge, with a context menu
    /// of the common actions for that object.
    private func objectRow(_ object: SketchObject, detail: String?) -> some View {
        HStack(spacing: 7) {
            Image(systemName: model.symbol(for: object))
            VStack(alignment: .leading, spacing: 1) {
                if renamingRowID == object.id {
                    TextField("Name", text: $renameDraft)
                        .textFieldStyle(.plain)
                        .lineLimit(1)
                        .onSubmit { commitRowRename(object.id) }
                        .onExitCommand { renamingRowID = nil }
                } else {
                    Text(verbatim: model.displayName(for: object))
                        .foregroundStyle(object.visible ? .primary : .secondary)
                        .lineLimit(1)
                }
                if let detail {
                    Text(verbatim: detail)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 4)
            if object.visible {
                Button {
                    model.hideObject(object.id)
                } label: {
                    Image(systemName: "eye.slash")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .disabled(object.isLocked)
                .accessibilityLabel("Hide")
                .help("Hide")
            } else {
                Image(systemName: "eye.slash")
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Hidden")
            }
            if object.isLocked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Locked")
            }
        }
        .contextMenu {
            if object.visible {
                Button("Hide") {
                    model.hideObject(object.id)
                }
                .disabled(object.isLocked)
            }
            Button("Rename…") {
                renamingRowID = object.id
                renameDraft = model.displayName(for: object)
            }
            Button(object.isLocked ? "Unlock" : "Lock") {
                selectForRow(object.id)
                model.toggleLockSelection()
            }
            Button(model.selectionIsSingleGroup ? "Ungroup" : "Group") {
                selectForRow(object.id)
                if model.selectionIsSingleGroup {
                    model.ungroupSelection()
                } else {
                    model.groupSelection()
                }
            }
            .disabled(!model.canGroupSelection && !model.canUngroupSelection)
            Divider()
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

    /// Writes an inline row rename and closes the field.
    private func commitRowRename(_ id: UUID) {
        let text = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        renamingRowID = nil
        guard !text.isEmpty else {
            return
        }
        model.setLabelText(id, text)
    }

    /// Selects the row's object when a context action targets it, leaving an
    /// existing multi-selection that already holds the id alone.
    private func selectForRow(_ id: UUID) {
        if !model.selection.contains(id) {
            model.select(id)
        }
    }
}

