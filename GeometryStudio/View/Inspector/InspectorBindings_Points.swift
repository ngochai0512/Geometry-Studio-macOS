// Bindings for point coordinates, radius, segment length and angles.

import SwiftUI
import AppKit

extension InspectorView {

    /// Binds a free point's x in display units; reads divide by `displayUnit`
    /// and writes move the point through `moveFreePoint` under `point-x-<id>`.
    func pointXBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id), case .freePoint = object.kind,
                      let position = object.position else {
                    return 0
                }
                return position.x / displayUnit
            },
            set: { value in
                guard value.isFinite,
                      let object = model.objectByID(id), case .freePoint = object.kind,
                      let position = object.position else {
                    return
                }
                model.moveFreePoint(id, to: Vec2(value * displayUnit, position.y),
                                    coalescing: "point-x-\(id)")
            }
        )
    }

    /// Binds a free point's y in display units; reads divide by `displayUnit`
    /// and writes move the point through `moveFreePoint` under `point-y-<id>`.
    func pointYBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id), case .freePoint = object.kind,
                      let position = object.position else {
                    return 0
                }
                return position.y / displayUnit
            },
            set: { value in
                guard value.isFinite,
                      let object = model.objectByID(id), case .freePoint = object.kind,
                      let position = object.position else {
                    return
                }
                model.moveFreePoint(id, to: Vec2(position.x, value * displayUnit),
                                    coalescing: "point-y-\(id)")
            }
        )
    }

    /// Binds the radius of a circle by radius, showing display units and storing
    /// world distance; non-finite or non-positive input is ignored.
    func circleRadiusBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let object = model.objectByID(id),
                      case .circleRadius(_, let radius) = object.kind else {
                    return 0
                }
                return radius / displayUnit
            },
            set: { value in
                guard value.isFinite, value > 0,
                      let i = model.index(of: id),
                      case .circleRadius(let center, _) = model.objects[i].kind else {
                    return
                }
                model.checkpoint(String(localized: "Change Radius"), coalescing: "radius-\(id)")
                model.objects[i].kind = .circleRadius(center: center,
                                                      radius: value * displayUnit)
            }
        )
    }

    /// Reports whether a segment's length can be typed in: it needs at least
    /// one free endpoint to resize from.
    func segmentLengthEditable(_ id: UUID) -> Bool {
        guard let (a, b) = segmentEndpoints(id) else {
            return false
        }
        return freeEndpoint(a: a, b: b) != nil
    }

    /// Binds a segment's length in display units, moving the free endpoint
    /// along the segment's current direction so the other end stays put.
    func segmentLengthBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let (a, b) = segmentEndpoints(id),
                      let pa = model.evaluated(a).point,
                      let pb = model.evaluated(b).point else {
                    return 0
                }
                return pa.distance(to: pb) / displayUnit
            },
            set: { value in
                guard value.isFinite, value > 0,
                      let (a, b) = segmentEndpoints(id),
                      let pa = model.evaluated(a).point,
                      let pb = model.evaluated(b).point,
                      let free = freeEndpoint(a: a, b: b) else {
                    return
                }
                // Measure the direction the segment runs in now.
                let direction = (pb - pa).normalized()
                // Keep the free end on that line at the typed distance.
                let target = free == b
                    ? pa + direction * (value * displayUnit)
                    : pb - direction * (value * displayUnit)
                model.moveFreePoint(free, to: target, coalescing: "segment-length-\(id)")
            }
        )
    }

    /// Reports whether an angle's opening can be typed in: the third arm must
    /// be a free point, or the marker could not swing.
    func angleEditable(_ id: UUID) -> Bool {
        guard let object = model.objectByID(id),
              case .angle(_, _, let c) = object.kind,
              let third = model.objectByID(c) else {
            return false
        }
        if case .freePoint = third.kind {
            return true
        }
        return false
    }

    /// Binds an angle's opening in degrees, or radians when that unit is set.
    /// Writes clamp it to just inside 0…π and swing the third arm about the vertex.
    func angleBinding(_ id: UUID) -> Binding<Double> {
        Binding(
            get: {
                guard let radians = angleRadians(id) else {
                    return 0
                }
                return model.settings.angleUnit == .radians ? radians : radians * 180 / .pi
            },
            set: { value in
                guard value.isFinite, value > 0,
                      let object = model.objectByID(id),
                      case .angle(let a, let vertex, let c) = object.kind,
                      let third = model.objectByID(c), case .freePoint = third.kind else {
                    return
                }
                // Convert to radians and keep the opening inside 0…π.
                let radians = model.settings.angleUnit == .radians ? value : value * .pi / 180
                let clamped = min(max(radians, 1e-4), .pi - 1e-4)
                var e = model.evaluator()
                guard let pa = e.point(a), let pv = e.point(vertex), let pc = e.point(c) else {
                    return
                }
                // Read the bearing of both arms around the vertex.
                let start = atan2(pa.y - pv.y, pa.x - pv.x)
                let current = atan2(pc.y - pv.y, pc.x - pv.x)
                // Unwrap the opening into -π…π so the sign is meaningful.
                var delta = current - start
                while delta > .pi {
                    delta -= .pi * 2
                }
                while delta < -.pi {
                    delta += .pi * 2
                }
                // Rest the third arm at the requested opening, same side.
                let sign: Double = delta < 0 ? -1 : 1
                let angle = current + sign * (clamped - abs(delta))
                let target = pv + Vec2(cos(angle), sin(angle)) * pv.distance(to: pc)
                model.moveFreePoint(c, to: target, coalescing: "angle-\(id)")
            }
        )
    }

    /// Returns the two endpoint ids of a segment, or nil for any other kind.
    func segmentEndpoints(_ id: UUID) -> (UUID, UUID)? {
        guard let object = model.objectByID(id),
              case .segment(let a, let b) = object.kind else {
            return nil
        }
        return (a, b)
    }

    /// Returns whichever of the two endpoints is a free point, the first
    /// winning, or nil when the segment cannot be resized.
    func freeEndpoint(a: UUID, b: UUID) -> UUID? {
        if let object = model.objectByID(a), case .freePoint = object.kind {
            return a
        }
        if let object = model.objectByID(b), case .freePoint = object.kind {
            return b
        }
        return nil
    }

    /// Returns an angle's unsigned opening in radians, measuring both arms from
    /// the vertex with `atan2` and wrapping the difference into ±π.
    func angleRadians(_ id: UUID) -> Double? {
        guard let object = model.objectByID(id),
              case .angle(let a, let vertex, let c) = object.kind else {
            return nil
        }
        var e = model.evaluator()
        guard let pa = e.point(a), let pv = e.point(vertex), let pc = e.point(c) else {
            return nil
        }
        var delta = atan2(pc.y - pv.y, pc.x - pv.x) - atan2(pa.y - pv.y, pa.x - pv.x)
        while delta > .pi {
            delta -= .pi * 2
        }
        while delta < -.pi {
            delta += .pi * 2
        }
        return abs(delta)
    }
}

/// The sample with point A selected, so inspector previews have an object to
/// show coordinates, position editors and sections.
@MainActor
func selectedPointPreviewModel() -> SketchModel {
    let model = SketchModel.sample()
    if let a = model.objects.first(where: { $0.label == "A" }) {
        model.select(a.id)
    }
    return model
}

#Preview("Inspector points") {
    InspectorView(model: selectedPointPreviewModel())
        .frame(width: 320, height: 700)
}
