// Property-style fuzz tests for Expression and EvalPath, run from fixed seeds.

import Foundation
import Testing
@testable import GeometryStudio

/// SplitMix64 with an explicit seed, so a failing case reproduces exactly and
/// no test depends on the system generator or the wall clock.
private struct FuzzRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private extension FuzzRandom {
    /// A value in `range`, taken from the high bits so it is unbiased enough
    /// for a test that only needs coverage, not statistics.
    mutating func double(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }

    mutating func point(in range: ClosedRange<Double>) -> Vec2 {
        Vec2(double(in: range), double(in: range))
    }

    mutating func int(below limit: Int) -> Int {
        Int(next() % UInt64(max(limit, 1)))
    }
}

@Suite("Expression fuzz")
struct ExpressionFuzzTests {
    /// Tokens chosen so random orderings produce a mix of valid and invalid
    /// sources: both paths matter, because a rejected source must stay rejected
    /// and an accepted one must not drift between evaluations.
    private static let pieces = [
        "x", "1", "2", "0.5", "2.5", "+", "-", "*", "/", "^",
        "(", ")", "sin", "cos", "sqrt", "abs", "pi", "e", ","
    ]

    /// Verifies random token soup never traps, evaluates identically twice, and
    /// never reports NaN, which the drawing code cannot plot.
    @Test("random sources are stable and never NaN")
    func tokenSoup() {
        let seed: UInt64 = 0xC0FF_EE01
        var rng = FuzzRandom(seed: seed)
        for _ in 0..<400 {
            let count = 1 + rng.int(below: 8)
            let source = (0..<count)
                .map { _ in Self.pieces[rng.int(below: Self.pieces.count)] }
                .joined(separator: rng.int(below: 3) == 0 ? " " : "")
            guard var parser = Expression(source) else {
                continue
            }
            let x = rng.double(in: -10...10)
            let first = parser.evaluate(x: x)
            let second = parser.evaluate(x: x)
            #expect(first == second, "seed \(seed) source \"\(source)\" at x \(x)")
            if let value = first {
                #expect(!value.isNaN, "seed \(seed) source \"\(source)\" returned NaN")
            }
        }
    }
}

@Suite("EvalPath fuzz")
struct EvalPathFuzzTests {
    private static let seeds: [UInt64] = [1, 42, 0xDEAD_BEEF, 0x5EED, 0xABCD_1234]
    private static let iterations = 80

    /// One bounded path of a random kind, with every coordinate finite.
    private func randomPath(_ rng: inout FuzzRandom) -> EvalPath {
        switch rng.int(below: 5) {
        case 0:
            return .segment(rng.point(in: -10...10), rng.point(in: -10...10))
        case 1:
            return .circle(rng.point(in: -6...6), rng.double(in: 0.2...5))
        case 2:
            let count = 3 + rng.int(below: 3)
            return .polygon((0..<count).map { _ in rng.point(in: -10...10) })
        case 3:
            let count = 2 + rng.int(below: 3)
            return .polyline((0..<count).map { _ in rng.point(in: -10...10) })
        default:
            return .arc(center: rng.point(in: -6...6),
                        radius: rng.double(in: 0.2...5),
                        start: rng.double(in: -.pi...(.pi)),
                        sweep: rng.double(in: (-.pi)...(.pi)))
        }
    }

    /// Verifies every sampled point of a bounded path lies in the path's
    /// reported bounds, so the hit-test index can trust those boxes.
    @Test("path samples stay inside the reported bounds")
    func samplesStayInsideBounds() {
        for seed in Self.seeds {
            var rng = FuzzRandom(seed: seed)
            for _ in 0..<Self.iterations {
                let path = randomPath(&rng)
                guard let bounds = path.bounds else {
                    continue
                }
                let grown = bounds.inset(-1e-9)
                for step in 0...8 {
                    let t = Double(step) / 8
                    guard let point = path.point(at: t) else {
                        continue
                    }
                    #expect(grown.contains(point), "seed \(seed) t \(t) point \(point)")
                }
            }
        }
    }

    /// Verifies distance is never negative and never infinite on a bounded path.
    @Test("distance is finite and non-negative")
    func distanceInvariants() {
        for seed in Self.seeds {
            var rng = FuzzRandom(seed: seed)
            for _ in 0..<Self.iterations {
                let path = randomPath(&rng)
                let probe = rng.point(in: -15...15)
                let distance = path.distance(to: probe)
                #expect(distance >= 0, "seed \(seed) distance \(distance)")
                #expect(distance.isFinite, "seed \(seed) distance \(distance)")
            }
        }
    }

    /// Verifies every crossing a pair reports lies on both paths, the property
    /// the snapping code relies on when it offers a crossing as a target.
    @Test("every crossing lies on both paths")
    func crossingsLieOnBothPaths() {
        for seed in Self.seeds {
            var rng = FuzzRandom(seed: seed)
            for _ in 0..<Self.iterations {
                let first = randomPath(&rng)
                let second = randomPath(&rng)
                for hit in first.intersections(with: second) {
                    #expect(first.distance(to: hit) <= 1e-6,
                            "seed \(seed) hit \(hit) off the first path")
                    #expect(second.distance(to: hit) <= 1e-6,
                            "seed \(seed) hit \(hit) off the second path")
                }
            }
        }
    }

    /// Verifies a clipped line keeps both ends inside the rectangle and on the
    /// line through the original pair.
    @Test("clipped ends stay inside the rectangle and on the line")
    func clipInvariants() {
        let rect = WorldRect(minX: -5, minY: -4, maxX: 7, maxY: 6)
        let grown = rect.inset(-1e-6)
        for seed in Self.seeds {
            var rng = FuzzRandom(seed: seed)
            for _ in 0..<Self.iterations {
                let a = rng.point(in: -20...20)
                let b = rng.point(in: -20...20)
                guard let (start, end) = clipLine(a, b, to: rect) else {
                    continue
                }
                #expect(grown.contains(start), "seed \(seed) start \(start)")
                #expect(grown.contains(end), "seed \(seed) end \(end)")
                // Collinearity: the clipped point's offset from `a` is parallel
                // to the original direction, within rounding on the magnitude.
                let direction = b - a
                let startOffset = direction.cross(start - a)
                let endOffset = direction.cross(end - a)
                let slack = 1e-6 * max(direction.length, 1)
                #expect(abs(startOffset) <= slack, "seed \(seed) start off the line")
                #expect(abs(endOffset) <= slack, "seed \(seed) end off the line")
            }
        }
    }
}
