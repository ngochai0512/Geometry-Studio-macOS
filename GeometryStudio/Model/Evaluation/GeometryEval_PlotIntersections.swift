// Plot crossings: sampling, root refinement and snap previews.

import Foundation

extension GeometryEval {

    /// Finds where a function plot crosses a path by intersecting the chords
    /// between samples over the path's x range, then refining each hit. The grid
    /// is capped at `Metrics.plotSteps` points.
    func plotPathIntersections(_ expression: String, with path: EvalPath) -> [Vec2] {
        guard var parser = Expression(expression) else {
            return []
        }
        parser.usePlotUnits()
        // Pick the x window the plot is sampled over.
        let range = samplingRange(for: path)
        if range.maxX - range.minX <= Metrics.epsilon {
            // A vertical path has no x interval to sweep; its single x decides.
            return verticalPlotHit(parser, path: path, x: range.minX)
        }
        let span = range.maxX - range.minX
        let steps = min(Metrics.plotSteps, max(64, Int(span * 40)))
        guard steps > 0 else {
            return []
        }
        // Walk the grid, testing each chord against the path.
        var hits: [Vec2] = []
        var lastSample: Vec2?
        for index in 0...steps {
            let x = range.minX + span * Double(index) / Double(steps)
            if let y = parser.evaluate(x: x), y.isFinite, abs(y) < Metrics.plotValueLimit {
                let sample = Vec2(x, y)
                if let lastSample {
                    let chords = EvalPath.segment(lastSample, sample)
                    for hit in chords.intersections(with: path) {
                        hits.append(refine(parser, path: path, near: hit,
                                           left: lastSample.x, right: sample.x) ?? hit)
                    }
                }
                lastSample = sample
            } else {
                lastSample = nil
            }
        }
        return unique(hits)
    }

    /// Returns the x interval a plot is sampled over. A line or ray has no
    /// natural end, so it widens by one `Metrics.plotSpan` on the open side.
    private func samplingRange(for path: EvalPath) -> (minX: Double, maxX: Double) {
        let box = path.boundingBox
        var minX = box?.minX ?? -Metrics.plotSpan
        var maxX = box?.maxX ?? Metrics.plotSpan
        switch path {
        case .line:
            minX -= Metrics.plotSpan
            maxX += Metrics.plotSpan
        case .ray(let a, let b):
            if b.x >= a.x {
                maxX += Metrics.plotSpan
            } else {
                minX -= Metrics.plotSpan
            }
        default:
            break
        }
        return (minX, maxX)
    }

    /// Finds where a plot meets a vertical path at its single x, if the curve
    /// sits within `Metrics.rootMergeDistance` of the path there.
    private func verticalPlotHit(_ parser: Expression, path: EvalPath,
                                 x: Double) -> [Vec2] {
        var evaluator = parser
        guard let y = evaluator.evaluate(x: x), y.isFinite,
              abs(y) < Metrics.plotValueLimit else {
            return []
        }
        let point = Vec2(x, y)
        guard path.distance(to: point) <= Metrics.rootMergeDistance else {
            return []
        }
        return [point]
    }

    /// Moves a chord crossing onto the curve with a 48-step ternary search on the
    /// distance to the path, rejecting a jump to another branch or a graze.
    private func refine(_ parser: Expression, path: EvalPath, near hit: Vec2,
                        left: Double, right: Double) -> Vec2? {
        var evaluator = parser
        /// Returns how far the curve sits from the path at one x, or nil where it
        /// is undefined or beyond `Metrics.plotValueLimit`.
        func residual(_ x: Double) -> Double? {
            guard let y = evaluator.evaluate(x: x), y.isFinite,
                  abs(y) < Metrics.plotValueLimit else {
                return nil
            }
            return path.distance(to: Vec2(x, y))
        }
        var low = min(left, right)
        var high = max(left, right)
        guard residual(low) != nil, residual(high) != nil else {
            return nil
        }
        // Ternary search: keep the third of the cell with the smaller residual.
        for _ in 0..<48 {
            let first = low + (high - low) / 3
            let second = high - (high - low) / 3
            guard let a = residual(first), let b = residual(second) else {
                return nil
            }
            if a < b {
                high = second
            } else {
                low = first
            }
        }
        let x = (low + high) / 2
        guard let y = evaluator.evaluate(x: x), y.isFinite,
              abs(y) < Metrics.plotValueLimit else {
            return nil
        }
        let point = Vec2(x, y)
        let cell = max(abs(right - left), Metrics.epsilon)
        // A real crossing converges to distance zero; a chord grazing a path
        // endpoint stays a fraction of a cell away and is rejected.
        guard path.distance(to: point) <= max(Metrics.rootMergeDistance,
                                              cell * Metrics.refineCellFraction),
              point.distance(to: hit) <= cell * 2 else {
            return nil
        }
        return point
    }

    /// Finds where two plots cross, bracketing sign changes of `first - second`
    /// over `Metrics.plotSteps` cells across `2 * Metrics.plotSpan`, then bisecting.
    func plotPlotIntersections(_ first: String, _ second: String) -> [Vec2] {
        guard var f = Expression(first), var g = Expression(second) else {
            return []
        }
        f.usePlotUnits()
        g.usePlotUnits()
        let span = Metrics.plotSpan
        let steps = Metrics.plotSteps
        var hits: [Vec2] = []
        // Sweep the shared grid and bracket each sign change.
        var previousX = -span
        var previous = plotDifference(&f, &g, x: previousX)
        for index in 1...steps {
            let x = -span + 2 * span * Double(index) / Double(steps)
            let difference = plotDifference(&f, &g, x: x)
            if let d0 = previous, let d1 = difference,
               (d0 < 0 && d1 >= 0) || (d0 > 0 && d1 <= 0),
               let root = differenceRoot(f, g, left: previousX, right: x) {
                hits.append(root)
            }
            previousX = x
            previous = difference
        }
        return unique(hits)
    }

    /// Finds the root of `first - second` in `[left, right]` by bisecting 48 times.
    /// Callers share one sampling grid, so a preview refines the same cell.
    private func differenceRoot(_ first: Expression, _ second: Expression,
                                left: Double, right: Double) -> Vec2? {
        var f = first
        var g = second
        // Confirm the endpoints bracket a crossing.
        guard let d0 = plotDifference(&f, &g, x: left),
              let d1 = plotDifference(&f, &g, x: right),
              (d0 < 0 && d1 >= 0) || (d0 > 0 && d1 <= 0) else {
            return nil
        }
        var low = left
        var high = right
        var lowValue = d0
        // Bisect the cell until the sign change is pinned.
        for _ in 0..<48 {
            let middle = (low + high) / 2
            guard let middleValue = plotDifference(&f, &g, x: middle) else {
                return nil
            }
            if (lowValue < 0 && middleValue < 0) || (lowValue > 0 && middleValue > 0) {
                low = middle
                lowValue = middleValue
            } else {
                high = middle
            }
        }
        let root = (low + high) / 2
        guard let y = f.evaluate(x: root), y.isFinite else {
            return nil
        }
        return Vec2(root, y)
    }

    /// Finds crossings between plots and paths, or between two plots, sampled only
    /// across the pointer window so a snap preview shows the root a click places.
    func plotCrossings(plots: [String], paths: [EvalPath],
                       near point: Vec2, tolerance: Double) -> [Vec2] {
        let tol = max(tolerance, 0)
        guard tol > 0 else {
            return []
        }
        // Parse the plot sources with plot units (radians).
        var parsers: [Expression] = []
        for source in plots {
            guard var parser = Expression(source) else {
                continue
            }
            parser.usePlotUnits()
            parsers.append(parser)
        }
        guard !parsers.isEmpty else {
            return []
        }
        let intervals = Metrics.snapPlotIntervals
        var hits: [Vec2] = []
        // Meet each plot with the given paths, chord by chord.
        for parser in parsers {
            var evaluator = parser
            var lastSample: Vec2?
            for index in 0...intervals {
                let x = point.x - tol + 2 * tol * Double(index) / Double(intervals)
                if let y = evaluator.evaluate(x: x), y.isFinite,
                   abs(y) < Metrics.plotValueLimit {
                    let sample = Vec2(x, y)
                    if let lastSample {
                        let chord = EvalPath.segment(lastSample, sample)
                        for path in paths {
                            for hit in chord.intersections(with: path) {
                                hits.append(refine(evaluator, path: path, near: hit,
                                                   left: lastSample.x, right: sample.x) ?? hit)
                            }
                        }
                    }
                    lastSample = sample
                } else {
                    lastSample = nil
                }
            }
        }
        // Meet each plot pair with a sign change on the same window.
        for first in parsers.indices {
            for second in parsers.indices where second > first {
                for index in 0..<intervals {
                    let left = point.x - tol + 2 * tol * Double(index) / Double(intervals)
                    let right = point.x - tol + 2 * tol * Double(index + 1) / Double(intervals)
                    if let root = differenceRoot(parsers[first], parsers[second],
                                                 left: left, right: right) {
                        hits.append(root)
                    }
                }
            }
        }
        return unique(hits)
    }

    /// Returns `first - second` at one x, or nil when either curve is undefined
    /// or not finite there.
    private func plotDifference(_ f: inout Expression, _ g: inout Expression,
                                x: Double) -> Double? {
        guard let first = f.evaluate(x: x), let second = g.evaluate(x: x),
              first.isFinite, second.isFinite else {
            return nil
        }
        return first - second
    }

    /// Drops points that repeat an earlier one within 1e-6 world units, keeping
    /// the first of each.
    private func unique(_ points: [Vec2]) -> [Vec2] {
        var result: [Vec2] = []
        for point in points
        where !result.contains(where: { $0.distance(to: point) < 1e-6 }) {
            result.append(point)
        }
        return result
    }

}
