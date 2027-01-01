// Bindings for labels, parameters, graph ranges, coordinates and captions.

import SwiftUI
import AppKit

extension InspectorView {

    /// Binds one object's label text, opening a per-object undo checkpoint so
    /// typing merges into a single history entry. Legacy angle labels show and
    /// write without their old "m∠" prefix.
    func labelBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: {
                guard let object = model.objectByID(id) else {
                    return ""
                }
                if case .angle = object.kind {
                    return model.angleLabelText(object.label)
                }
                return object.label
            },
            set: { value in
                guard let i = model.index(of: id) else {
                    return
                }
                var cleaned = value
                if case .angle = model.objects[i].kind, cleaned.hasPrefix("m∠") {
                    cleaned = String(cleaned.dropFirst(2))
                }
                model.checkpoint(String(localized: "Edit Label"), coalescing: "label-\(id)")
                model.objects[i].label = cleaned
            }
        )
    }

    /// Binds a parameter's value, clamped to its range; a missing id reads as 0.
    func parameterValueBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                if let object = model.objectByID(id), case .parameter(let value, _, _) = object.kind {
                    return value
                }
                return 0
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .parameter(_, let minimum, let maximum) = model.objects[i].kind else {
                    return
                }
                model.checkpoint(String(localized: "Change Parameter"), coalescing: "parameter-\(id)")
                model.objects[i].kind = .parameter(value: min(max(value, minimum), maximum),
                                                   minimum: minimum, maximum: maximum)
            }
        )
    }

    /// Binds a parameter's lower bound, kept 1e-6 below the maximum, lifting
    /// the value to meet a raised floor.
    func parameterMinimumBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                if let object = model.objectByID(id), case .parameter(_, let minimum, _) = object.kind {
                    return minimum
                }
                return 0
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .parameter(let current, _, let maximum) = model.objects[i].kind else {
                    return
                }
                model.checkpoint(String(localized: "Change Parameter Range"))
                let minimum = min(value, maximum - 1e-6)
                model.objects[i].kind = .parameter(value: max(current, minimum),
                                                   minimum: minimum, maximum: maximum)
            }
        )
    }

    /// Binds a parameter's upper bound, kept 1e-6 above the minimum, pulling
    /// the value down to meet a lowered ceiling.
    func parameterMaximumBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                if let object = model.objectByID(id), case .parameter(_, _, let maximum) = object.kind {
                    return maximum
                }
                return 10
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .parameter(let current, let minimum, _) = model.objects[i].kind else {
                    return
                }
                model.checkpoint(String(localized: "Change Parameter Range"))
                let maximum = max(value, minimum + 1e-6)
                model.objects[i].kind = .parameter(value: min(current, maximum),
                                                   minimum: minimum, maximum: maximum)
            }
        )
    }

    /// Binds a coordinate system's kind, keeping origin, step and unit; a
    /// missing id reads as `.cartesian`.
    func coordinateKindBinding(_ id: UUID) -> Binding<CoordinateKind> {
        Binding(
            get: {
                if let object = model.objectByID(id),
                   case .coordinateSystem(let kind, _, _, _) = object.kind {
                    return kind
                }
                return .cartesian
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .coordinateSystem(_, let origin, let step, let unit) = model.objects[i].kind else {
                    return
                }
                model.checkpoint(String(localized: "Change Coordinate System"))
                model.objects[i].kind = .coordinateSystem(kind: value, origin: origin,
                                                          step: step, unit: unit)
            }
        )
    }

    /// Binds a coordinate system's unit, keeping kind, origin and step; a
    /// missing object reads as inches.
    func coordinateUnitBinding(_ id: UUID) -> Binding<LengthUnit> {
        Binding(
            get: {
                if let object = model.objectByID(id),
                   case .coordinateSystem(_, _, _, let unit) = object.kind {
                    return unit
                }
                return .inches
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .coordinateSystem(let kind, let origin, let step, _) = model.objects[i].kind else {
                    return
                }
                model.checkpoint(String(localized: "Change Coordinate Unit"))
                model.objects[i].kind = .coordinateSystem(kind: kind, origin: origin,
                                                          step: step, unit: value)
            }
        )
    }

    /// Binds a coordinate system's step in its chosen unit, converting to and
    /// from world distance by `perUnit`; non-finite or non-positive input is
    /// ignored.
    func coordinateStepBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                if let object = model.objectByID(id),
                   case .coordinateSystem(_, _, let step, let unit) = object.kind {
                    return step / max(unit.perUnit, 1e-6)
                }
                return 1
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .coordinateSystem(let kind, let origin, _, let unit) = model.objects[i].kind,
                      value.isFinite, value > 0 else {
                    return
                }
                model.checkpoint(String(localized: "Change Coordinate Step"), coalescing: "coordinate-step-\(id)")
                model.objects[i].kind = .coordinateSystem(kind: kind, origin: origin,
                                                          step: value * unit.perUnit, unit: unit)
            }
        )
    }

    /// Binds the x where a tangent touches its curve; non-finite input is
    /// ignored and the `graph-<id>` undo key merges typing.
    func graphTangentXBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                if let object = model.objectByID(id),
                   case .graph(.tangent(_, let x)) = object.kind {
                    return x
                }
                return 0
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .graph(.tangent(let source, _)) = model.objects[i].kind,
                      value.isFinite else {
                    return
                }
                model.checkpoint(String(localized: "Change Tangent"), coalescing: "graph-\(id)")
                model.objects[i].kind = .graph(.tangent(source, x: value))
            }
        )
    }

    /// Binds the lower bound of an integral range or value table; other graph
    /// kinds ignore the write, and the `graph-<id>` key merges edits.
    func graphFromBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id) else {
                    return 0
                }
                switch object.kind {
                case .graph(.integral(_, let from, _)):
                    return from
                case .graph(.table(_, let from, _, _)):
                    return from
                default:
                    return 0
                }
            },
            set: { value in
                guard let i = model.index(of: id), value.isFinite else {
                    return
                }
                switch model.objects[i].kind {
                case .graph(.integral(let source, _, let to)):
                    model.checkpoint(String(localized: "Change Integral Range"), coalescing: "graph-\(id)")
                    model.objects[i].kind = .graph(.integral(source, from: value, to: to))
                case .graph(.table(let source, _, let to, let step)):
                    model.checkpoint(String(localized: "Change Table Range"), coalescing: "graph-\(id)")
                    model.objects[i].kind = .graph(.table(source, from: value, to: to, step: step))
                default:
                    break
                }
            }
        )
    }

    /// Binds the upper bound of an integral range or value table; other graph
    /// kinds ignore the write, and the `graph-<id>` key merges edits.
    func graphToBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id) else {
                    return 0
                }
                switch object.kind {
                case .graph(.integral(_, _, let to)):
                    return to
                case .graph(.table(_, _, let to, _)):
                    return to
                default:
                    return 0
                }
            },
            set: { value in
                guard let i = model.index(of: id), value.isFinite else {
                    return
                }
                switch model.objects[i].kind {
                case .graph(.integral(let source, let from, _)):
                    model.checkpoint(String(localized: "Change Integral Range"), coalescing: "graph-\(id)")
                    model.objects[i].kind = .graph(.integral(source, from: from, to: value))
                case .graph(.table(let source, let from, _, let step)):
                    model.checkpoint(String(localized: "Change Table Range"), coalescing: "graph-\(id)")
                    model.objects[i].kind = .graph(.table(source, from: from, to: value, step: step))
                default:
                    break
                }
            }
        )
    }

    /// Binds a value table's row step, refusing values within 1e-6 of zero so
    /// the table always advances; a missing table reads as 1.
    func graphStepBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                if let object = model.objectByID(id),
                   case .graph(.table(_, _, _, let step)) = object.kind {
                    return step
                }
                return 1
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .graph(.table(let source, let from, let to, _)) = model.objects[i].kind,
                      value.isFinite, abs(value) > 1e-6 else {
                    return
                }
                model.checkpoint(String(localized: "Change Table Step"), coalescing: "graph-\(id)")
                model.objects[i].kind = .graph(.table(source, from: from, to: to, step: value))
            }
        )
    }


    /// Binds the source expression of a function plot, calculation or graph
    /// feature. Invalid text is rejected instead of breaking the object.
    func sourceExpressionBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: {
                guard let object = model.objectByID(id) else {
                    return ""
                }
                switch object.kind {
                case .functionPlot(let expression), .calculation(let expression):
                    return expression
                case .graph(.derivative(let source)),
                     .graph(.integral(let source, _, _)),
                     .graph(.tangent(let source, _)),
                     .graph(.table(let source, _, _, _)):
                    return source
                default:
                    return ""
                }
            },
            set: { value in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let i = model.index(of: id),
                      Expression(trimmed) != nil else {
                    return
                }
                switch model.objects[i].kind {
                case .functionPlot:
                    model.checkpoint(String(localized: "Edit Expression"), coalescing: "expression-\(id)")
                    model.objects[i].kind = .functionPlot(trimmed)
                case .calculation:
                    model.checkpoint(String(localized: "Edit Expression"), coalescing: "expression-\(id)")
                    model.objects[i].kind = .calculation(trimmed)
                case .graph(.derivative):
                    model.checkpoint(String(localized: "Edit Expression"), coalescing: "expression-\(id)")
                    model.objects[i].kind = .graph(.derivative(trimmed))
                case .graph(.integral(_, let from, let to)):
                    model.checkpoint(String(localized: "Edit Expression"), coalescing: "expression-\(id)")
                    model.objects[i].kind = .graph(.integral(trimmed, from: from, to: to))
                case .graph(.tangent(_, let x)):
                    model.checkpoint(String(localized: "Edit Expression"), coalescing: "expression-\(id)")
                    model.objects[i].kind = .graph(.tangent(trimmed, x: x))
                case .graph(.table(_, let from, let to, let step)):
                    model.checkpoint(String(localized: "Edit Expression"), coalescing: "expression-\(id)")
                    model.objects[i].kind = .graph(.table(trimmed, from: from, to: to, step: step))
                default:
                    break
                }
            }
        )
    }

    /// Binds a transformed image's numeric parameter for its transform kind.
    func transformParameterBinding(_ id: UUID, field: String) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id),
                      case .transformed(_, let spec) = object.kind else {
                    return 0
                }
                switch field {
                case "angle": return spec.angle
                case "factor": return spec.factor
                case "dx": return spec.dx
                default: return spec.dy
                }
            },
            set: { value in
                guard let i = model.index(of: id),
                      case .transformed(let source, var spec) = model.objects[i].kind,
                      value.isFinite else {
                    return
                }
                switch field {
                case "angle": spec.angle = value
                case "factor": spec.factor = value
                case "dx": spec.dx = value
                default: spec.dy = value
                }
                model.checkpoint(String(localized: "Change Transform"), coalescing: "transform-\(id)")
                model.objects[i].kind = .transformed(source: source, spec: spec)
            }
        )
    }

    /// Binds a locus driver point's path parameter so the driven target can be
    /// adjusted without dragging the point along the path.
    func locusParameterBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id),
                      case .locus(let driver, _) = object.kind,
                      let d = model.objectByID(driver),
                      case .pointOnPath(_, let param) = d.kind else {
                    return 0
                }
                return param
            },
            set: { value in
                guard let object = model.objectByID(id),
                      case .locus(let driver, _) = object.kind,
                      let di = model.index(of: driver),
                      case .pointOnPath(let path, _) = model.objects[di].kind,
                      value.isFinite else {
                    return
                }
                model.checkpoint(String(localized: "Change Locus Driver"), coalescing: "locus-\(id)")
                model.objects[di].kind = .pointOnPath(path: path, param: min(max(value, 0), 1))
                _ = object
            }
        )
    }
    /// Binds a caption object's text; other kinds ignore the write.
    func captionBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: {
                if let object = model.objectByID(id), case .caption(let text) = object.kind {
                    return text
                }
                return ""
            },
            set: { value in
                guard let i = model.index(of: id) else {
                    return
                }
                if case .caption = model.objects[i].kind {
                    model.checkpoint(String(localized: "Edit Text"), coalescing: "caption-\(id)")
                    model.objects[i].kind = .caption(value)
                }
            }
        )
    }
}

/// The sample with its first segment selected, so the style and geometry
/// editors are populated.
@MainActor
private func segmentPreviewModel() -> SketchModel {
    let model = SketchModel.sample()
    if let segment = model.objects.first(where: {
        if case .segment = $0.kind {
            return true
        }
        return false
    }) {
        model.select(segment.id)
    }
    return model
}

#Preview("Inspector editors") {
    InspectorView(model: segmentPreviewModel())
        .frame(width: 320, height: 700)
}
