// Headless evaluation benchmark used by --stress in debug builds.

#if DEBUG
import CoreFoundation
import Foundation

/// Times a full evaluation of a synthetic sketch and prints the numbers, so
/// performance work has a repeatable measurement without opening a window.
/// It is a reporter, not a test: it asserts no budget and always exits clean.
enum StressRunner {
    /// How many independent timed passes the report runs.
    private static let passes = 5

    /// Builds a sketch of roughly `objectCount` objects, evaluates it several
    /// times and prints the timings. Returns 0 on completion.
    static func run(objectCount: Int) -> Int32 {
        let count = max(objectCount, 8)
        let objects = syntheticSketch(count: count)
        let settings = CanvasSettings()
        let ids = objects.map(\.id)

        // One untimed pass so the first allocation is not in the samples.
        _ = evaluate(objects: objects, settings: settings, ids: ids)
        let cold = measure(passes: passes) {
            evaluate(objects: objects, settings: settings, ids: ids)
        }

        // The same sketch through one shared cache: the first pass fills it and
        // the rest should be near-instant.
        let box = EvalCacheBox()
        let cached = measure(passes: passes) {
            evaluate(objects: objects, settings: settings, ids: ids,
                     cache: box, objectsRevision: 1)
        }

        print("stress objects=\(objects.count) points=\(ids.count) "
            + "passes=\(passes) "
            + "median_ms=\(format(cold.median)) "
            + "cached_median_ms=\(format(cached.median))")
        return 0
    }

    /// Times `passes` runs of `body`, returning the sorted samples and their median.
    private static func measure(passes: Int, _ body: () -> Void) -> (samples: [Double], median: Double) {
        var samples: [Double] = []
        for _ in 0..<passes {
            let start = CFAbsoluteTimeGetCurrent()
            body()
            samples.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
        }
        samples.sort()
        return (samples, samples[samples.count / 2])
    }

    /// Evaluates every id, optionally through a shared cache, and returns how
    /// many produced a point or a path so the compiler cannot elide the work.
    @discardableResult
    private static func evaluate(objects: [SketchObject], settings: CanvasSettings,
                                 ids: [UUID], cache: EvalCacheBox? = nil,
                                 objectsRevision: Int = 1) -> Int {
        var evaluator = GeometryEval(objects: objects, settings: settings,
                                     cache: cache, objectsRevision: objectsRevision)
        var resolved = 0
        for id in ids {
            let result = evaluator.evaluate(id)
            if result.point != nil || result.path != nil {
                resolved += 1
            }
        }
        return resolved
    }

    /// A deterministic sketch built from free points, the segments between them,
    /// their midpoints and circles through them, so each pass resolves parents
    /// as well as leaves.
    private static func syntheticSketch(count: Int) -> [SketchObject] {
        let pointCount = max(count / 2, 1)
        let segmentCount = max(count / 4, 1)
        let midpointCount = max(count / 8, 1)

        var points: [(id: UUID, position: Vec2)] = []
        var objects: [SketchObject] = []
        objects.reserveCapacity(count)
        // Lay the points out on a wide lattice so nothing is degenerate.
        for index in 0..<pointCount {
            var point = SketchObject(kind: .freePoint)
            let position = Vec2(Double(index % 100) * 0.4, Double(index / 100) * 0.4)
            point.position = position
            points.append((point.id, position))
            objects.append(point)
        }

        // Chain consecutive points into segments.
        for index in 0..<segmentCount {
            let a = points[index % points.count].id
            let b = points[(index + 1) % points.count].id
            objects.append(SketchObject(kind: .segment(a: a, b: b)))
        }
        // Midpoints of consecutive points.
        for index in 0..<midpointCount {
            let a = points[index % points.count].id
            let b = points[(index + 1) % points.count].id
            objects.append(SketchObject(kind: .midpoint(a: a, b: b)))
        }
        // Circles centred on points, through the next one.
        while objects.count < count {
            let index = objects.count
            let a = points[index % points.count].id
            let b = points[(index + 1) % points.count].id
            objects.append(SketchObject(kind: .circle(center: a, through: b)))
        }
        return objects
    }

    /// Millisecond formatting for the report line.
    private static func format(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}
#endif
