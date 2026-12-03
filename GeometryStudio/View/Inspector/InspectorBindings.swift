// Inspector bindings, selection plumbing and undo-checkpointed style edits.

import SwiftUI
import AppKit

// Model plumbing for the inspector: kind predicates, display text, selection
// bindings and the shared undo-checkpointed style mutations.

extension InspectorView {

    // MARK: - Predicates and descriptions















    // MARK: - Object bindings













    // MARK: - Selection binding

    /// The layer list selects through a set; the model keeps click order so a
    /// construction sees the first picked object. Stay on the sketch tab while it
    /// applies: switching mid-update can crash SwiftUI.
    var objectSelection: Binding<Set<UUID>> {
        Binding(
            get: { Set(model.selection) },
            set: { newValue in
                let kept = model.selection.filter { newValue.contains($0) }
                let added = model.objects.map(\.id).filter { newValue.contains($0) && !kept.contains($0) }
                model.selection = model.expandedSelection(kept + added)
            }
        )
    }

    // MARK: - Animation binding

    var animationSpeedBinding: Binding<Double> {
        Binding(
            get: { model.animationSpeed },
            set: { model.animationSpeed = $0 }
        )
    }

    var animationDirectionBinding: Binding<Double> {
        Binding(
            get: { model.animationDirection >= 0 ? 1 : -1 },
            set: { model.animationDirection = $0 }
        )
    }

    // MARK: - Style bindings

    var lineWidthBinding: Binding<Double> {
        Binding(
            get: { model.selectedObjects.first?.style.lineWidth ?? 1.5 },
            set: { value in
                applyToSelection("Change Line Width", coalescing: "line-width") {
                    $0.style.lineWidth = value
                }
            }
        )
    }

    var dashBinding: Binding<DashStyle> {
        Binding(
            get: { model.selectedObjects.first?.style.dash ?? .solid },
            set: { value in
                applyToSelection("Change Dash") {
                    $0.style.dash = value
                }
            }
        )
    }

    var pointShapeBinding: Binding<PointShape> {
        Binding(
            get: { model.selectedObjects.first(where: { $0.isPointLike })?.style.pointShape ?? .filled },
            set: { value in
                applyToPointSelection("Change Point Shape") {
                    $0.style.pointShape = value
                }
            }
        )
    }

    var pointSizeBinding: Binding<Double> {
        Binding(
            get: { model.selectedObjects.first(where: { $0.isPointLike })?.style.pointSize ?? 5.5 },
            set: { value in
                applyToPointSelection("Change Point Size") {
                    $0.style.pointSize = value
                }
            }
        )
    }

    /// True when the selection holds a point whose marker shape can change.
    var anySelectedIsPoint: Bool {
        model.selectedObjects.contains(where: { $0.isPointLike })
    }

    /// Grouped checkbox state: on when the selection is one shared group.
    /// Turning it on groups the selection, turning it off ungroups it.
    var groupedBinding: Binding<Bool> {
        Binding(
            get: { model.selectionIsSingleGroup },
            set: { grouped in
                if grouped {
                    model.groupSelection()
                } else {
                    model.ungroupSelection()
                }
            }
        )
    }

    var tickCountBinding: Binding<Int> {
        Binding(
            get: { model.selectedObjects.first?.style.tickCount ?? 0 },
            set: { value in
                applyToSelection("Change Tick Marks") {
                    $0.style.tickCount = min(max(value, 0), 3)
                }
            }
        )
    }

    var angleMarkerBinding: Binding<AngleMarkerStyle> {
        Binding(
            get: { model.selectedObjects.first?.style.angleMarker ?? .arc },
            set: { value in
                applyToSelection("Change Angle Marker") {
                    $0.style.angleMarker = value
                }
            }
        )
    }

    var fillBinding: Binding<Double> {
        Binding(
            get: { model.selectedObjects.first?.style.fillOpacity ?? 0.1 },
            set: { value in
                applyToSelection("Change Fill", coalescing: "fill") {
                    $0.style.fillOpacity = value
                }
            }
        )
    }

    var arcFillBinding: Binding<ArcFill> {
        Binding(
            get: { model.selectedObjects.first?.arcFill ?? .none },
            set: { value in
                applyToSelection("Change Arc Fill") {
                    $0.arcFill = value
                }
            }
        )
    }

    var colorBinding: Binding<Color> {
        Binding(
            get: {
                let c = model.selectedObjects.first?.style.color ?? .ink
                return Color(red: c.r, green: c.g, blue: c.b)
            },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? .black
                let c = RGBA(Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent))
                applyToSelection("Change Color", coalescing: "colour") { $0.style.color = c }
            }
        )
    }

    var anySelectedIsRegion: Bool {
        model.selectedObjects.contains { isRegionObject($0) }
    }

    var anySelectedIsArc: Bool {
        model.selectedObjects.contains { isArcObject($0) }
    }

    var anySelectedIsSegment: Bool {
        model.selectedObjects.contains {
            if case .segment = $0.kind {
                return true
            }
            return false
        }
    }

    var anySelectedIsAngle: Bool {
        model.selectedObjects.contains {
            if case .angle = $0.kind {
                return true
            }
            return false
        }
    }

    // MARK: - Mutations

    /// Applies a style edit to every selected object as one undoable change.
    /// Opens a checkpoint under `name`, reusing `key` so repeated writes merge
    /// into one history entry.
    func applyToSelection(_ name: String, coalescing key: String? = nil,
                          _ change: (inout SketchObject) -> Void) {
        // Leave history untouched when nothing is selected.
        guard !model.selection.isEmpty else {
            return
        }
        // Open one checkpoint so the whole batch undoes in one step.
        model.checkpoint(name, coalescing: key)
        // Rewrite each selected object through its index.
        for id in model.selection {
            if let i = model.index(of: id) {
                change(&model.objects[i])
            }
        }
    }

    /// Applies a point-marker edit to the point-like members of the selection
    /// only, so changing a shape never writes a dormant style onto lines or
    /// regions. Non-point selections leave history untouched.
    func applyToPointSelection(_ name: String, coalescing key: String? = nil,
                               _ change: (inout SketchObject) -> Void) {
        let ids = model.selection.filter { id in
            model.objectByID(id)?.isPointLike == true
        }
        guard !ids.isEmpty else {
            return
        }
        model.checkpoint(name, coalescing: key)
        for id in ids {
            if let i = model.index(of: id) {
                change(&model.objects[i])
            }
        }
    }

    // MARK: - Numeric geometry

    var displayUnit: Double {
        max(model.settings.lengthUnit.perUnit, 1e-6)
    }










}
