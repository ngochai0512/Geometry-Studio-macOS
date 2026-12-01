// Evaluation for constructed lines and vectors.

import Foundation

extension GeometryEval {

    /// Resolves one construction into the line it draws. The perpendicular bisector
    /// stands on the segment's midpoint, a tangent is chosen by `index`, and the
    /// radical axis comes from the two centres. A missing parent leaves it empty.
    mutating func constructionResult(_ kind: ConstructionKind) -> EvalResult {
        var result = EvalResult()
        switch kind {
        case .perpendicularBisector(let a, let b):
            // Stand a perpendicular on the midpoint of the segment.
            guard let pa = point(a), let pb = point(b) else {
                return result
            }
            let middle = pa.lerp(to: pb, 0.5)
            let direction = (pb - pa).perpendicular().normalized()
            guard direction.length > Metrics.epsilon else {
                return result
            }
            result.path = .line(middle, middle + direction)

        case .tangentPointToCircle(let pointID, let circleID, let index):
            // Choose the tangent from the outside point by its stored number.
            guard let p = point(pointID),
                  case .circle(let center, let radius)? = path(circleID) else {
                return result
            }
            let lines = tangentLines(from: p, center: center, radius: radius)
            if index >= 0, index < lines.count {
                result.path = lines[index]
            }

        case .tangentCircleToCircle(let a, let b, let index):
            // Choose one of the four common tangents by its stored number.
            guard case .circle(let c1, let r1)? = path(a),
                  case .circle(let c2, let r2)? = path(b) else {
                return result
            }
            let lines = commonTangents(c1: c1, r1: r1, c2: c2, r2: r2)
            if index >= 0, index < lines.count {
                result.path = lines[index]
            }

        case .radicalAxis(let a, let b):
            // Place the axis where the two circle powers are equal.
            guard case .circle(let c1, let r1)? = path(a),
                  case .circle(let c2, let r2)? = path(b) else {
                return result
            }
            let axis = c2 - c1
            let d2 = axis.dot(axis)
            guard d2 > Metrics.epsilon else {
                return result
            }
            let rhs = (c2.dot(c2) - c1.dot(c1) - r2 * r2 + r1 * r1) / 2
            let origin = axis * (rhs / d2)
            let direction = axis.perpendicular().normalized()
            result.path = .line(origin, origin + direction)
        }
        return result
    }

    /// Builds the two tangent lines from a point outside a circle. The contact chord
    /// is the polar of the point, so its foot on the centre line gives both contact
    /// points. A point on or inside the circle yields no lines.
    func tangentLines(from p: Vec2, center: Vec2, radius: Double) -> [EvalPath] {
        let v = p - center
        let d2 = v.dot(v)
        guard radius > Metrics.epsilon, d2 > radius * radius + Metrics.epsilon else {
            return []
        }
        let base = center + v * (radius * radius / d2)
        let offset = v.perpendicular() * (radius * sqrt(d2 - radius * radius) / d2)
        return [.line(p, base + offset), .line(p, base - offset)]
    }

    /// Builds the common tangents of two circles, external first, then internal.
    /// A family is skipped when its offset ratio falls outside the unit circle,
    /// which happens once one circle contains the other.
    func commonTangents(c1: Vec2, r1: Double, c2: Vec2, r2: Double) -> [EvalPath] {
        let delta = c2 - c1
        let d = delta.length
        guard d > Metrics.epsilon else {
            return []
        }
        let direction = delta.normalized()
        let normal = direction.perpendicular()
        var lines: [EvalPath] = []
        // Walk the two tangent families, and both sides of each.
        for offset in [r2 - r1, -(r1 + r2)] {
            let ratio = offset / d
            guard abs(ratio) <= 1 + Metrics.epsilon else {
                continue
            }
            let side = sqrt(max(0, 1 - ratio * ratio))
            for sign in [1.0, -1.0] {
                let n = direction * ratio + normal * (side * sign)
                let c = r1 - n.dot(c1)
                let origin = n * (-c)
                let tangent = n.perpendicular().normalized()
                lines.append(.line(origin, origin + tangent))
            }
        }
        return lines
    }

    /// Resolves a vector into the segment it draws and its arrowhead direction. A
    /// sum starts at the first operand's tail and adds the offsets, or subtracts
    /// them; a missing operand leaves the result empty.
    mutating func vectorResult(_ kind: VectorKind) -> EvalResult {
        var result = EvalResult()
        switch kind {
        case .fromPoints(let from, let to):
            guard let a = point(from), let b = point(to) else {
                return result
            }
            result.path = .segment(a, b)
            result.arrow = (from: a, to: b)

        case .sum(let a, let b, let subtract):
            guard let first = evaluate(a).arrow, let second = evaluate(b).arrow else {
                return result
            }
            let firstVector = first.to - first.from
            let secondVector = second.to - second.from
            let sum = subtract ? firstVector - secondVector : firstVector + secondVector
            let start = first.from
            let end = start + sum
            result.path = .segment(start, end)
            result.arrow = (from: start, to: end)
        }
        return result
    }
}
