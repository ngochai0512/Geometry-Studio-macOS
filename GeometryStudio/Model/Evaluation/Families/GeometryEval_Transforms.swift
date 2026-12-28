// Maps points and paths through reflect, rotate, translate and dilate.

import Foundation

extension GeometryEval {

    /// Maps one world point through a transform spec, or nil when its reference is
    /// missing. Reflection folds across the reference line, rotation turns about the
    /// reference point by the live angle or `spec.angle`, translation shifts by the
    /// reference pair or `dx`/`dy`, and dilation scales by the live ratio or factor.
    mutating func transform(_ point: Vec2, by spec: TransformSpec) -> Vec2? {
        switch spec.kind {
        case .reflect:
            // Drop a perpendicular to the mirror line and continue as far again.
            guard let reference = spec.reference, let straight = path(reference)?.straight else {
                return nil
            }
            let origin = straight.a
            let direction = (straight.b - straight.a).normalized()
            let distance = (point - origin).dot(direction)
            let foot = origin + direction * distance
            return foot * 2 - point

        case .rotate:
            // Turn the offset from the centre by the marked or stored angle.
            guard let reference = spec.reference, let center = self.point(reference) else {
                return nil
            }
            let degrees = liveAngleDegrees(for: spec) ?? spec.angle
            return center + (point - center).rotated(by: degrees * .pi / 180)

        case .translate:
            // Shift by the marked vector, or by the stored offset.
            if let a = spec.reference,
               let b = spec.secondReference,
               let pa = self.point(a),
               let pb = self.point(b) {
                return point + (pb - pa)
            }
            return point + Vec2(spec.dx, spec.dy)

        case .dilate:
            // Scale the offset from the centre by the marked or stored factor.
            guard let reference = spec.reference, let center = self.point(reference) else {
                return nil
            }
            let factor = liveRatio(for: spec) ?? spec.factor
            return center + (point - center) * factor
        }
    }

    /// Maps a whole path through a transform spec, keeping its kind. Endpoints map
    /// directly; a circle maps its centre and an edge point, an arc maps its centre,
    /// start and midpoint, so reflection reverses it. A function plot has no image.
    mutating func transform(_ shape: EvalPath, by spec: TransformSpec) -> EvalPath? {
        switch shape {
        case .segment(let a, let b):
            guard let ma = transform(a, by: spec), let mb = transform(b, by: spec) else {
                return nil
            }
            return .segment(ma, mb)
        case .ray(let a, let b):
            guard let ma = transform(a, by: spec), let mb = transform(b, by: spec) else {
                return nil
            }
            return .ray(ma, mb)
        case .line(let a, let b):
            guard let ma = transform(a, by: spec), let mb = transform(b, by: spec) else {
                return nil
            }
            return .line(ma, mb)
        case .circle(let center, let radius):
            guard let mappedCenter = transform(center, by: spec),
                  let edge = transform(center + Vec2(radius, 0), by: spec) else {
                return nil
            }
            return .circle(mappedCenter, mappedCenter.distance(to: edge))
        case .arc(let center, let radius, let start, let sweep):
            let startPoint = center + Vec2(cos(start), sin(start)) * radius
            let midAngle = start + sweep / 2
            let midPoint = center + Vec2(cos(midAngle), sin(midAngle)) * radius
            guard let mappedCenter = transform(center, by: spec),
                  let mappedStart = transform(startPoint, by: spec),
                  let mappedMid = transform(midPoint, by: spec) else {
                return nil
            }
            let newRadius = mappedCenter.distance(to: mappedStart)
            guard newRadius > Metrics.epsilon else {
                return nil
            }
            let newStart = (mappedStart - mappedCenter).angle
            var delta = normalizedAngle((mappedMid - mappedCenter).angle - newStart)
            if delta > .pi {
                delta -= 2 * .pi
            }
            return .arc(center: mappedCenter, radius: newRadius, start: newStart, sweep: delta * 2)
        case .polygon(let points):
            let mapped = points.compactMap { transform($0, by: spec) }
            return mapped.count == points.count ? .polygon(mapped) : nil
        case .polyline(let points):
            let mapped = points.compactMap { transform($0, by: spec) }
            return mapped.count == points.count ? .polyline(mapped) : nil
        case .functionPlot:
            return nil
        }
    }

    /// Returns the signed angle from the first side to the second, in degrees, or
    /// nil when the mark is missing.
    mutating func liveAngleDegrees(for spec: TransformSpec) -> Double? {
        guard let mark = spec.angleMark,
              let a = point(mark.a),
              let vertex = point(mark.vertex),
              let c = point(mark.c) else {
            return nil
        }
        let u = a - vertex
        let v = c - vertex
        return atan2(u.cross(v), u.dot(v)) * 180 / .pi
    }

    /// Returns the ratio of the two marked path lengths, or nil when a path is
    /// missing or the second is degenerate.
    mutating func liveRatio(for spec: TransformSpec) -> Double? {
        guard let mark = spec.ratioMark,
              let firstPath = path(mark.first),
              let secondPath = path(mark.second),
              let first = firstPath.length(settings: settings),
              let second = secondPath.length(settings: settings),
              second > Metrics.degenerate else {
            return nil
        }
        return first / second
    }
}
