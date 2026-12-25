// Evaluates objects into points, paths, fills and labels, parents first.

import Foundation

struct GeometryEval {
    /// Tolerances, sampling counts and number formatting shared by the evaluator.
    /// None are user-facing units, so they live here rather than in `SketchMetrics`.
    enum Metrics {
        static let epsilon = 1e-9
        static let degenerate = 1e-12
        /// Seed intervals for a locus sweep, the refinement budget, and how far
        /// (in screen points) a midpoint may deviate from its chord before the
        /// interval splits. This makes a gooseneck or cusp refine itself.
        static let locusSeedSamples = 16
        static let locusMaximumSamples = 256
        static let locusTolerancePoints = 0.75
        static let locusMaximumDepth = 7
        static let arcFillSamples = 96
        static let locusDedupTolerance = 1e-6
        static let angleLabelRadius = 0.72
        static let measuredAngleLabelRadius = 0.95
        static let scientificThreshold = 1_000_000.0
        static let scientificDigits = 3
        static let maximumFractionDigits = 6
        /// A function plot has no natural bounds. Sample this half-span (in
        /// world units) when no other path limits it, wide enough for
        /// trigonometry near the origin.
        static let plotSpan = 400.0
        static let plotSteps = 720
        static let plotValueLimit = 1e7
        /// Roots closer than this name the same crossing.
        static let rootMergeDistance = 1e-6
        /// A refined root must sit closer to its path than this fraction of the
        /// sampled cell, keeping a graze near an endpoint from counting.
        static let refineCellFraction = 1e-3
        /// Intervals across the pointer window when a function plot is snapped.
        static let snapPlotIntervals = 8
    }

    /// An unordered parent pair, so both argument orders share one memo entry.
    private struct ParentPair: Hashable {
        let first: UUID
        let second: UUID

        /// Creates a pair with the ids in string order, so both argument orders
        /// share one memo key.
        init(_ a: UUID, _ b: UUID) {
            if a.uuidString <= b.uuidString {
                first = a
                second = b
            } else {
                first = b
                second = a
            }
        }
    }

    struct AngleGeometry {
        let start: Vec2
        let vertex: Vec2
        let end: Vec2
        let value: Double
        let bisector: Vec2
    }

    let objects: [UUID: SketchObject]
    let settings: CanvasSettings
    /// The model's cache that outlives this evaluator, or nil for a one-off
    /// evaluator built by an exporter or a test.
    private let sharedCache: EvalCacheBox?
    var cache: [UUID: EvalResult] = [:]
    var visiting: Set<UUID> = []
    /// Root lists and root assignments are per draw: the object set cannot
    /// change while one evaluator is alive, so sibling intersections share
    /// the same sampled solve instead of repeating it.
    private var intersectionHits: [ParentPair: [Vec2]] = [:]
    private var intersectionRoots: [ParentPair: [UUID: Vec2]] = [:]

    /// Builds an evaluator over one draw's objects, indexed by id once, and the
    /// canvas settings that carry units, precision and angle mode. When a shared
    /// box is given, it is prepared for `objectsRevision` and its results seed
    /// this evaluator, so an unchanged sketch is not re-evaluated per redraw.
    init(objects: [SketchObject], settings: CanvasSettings,
         cache: EvalCacheBox? = nil, objectsRevision: Int = 0) {
        let indexed = Dictionary(objects.map { ($0.id, $0) },
                                 uniquingKeysWith: { first, _ in first })
        self.objects = indexed
        self.settings = settings
        self.sharedCache = cache
        if let cache {
            cache.prepare(objectsRevision: objectsRevision,
                          settings: settings,
                          objectIDs: indexed.keys.map { $0 })
            self.cache = cache.seededResults
        }
    }

    /// The ids that may lie within `tolerance` of `point`, or nil when the
    /// shared index cannot answer safely and the caller must scan everything.
    func nearbyIDs(around point: Vec2, tolerance: Double) -> Set<UUID>? {
        sharedCache?.nearbyIDs(around: point, tolerance: tolerance, settings: settings)
    }

    // MARK: - Evaluation

    /// Resolves one object, parents first, caching the result for the draw.
    /// An unknown id or a parent cycle gives an empty result; the object's drag
    /// offset is added to its anchor.
    mutating func evaluate(_ id: UUID) -> EvalResult {
        // Reuse a result already computed while this evaluator is alive.
        if let cached = cache[id] {
            return cached
        }
        // Refuse an unknown object or one whose parents lead back to it.
        guard let object = objects[id], !visiting.contains(id) else {
            return EvalResult()
        }
        visiting.insert(id)
        defer {
            visiting.remove(id)
        }

        // Resolve the kind, then shift the anchor by the drag offset.
        var result = resolve(object)
        if let anchor = result.anchor {
            result.anchor = anchor + object.offset
        }
        // Keep the result for siblings, repeated reads and the next redraw.
        cache[id] = result
        sharedCache?.store(result, for: id)
        return result
    }

    /// Resolves an object from its already-resolved parents, by kind.
    /// A missing parent leaves that field empty instead of trapping.
    mutating func resolve(_ object: SketchObject) -> EvalResult {
        var result = EvalResult()
        switch object.kind {
        case .freePoint:
            result.point = object.position ?? .zero

        case .pointOnPath(let parent, let param):
            if let path = path(parent) {
                if case .functionPlot(let expression) = path {
                    if var parser = Expression(expression) {
                        parser.usePlotUnits()
                        if let y = parser.evaluate(x: param) {
                            result.point = Vec2(param, y)
                        }
                    }
                } else {
                    result.point = path.point(at: param)
                }
            }

        case .midpoint(let a, let b):
            if let pa = point(a), let pb = point(b) {
                result.point = pa.lerp(to: pb, 0.5)
            }

        case .intersection(let a, let b, let index):
            result.point = intersectionPoint(a: a, b: b, index: index,
                                             objectID: object.id,
                                             anchor: object.position)

        case .segment(let a, let b):
            if let pa = point(a), let pb = point(b) {
                result.path = .segment(pa, pb)
            }

        case .ray(let a, let b):
            if let pa = point(a), let pb = point(b) {
                result.path = .ray(pa, pb)
            }

        case .line(let a, let b):
            if let pa = point(a), let pb = point(b) {
                result.path = .line(pa, pb)
            }

        case .perpendicular(let lineID, let pointID):
            if let straight = path(lineID)?.straight, let p = point(pointID) {
                let direction = (straight.b - straight.a).perpendicular().normalized()
                result.path = .line(p, p + direction)
            }

        case .parallel(let lineID, let pointID):
            if let straight = path(lineID)?.straight, let p = point(pointID) {
                let direction = (straight.b - straight.a).normalized()
                result.path = .line(p, p + direction)
            }

        case .angleBisector(let a, let vertex, let c):
            if let pa = point(a), let pv = point(vertex), let pc = point(c) {
                let u = (pa - pv).normalized()
                let v = (pc - pv).normalized()
                var direction = (u + v).normalized()
                if direction.length < Metrics.epsilon {
                    direction = u.perpendicular()
                }
                result.path = .line(pv, pv + direction)
            }

        case .circle(let center, let through):
            if let pc = point(center), let pt = point(through) {
                result.path = .circle(pc, pc.distance(to: pt))
            }

        case .circleRadius(let center, let radius):
            if let pc = point(center) {
                result.path = .circle(pc, radius)
            }

        case .arcOnCircle(let circle, let startPoint, let endPoint):
            if let circlePath = path(circle),
               case .circle(let center, let radius) = circlePath,
               let ps = point(startPoint),
               let pe = point(endPoint) {
                let start = (ps - center).angle
                var sweep = (pe - center).angle - start
                while sweep <= Metrics.epsilon {
                    sweep += 2 * .pi
                }
                if sweep < 2 * .pi - Metrics.epsilon {
                    result.path = .arc(center: center, radius: radius, start: start, sweep: sweep)
                    result.fill = arcFillRegion(result.path, fill: object.arcFill)
                }
            }

        case .arcThroughPoints(let a, let b, let c):
            if let pa = point(a), let pb = point(b), let pc = point(c),
               let arc = arcThrough(pa, pb, pc) {
                result.path = arc
                result.fill = arcFillRegion(arc, fill: object.arcFill)
            }

        case .polygon(let vertices):
            let points = vertices.compactMap { point($0) }
            if points.count == vertices.count, points.count >= 2 {
                result.path = .polygon(points)
            }

        case .angle(let a, let vertex, let c):
            result = angleResult(a: a, vertex: vertex, c: c, label: object.label)

        case .measurement(let kind, let refs):
            result = measurement(kind: kind, refs: refs)

        case .calculation(let expression):
            result = calculationResult(expression)

        case .caption(let text):
            result.text = resolveHotText(text)
            result.anchor = object.position ?? .zero

        case .functionPlot(let expression):
            result.path = .functionPlot(expression)

        case .transformed(let source, let spec):
            let sourceResult = evaluate(source)
            if let sourcePoint = sourceResult.point,
               let mapped = transform(sourcePoint, by: spec) {
                result.point = mapped
            } else if let sourcePath = sourceResult.path,
                      let mapped = transform(sourcePath, by: spec) {
                result.path = mapped
            }

        case .locus(let driver, let target):
            if let curve = locusCurve(driver: driver, target: target) {
                result.path = .polyline(curve)
            }

        case .parameter(let value, _, _):
            result.value = value
            let name = object.label.isEmpty ? "x" : object.label
            result.text = "\(name) = \(formatNumber(value, precision: settings.precision))"
            result.anchor = object.position ?? .zero

        case .construction(let kind):
            result = constructionResult(kind)

        case .vector(let kind):
            result = vectorResult(kind)

        case .coordinateSystem:
            if case .coordinateSystem(_, let origin, _, _) = object.kind {
                result.anchor = point(origin)
            }

        case .graph(let feature):
            result = graphResult(feature, object: object)

        case .table(let driver, let measures):
            result = tableResult(driver: driver, measures: measures)
        }
        return result
    }

    /// Returns the point an object resolves to, or nil; cached for the draw.
    mutating func point(_ id: UUID) -> Vec2? {
        evaluate(id).point
    }

    /// Returns the path an object resolves to, or nil; cached for the draw.
    mutating func path(_ id: UUID) -> EvalPath? {
        evaluate(id).path
    }

    // MARK: - Intersections

    /// Returns the crossings of two objects, memoised so siblings share one
    /// solve. A function plot is sampled over `Metrics.plotSpan`, or over the
    /// range of a bounded path.
    mutating func intersections(between first: UUID, and second: UUID) -> [Vec2] {
        let key = ParentPair(first, second)
        if let cached = intersectionHits[key] {
            return cached
        }
        let result = computeIntersections(first, second)
        intersectionHits[key] = result
        return result
    }

    /// Chooses the solver for a parent pair: two plots use sign changes across
    /// `Metrics.plotSpan`, a plot and a path use chord sampling, two paths direct.
    private mutating func computeIntersections(_ first: UUID, _ second: UUID) -> [Vec2] {
        guard let a = path(first), let b = path(second) else {
            return []
        }
        if case .functionPlot(let expression) = a {
            if case .functionPlot(let other) = b {
                return plotPlotIntersections(expression, other)
            }
            return plotPathIntersections(expression, with: b)
        }
        if case .functionPlot(let expression) = b {
            return plotPathIntersections(expression, with: a)
        }
        return a.intersections(with: b)
    }

    /// Returns the point an intersection object shows, preferring the root it
    /// already claimed so resampling does not move it.
    mutating func intersectionPoint(a: UUID, b: UUID, index: Int,
                                    objectID: UUID, anchor: Vec2?) -> Vec2? {
        // Solve the pair once, however many siblings ask for it.
        let hits = intersections(between: a, and: b)
        guard !hits.isEmpty else {
            return nil
        }
        // Prefer the root this object already claimed.
        if anchor != nil, let point = resolvedRoots(first: a, second: b, hits: hits)[objectID] {
            return point
        }
        // Otherwise fall back to the stored solution number.
        guard index >= 0, index < hits.count else {
            return nil
        }
        return hits[index]
    }

    /// Assigns roots to the anchored intersection objects of one parent pair,
    /// oldest first, so two siblings cannot claim the same root.
    private mutating func resolvedRoots(first: UUID, second: UUID,
                                        hits: [Vec2]) -> [UUID: Vec2] {
        let key = ParentPair(first, second)
        if let cached = intersectionRoots[key] {
            return cached
        }
        // Collect this pair's anchored siblings in creation order.
        let siblings = objects.values
            .filter { object in
                guard object.position != nil,
                      case .intersection(let a, let b, _) = object.kind else {
                    return false
                }
                return ParentPair(a, b) == key
            }
            .sorted { $0.order < $1.order }
        var result: [UUID: Vec2] = [:]
        var claimed: [Vec2] = []
        // Give each sibling the nearest root no earlier sibling took.
        for object in siblings {
            guard let anchor = object.position else {
                continue
            }
            var best: Vec2?
            var bestDistance = Double.greatestFiniteMagnitude
            for hit in hits
            where !claimed.contains(where: { $0.distance(to: hit) < Metrics.rootMergeDistance }) {
                let distance = hit.distance(to: anchor)
                if distance < bestDistance {
                    best = hit
                    bestDistance = distance
                }
            }
            if let best {
                result[object.id] = best
                claimed.append(best)
            }
        }
        intersectionRoots[key] = result
        return result
    }

}
