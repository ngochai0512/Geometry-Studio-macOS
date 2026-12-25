// Locus sampling: one driven object's path as its driver sweeps.

import Foundation

extension GeometryEval {

    /// Samples the driven object while its driver sweeps its path, using 0...1 for
    /// an open path and a full counter-clockwise turn for a circle. Seeds the sweep
    /// evenly, then splits each interval whose midpoint strays from its chord by
    /// more than `Metrics.locusTolerancePoints`, so a gooseneck or cusp refines
    /// itself instead of being cut across. Drops points closer than
    /// `Metrics.locusDedupTolerance`; nil when fewer than two remain or the target
    /// is itself a locus.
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
        let domain = closed ? 2 * Double.pi : 1.0
        let tolerance = Metrics.locusTolerancePoints / max(settings.scale, 1e-6)

        /// Evaluates the target at one driver parameter, or nil when it has no point.
        func sample(_ param: Double) -> Vec2? {
            base[index].kind = .pointOnPath(path: pathID, param: param)
            var evaluator = GeometryEval(objects: base, settings: settings)
            return evaluator.evaluate(target).point
        }

        // Seed the sweep so loops and closed curves start from enough directions.
        var seeds: [(t: Double, p: Vec2)] = []
        for step in 0...Metrics.locusSeedSamples {
            let t = Double(step) / Double(Metrics.locusSeedSamples) * domain
            if let p = sample(t) {
                seeds.append((t, p))
            }
        }
        guard seeds.count > 1 else {
            return nil
        }

        /// One interval of the sweep, carrying its refinement depth.
        struct Interval {
            var t0: Double
            var p0: Vec2
            var t1: Double
            var p1: Vec2
            var depth: Int
        }

        // Refine each interval depth-first, left to right, within the sample budget.
        var output: [Vec2] = [seeds[0].p]
        var budget = Metrics.locusMaximumSamples - seeds.count
        var stack: [Interval] = (0..<(seeds.count - 1)).reversed().map { i in
            Interval(t0: seeds[i].t, p0: seeds[i].p,
                     t1: seeds[i + 1].t, p1: seeds[i + 1].p, depth: 0)
        }
        while let interval = stack.popLast() {
            if budget > 0, interval.depth < Metrics.locusMaximumDepth {
                let mid = (interval.t0 + interval.t1) / 2
                if let p = sample(mid) {
                    budget -= 1
                    let chord = interval.p0.lerp(to: interval.p1, 0.5)
                    if p.distance(to: chord) > tolerance {
                        stack.append(Interval(t0: mid, p0: p,
                                              t1: interval.t1, p1: interval.p1,
                                              depth: interval.depth + 1))
                        stack.append(Interval(t0: interval.t0, p0: interval.p0,
                                              t1: mid, p1: p,
                                              depth: interval.depth + 1))
                        continue
                    }
                }
            }
            output.append(interval.p1)
        }

        // Drop repeated samples and require a curve.
        var points: [Vec2] = []
        for p in output {
            if points.last?.distance(to: p) ?? .infinity > Metrics.locusDedupTolerance {
                points.append(p)
            }
        }
        return points.count > 1 ? points : nil
    }
}
