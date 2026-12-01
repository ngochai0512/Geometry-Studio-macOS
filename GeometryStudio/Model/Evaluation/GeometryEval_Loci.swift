// Locus sampling: one driven object's path as its driver sweeps.

import Foundation

extension GeometryEval {

    /// Samples the driven object while its driver sweeps its path, using 0...1 for
    /// an open path and a full counter-clockwise turn for a circle. Drops points
    /// closer than `Metrics.locusDedupTolerance`; nil when fewer than two remain or
    /// the target is itself a locus.
    mutating func locusCurve(driver: UUID, target: UUID) -> [Vec2]? {
        // Require a point on a path driving a plain target object.
        guard let driverObject = objects[driver],
              case .pointOnPath(let pathID, _) = driverObject.kind,
              let driverPath = path(pathID),
              let targetObject = objects[target] else {
            return nil
        }
        if case .locus = targetObject.kind {
            return nil
        }
        // A circle is swept all the way round; every other path over 0...1.
        let closed: Bool
        if case .circle = driverPath {
            closed = true
        } else {
            closed = false
        }
        var base = Array(objects.values)
        guard let index = base.firstIndex(where: { $0.id == driver }) else {
            return nil
        }
        // Re-evaluate the target at each driver parameter, skipping repeats.
        var points: [Vec2] = []
        for step in 0...Metrics.locusSamples {
            let unit = Double(step) / Double(Metrics.locusSamples)
            let param = closed ? unit * 2 * .pi : unit
            base[index].kind = .pointOnPath(path: pathID, param: param)
            var sample = GeometryEval(objects: base, settings: settings)
            guard let p = sample.evaluate(target).point else {
                continue
            }
            let last = points.last?.distance(to: p) ?? .infinity
            if last > Metrics.locusDedupTolerance {
                points.append(p)
            }
        }
        return points.count > 1 ? points : nil
    }
}
