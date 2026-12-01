// The inspector panel frame, tabs and layer list.

import SwiftUI
import AppKit

/// The right-hand inspector: one persistent panel with the selected object's
/// details above the layer list. Canvas settings live in Settings and the grid
/// menu; marks live next to the transform actions.
struct InspectorView: View {
    @Bindable var model: SketchModel
    @State var browserQuery = ""
    @State var browserFilter: ObjectBrowserFilter = .all
    @State private var collapsedGroups: Set<String> = []

    /// Creates the inspector for one sketch model, bound so its controls write
    /// to the same object the canvas reads.
    init(model: SketchModel) {
        _model = Bindable(wrappedValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(16)

            Divider()

            List(selection: objectSelection) {
                objectSection
                numericSection
                actionsSection
                animationSection
                stylingSection
                layersSection
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Inspector")
                .font(.title3.weight(.semibold))
            Text("\(model.objects.filter(\.visible).count) objects")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Binds whether a Layers group is expanded, recording the choice as a
    /// collapsed title so a group starts open.
    func expandedGroup(_ title: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedGroups.contains(title) },
            set: { isExpanded in
                if isExpanded {
                    collapsedGroups.remove(title)
                } else {
                    collapsedGroups.insert(title)
                }
            }
        )
    }
}

#Preview("Inspector") {
    InspectorView(model: SketchModel.sample())
        .frame(width: 320, height: 720)
}
