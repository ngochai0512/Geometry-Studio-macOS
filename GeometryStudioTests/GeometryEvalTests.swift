// Tests for parent-first evaluation of the object graph.

import Foundation
import Testing
@testable import GeometryStudio

/// Builds a free point at the given position, ready to evaluate or reference
/// by id.
private func freePoint(_ p: Vec2) -> SketchObject {
    var object = SketchObject(kind: .freePoint)
    object.position = p
    return object
}

/// Reports whether a resolved point lies within 1e-7 of the expected one;
/// a missing point never matches.
private func near(_ a: Vec2?, _ b: Vec2) -> Bool {
    guard let a else {
        return false
    }
    return a.distance(to: b) <= 1e-7
}

@Suite("GeometryEval")
struct GeometryEvalTests {
    /// Verifies that a midpoint resolves its two parent points and lands between them.
    @Test("midpoint resolves its parent points")
    func midpoint() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(4, 2))
        let mid = SketchObject(kind: .midpoint(a: a.id, b: b.id))
        var eval = GeometryEval(objects: [mid, a, b], settings: CanvasSettings())
        #expect(near(eval.point(mid.id), Vec2(2, 1)))
    }

    /// Verifies that a dependent listed before its parents still evaluates, so
    /// array order does not matter.
    @Test("dependents evaluate even when listed first")
    func dependencyOrdering() {
        let p = freePoint(Vec2(0, 0))
        let lineA = freePoint(Vec2(0, 1))
        let lineB = freePoint(Vec2(1, 1))
        let line = SketchObject(kind: .line(a: lineA.id, b: lineB.id))
        let spec = TransformSpec(kind: .reflect, reference: line.id)
        let image = SketchObject(kind: .transformed(source: p.id, spec: spec))
        var eval = GeometryEval(objects: [image, line, p, lineA, lineB], settings: CanvasSettings())
        #expect(near(eval.point(image.id), Vec2(0, 2)))
    }

    /// Verifies that a rotation reads its marked angle live: moving the third
    /// mark point flips the image.
    @Test("a marked rotation angle is read live")
    func markedRotation() {
        let center = freePoint(Vec2(0, 0))
        let first = freePoint(Vec2(1, 0))
        let second = freePoint(Vec2(0, 1))
        let target = freePoint(Vec2(2, 0))
        let spec = TransformSpec(
            kind: .rotate,
            reference: center.id,
            angle: 10,
            angleMark: AngleMark(a: first.id, vertex: center.id, c: second.id)
        )
        let image = SketchObject(kind: .transformed(source: target.id, spec: spec))

        var eval = GeometryEval(objects: [target, image, center, first, second],
                                settings: CanvasSettings())
        #expect(near(eval.point(image.id), Vec2(0, 2)))

        var moved = second
        moved.position = Vec2(0, -1)
        var reevaluated = GeometryEval(objects: [target, image, center, first, moved],
                                       settings: CanvasSettings())
        #expect(near(reevaluated.point(image.id), Vec2(0, -2)))
    }

    /// Verifies that a dilation reads its marked ratio live: lengthening the
    /// second marked segment shrinks the image.
    @Test("a marked dilation ratio is read live")
    func markedDilation() {
        let center = freePoint(Vec2(0, 0))
        let a = freePoint(Vec2(2, 0))
        let b = freePoint(Vec2(0, 1))
        let target = freePoint(Vec2(1, 1))
        let first = SketchObject(kind: .segment(a: center.id, b: a.id))
        let second = SketchObject(kind: .segment(a: center.id, b: b.id))
        let spec = TransformSpec(
            kind: .dilate,
            reference: center.id,
            factor: 0.5,
            ratioMark: RatioMark(first: first.id, second: second.id)
        )
        let image = SketchObject(kind: .transformed(source: target.id, spec: spec))

        var eval = GeometryEval(objects: [target, image, center, a, b, first, second],
                                settings: CanvasSettings())
        #expect(near(eval.point(image.id), Vec2(2, 2)))

        var movedB = b
        movedB.position = Vec2(0, 2)
        var reevaluated = GeometryEval(objects: [target, image, center, a, movedB, first, second],
                                       settings: CanvasSettings())
        #expect(near(reevaluated.point(image.id), Vec2(1, 1)))
    }

    /// Verifies that the perpendicular bisector passes through the midpoint at a
    /// right angle, so a point above it sits at distance zero.
    @Test("perpendicular bisector is the perpendicular through the midpoint")
    func perpendicularBisector() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(2, 0))
        let line = SketchObject(kind: .construction(.perpendicularBisector(a: a.id, b: b.id)))
        var eval = GeometryEval(objects: [a, b, line], settings: CanvasSettings())
        #expect((eval.path(line.id)?.distance(to: Vec2(1, 5)) ?? 1) < 1e-7)
    }

    /// Verifies the tangent construction: the touch point is where the radius
    /// turns perpendicular to the tangent.
    @Test("a tangent from a point touches the circle")
    func tangentFromPoint() {
        let center = freePoint(Vec2(0, 0))
        let through = freePoint(Vec2(1, 0))
        let circle = SketchObject(kind: .circle(center: center.id, through: through.id))
        let point = freePoint(Vec2(2, 0))
        let tangent = SketchObject(kind: .construction(
            .tangentPointToCircle(point: point.id, circle: circle.id, index: 0)
        ))
        var eval = GeometryEval(objects: [center, through, circle, point, tangent],
                                settings: CanvasSettings())
        #expect((eval.path(tangent.id)?.distance(to: Vec2(0.5, sqrt(0.75))) ?? 1) < 1e-7)
    }

    /// Verifies that two equal circles give a radical axis through the midpoint
    /// of their centres, perpendicular to the joining line.
    @Test("the radical axis of equal circles is their perpendicular bisector")
    func radicalAxis() {
        let c1 = freePoint(Vec2(0, 0))
        let p1 = freePoint(Vec2(1, 0))
        let circle1 = SketchObject(kind: .circle(center: c1.id, through: p1.id))
        let c2 = freePoint(Vec2(2, 0))
        let p2 = freePoint(Vec2(3, 0))
        let circle2 = SketchObject(kind: .circle(center: c2.id, through: p2.id))
        let axis = SketchObject(kind: .construction(.radicalAxis(a: circle1.id, b: circle2.id)))
        var eval = GeometryEval(objects: [c1, p1, circle1, c2, p2, circle2, axis],
                                settings: CanvasSettings())
        #expect((eval.path(axis.id)?.distance(to: Vec2(1, 4)) ?? 1) < 1e-7)
    }

    /// Verifies that a vector sum adds the two displacements head to tail.
    @Test("vector sums add their displacements")
    func vectorSum() {
        let origin = freePoint(Vec2(0, 0))
        let right = freePoint(Vec2(1, 0))
        let up = freePoint(Vec2(0, 1))
        let first = SketchObject(kind: .vector(.fromPoints(from: origin.id, to: right.id)))
        let second = SketchObject(kind: .vector(.fromPoints(from: origin.id, to: up.id)))
        let sum = SketchObject(kind: .vector(.sum(a: first.id, b: second.id, subtract: false)))
        var eval = GeometryEval(objects: [origin, right, up, first, second, sum],
                                settings: CanvasSettings())
        let arrow = eval.evaluate(sum.id).arrow
        #expect(near(arrow?.to, Vec2(1, 1)))
    }

    /// Verifies that the coordinate distance reports a Δx/Δy text and the gap
    /// of 5 for points 3 and 4 apart.
    @Test("coordinate distance reports both components")
    func coordinateDistance() {
        let a = freePoint(Vec2(1, 2))
        let b = freePoint(Vec2(4, 6))
        let measurement = SketchObject(kind: .measurement(.coordinateDistance, refs: [a.id, b.id]))
        var eval = GeometryEval(objects: [a, b, measurement], settings: CanvasSettings())
        let result = eval.evaluate(measurement.id)
        #expect((result.text ?? "").contains("Δx"))
        #expect(abs((result.value ?? 0) - 5) < 1e-7)
    }

    /// Verifies that a parameter reports its value and labels the text with its name.
    @Test("parameters expose their value")
    func parameterValue() {
        var parameter = SketchObject(kind: .parameter(value: 3, minimum: 0, maximum: 10))
        parameter.label = "a"
        var eval = GeometryEval(objects: [parameter], settings: CanvasSettings())
        let result = eval.evaluate(parameter.id)
        #expect(result.value == 3)
        #expect((result.text ?? "").contains("a ="))
    }

    /// Verifies that the derivative plot of x² samples a slope of 4 near x = 2.
    @Test("the derivative plot follows the sampled slope")
    func derivativePlot() {
        let plot = SketchObject(kind: .graph(.derivative("x^2")))
        var eval = GeometryEval(objects: [plot], settings: CanvasSettings())
        guard case .polyline(let points)? = eval.path(plot.id) else {
            Issue.record("expected a polyline")
            return
        }
        if let point = points.first(where: { abs($0.x - 2) < 0.06 }) {
            #expect(abs(point.y - 4) < 0.05)
        } else {
            Issue.record("no sample near x = 2")
        }
    }

    /// Verifies that the tangent to x² at x = 1 passes through (2, 3).
    @Test("a tangent line uses the point and slope")
    func tangentAtX() {
        let tangent = SketchObject(kind: .graph(.tangent("x^2", x: 1)))
        var eval = GeometryEval(objects: [tangent], settings: CanvasSettings())
        #expect((eval.path(tangent.id)?.distance(to: Vec2(2, 3)) ?? 1) < 1e-5)
    }

    /// Verifies that a value table covers the requested range and includes its
    /// sampled values.
    @Test("a value table includes the sampled values")
    func valueTable() {
        let table = SketchObject(kind: .graph(.table("x^2", from: 0, to: 2, step: 1)))
        var eval = GeometryEval(objects: [table], settings: CanvasSettings())
        let text = eval.evaluate(table.id).text ?? ""
        #expect(text.contains("x"))
        #expect(text.contains("4"))
    }

    /// Verifies that a point on a segment at parameter 0.5 resolves to the
    /// midpoint of the segment.
    @Test("point on a segment at half its parameter is the midpoint")
    func pointOnPath() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(2, 0))
        let segment = SketchObject(kind: .segment(a: a.id, b: b.id))
        let onPath = SketchObject(kind: .pointOnPath(path: segment.id, param: 0.5))
        var eval = GeometryEval(objects: [onPath, segment, a, b], settings: CanvasSettings())
        #expect(near(eval.point(onPath.id), Vec2(1, 0)))
    }

    /// Verifies that an intersection returns the root named by its index.
    @Test("intersection returns the requested root")
    func intersectionIndex() {
        let a = freePoint(Vec2(-2, 0))
        let b = freePoint(Vec2(2, 0))
        let c = freePoint(Vec2(0, -2))
        let d = freePoint(Vec2(0, 2))
        let horizontal = SketchObject(kind: .line(a: a.id, b: b.id))
        let vertical = SketchObject(kind: .line(a: c.id, b: d.id))
        let hit = SketchObject(kind: .intersection(a: horizontal.id, b: vertical.id, index: 0))
        var eval = GeometryEval(objects: [hit, horizontal, vertical, a, b, c, d],
                                settings: CanvasSettings())
        #expect(near(eval.point(hit.id), Vec2(0, 0)))
    }

    /// Verifies that the distance measurement reports the gap with a unit prefix.
    @Test("distance measurement reports the gap")
    func distanceMeasurement() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(3, 4))
        let measurement = SketchObject(kind: .measurement(.distance, refs: [a.id, b.id]))
        var eval = GeometryEval(objects: [a, b, measurement], settings: CanvasSettings())
        let result = eval.evaluate(measurement.id)
        #expect(abs((result.value ?? 0) - 5) < 1e-9)
        #expect(result.text?.hasPrefix("m ") == true)
    }

    /// Verifies the abscissa, ordinate, polar distance and polar direction of a
    /// point, including the `atan2` angle for (3, 4).
    @Test("coordinate measurements read x, y, radius and direction")
    func coordinateMeasurements() {
        let a = freePoint(Vec2(3, 4))
        let abscissa = SketchObject(kind: .measurement(.abscissa, refs: [a.id]))
        let ordinate = SketchObject(kind: .measurement(.ordinate, refs: [a.id]))
        let polarDistance = SketchObject(kind: .measurement(.polarDistance, refs: [a.id]))
        let polarDirection = SketchObject(kind: .measurement(.polarDirection, refs: [a.id]))
        var eval = GeometryEval(objects: [a, abscissa, ordinate, polarDistance, polarDirection],
                                settings: CanvasSettings())

        #expect(abs((eval.evaluate(abscissa.id).value ?? 0) - 3) < 1e-9)
        #expect(abs((eval.evaluate(ordinate.id).value ?? 0) - 4) < 1e-9)
        #expect(abs((eval.evaluate(polarDistance.id).value ?? 0) - 5) < 1e-9)
        #expect(abs((eval.evaluate(polarDirection.id).value ?? 0) - atan2(4.0, 3.0)) < 1e-9)
    }

    /// Verifies that an arc through three points takes their circumcircle as its
    /// centre and radius, sweeping half a turn through the middle point.
    @Test("an arc through three points is centred on their circumcircle")
    func arcThroughPoints() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(1, 1))
        let c = freePoint(Vec2(2, 0))
        let arc = SketchObject(kind: .arcThroughPoints(a: a.id, b: b.id, c: c.id))
        var eval = GeometryEval(objects: [a, b, c, arc], settings: CanvasSettings())

        guard case .arc(let center, let radius, let start, let sweep)? = eval.path(arc.id) else {
            Issue.record("expected an arc")
            return
        }
        #expect(center.distance(to: Vec2(1, 0)) < 1e-9)
        #expect(abs(radius - 1) < 1e-9)
        #expect(abs(start - .pi) < 1e-9)
        #expect(abs(sweep + .pi) < 1e-9)
    }

    /// Verifies that an arc on a circle keeps the circle's centre and radius and
    /// sweeps counter-clockwise from start to end.
    @Test("an arc on a circle runs counter-clockwise between its points")
    func arcOnCircle() {
        let center = freePoint(Vec2(0, 0))
        let through = freePoint(Vec2(2, 0))
        let circle = SketchObject(kind: .circle(center: center.id, through: through.id))
        let start = freePoint(Vec2(2, 0))
        let end = freePoint(Vec2(0, 2))
        let arc = SketchObject(kind: .arcOnCircle(circle: circle.id, start: start.id, end: end.id))
        var eval = GeometryEval(objects: [center, through, circle, start, end, arc],
                                settings: CanvasSettings())

        guard case .arc(let arcCenter, let radius, let arcStart, let sweep)? = eval.path(arc.id) else {
            Issue.record("expected an arc")
            return
        }
        #expect(arcCenter.distance(to: Vec2(0, 0)) < 1e-9)
        #expect(abs(radius - 2) < 1e-9)
        #expect(abs(arcStart) < 1e-9)
        #expect(abs(sweep - .pi / 2) < 1e-9)
    }

    /// Verifies that the arc angle and arc length of a half-turn arc both report π.
    @Test("arc angle and length measurements")
    func arcMeasurements() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(1, 1))
        let c = freePoint(Vec2(2, 0))
        let arc = SketchObject(kind: .arcThroughPoints(a: a.id, b: b.id, c: c.id))
        let angle = SketchObject(kind: .measurement(.arcAngle, refs: [arc.id]))
        let length = SketchObject(kind: .measurement(.arcLength, refs: [arc.id]))
        var eval = GeometryEval(objects: [a, b, c, arc, angle, length],
                                settings: CanvasSettings())

        #expect(abs((eval.evaluate(angle.id).value ?? 0) - .pi) < 1e-9)
        #expect(abs((eval.evaluate(length.id).value ?? 0) - .pi) < 1e-9)
    }

    /// Verifies that an object whose parents include itself resolves to nothing
    /// instead of recursing forever.
    @Test("a self-referencing object yields nothing instead of recursing")
    func cycleSafety() {
        var object = SketchObject(kind: .freePoint)
        object.kind = .midpoint(a: object.id, b: object.id)
        var eval = GeometryEval(objects: [object], settings: CanvasSettings())
        #expect(eval.point(object.id) == nil)
    }

    /// Verifies that a circle built from a centre point and a numeric radius
    /// keeps both values when resolved.
    @Test("a circle can be built from its centre and a numeric radius")
    func circleByRadius() {
        let center = freePoint(Vec2(1, 2))
        let circle = SketchObject(kind: .circleRadius(center: center.id, radius: 3))
        var eval = GeometryEval(objects: [center, circle], settings: CanvasSettings())

        guard case .circle(let resolvedCenter, let radius)? = eval.path(circle.id) else {
            Issue.record("expected a circle")
            return
        }
        #expect(near(resolvedCenter, Vec2(1, 2)))
        #expect(abs(radius - 3) < 1e-9)
    }

    /// Verifies that a sector fill includes the centre and a segment fill stops
    /// at the chord.
    @Test("arc fills produce sector and segment regions")
    func arcFills() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(1, 1))
        let c = freePoint(Vec2(2, 0))

        var sectorArc = SketchObject(kind: .arcThroughPoints(a: a.id, b: b.id, c: c.id))
        sectorArc.arcFill = .sector
        var segmentArc = SketchObject(kind: .arcThroughPoints(a: a.id, b: b.id, c: c.id))
        segmentArc.arcFill = .segment
        var eval = GeometryEval(objects: [a, b, c, sectorArc, segmentArc],
                                settings: CanvasSettings())

        guard case .polygon(let sectorPoints)? = eval.evaluate(sectorArc.id).fill else {
            Issue.record("expected a sector fill")
            return
        }
        #expect(sectorPoints.count > 2)
        #expect(near(sectorPoints.first, Vec2(1, 0)))

        guard case .polygon(let segmentPoints)? = eval.evaluate(segmentArc.id).fill else {
            Issue.record("expected a segment fill")
            return
        }
        #expect(segmentPoints.count > 2)
        #expect(!segmentPoints.contains { $0.distance(to: Vec2(1, 0)) < 1e-7 })
    }

    /// Verifies that a definition names the construction and its parents by label.
    @Test("definitions name the parents of a construction")
    func definitions() {
        var a = freePoint(Vec2(0, 0))
        var b = freePoint(Vec2(4, 2))
        a.label = "A"
        b.label = "B"
        let midpoint = SketchObject(kind: .midpoint(a: a.id, b: b.id))
        let eval = GeometryEval(objects: [a, b, midpoint], settings: CanvasSettings())
        let definition = eval.definition(of: midpoint.id)
        #expect(definition.contains("Midpoint"))
        #expect(definition.contains("A"))
        #expect(definition.contains("B"))
    }

    /// Verifies that a plot reads its x axis in radians even when the sketch
    /// measures angles in degrees, so `sin(x)` is a sine wave and not a nearly
    /// flat line produced by treating every x as a measured angle.
    @Test("function plots evaluate trigonometry in radians")
    func plotUsesRadians() throws {
        var settings = CanvasSettings()
        settings.angleUnit = .degrees
        let eval = GeometryEval(objects: [], settings: settings)

        let value = try #require(eval.expressionValue("sin(x)", x: .pi / 2))
        #expect(abs(value - 1) < 1e-9)

        let samples = eval.sampleFunction("sin(x)", from: 0, to: .pi,
                                          samples: 2, derivative: false)
        #expect(samples.count == 3)
        #expect(abs(samples[1].y - 1) < 1e-9)
    }

    /// Verifies a measurement table sweeps its driver's path and reads the
    /// measurement at every sample without moving the driver.
    @Test("a measurement table samples its driver")
    func measurementTable() throws {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(10, 0))
        let segment = SketchObject(kind: .segment(a: a.id, b: b.id))
        let fixed = freePoint(Vec2(0, 6))
        let driver = SketchObject(kind: .pointOnPath(path: segment.id, param: 0.8))
        let distance = SketchObject(kind: .measurement(.distance, refs: [driver.id, fixed.id]))
        let table = SketchObject(kind: .table(driver: driver.id, measures: [distance.id]))
        var settings = CanvasSettings()
        settings.precision = 4
        var eval = GeometryEval(objects: [a, b, segment, fixed, driver, distance, table],
                                settings: settings)

        let text = try #require(eval.evaluate(table.id).text)
        let lines = text.split(separator: "\n")
        #expect(lines.count == SketchMetrics.measurementTableRows + 1)

        // The first row sits at the path start and the last at its end.
        let first = lines[1].split(separator: " ").compactMap { Double(String($0)) }
        let last = lines[lines.count - 1].split(separator: " ").compactMap { Double(String($0)) }
        #expect(first.count >= 3)
        #expect(abs(first[0]) < 1e-9)
        #expect(abs(last[0] - 10) < 1e-9)
        #expect(abs(first[2] - 6) < 1e-3)
        #expect(abs(last[2] - (136.0).squareRoot()) < 1e-3)
    }

    /// Verifies the adaptive locus sweep refines a curved driver path beyond its
    /// seed samples and keeps every point on the circle. The radius is large
    /// enough that a seed chord strays past the screen tolerance.
    @Test("a locus sweep refines a curved path")
    func locusRefinesCurve() throws {
        let center = freePoint(Vec2(0, 0))
        let rim = freePoint(Vec2(20, 0))
        let circle = SketchObject(kind: .circle(center: center.id, through: rim.id))
        let driver = SketchObject(kind: .pointOnPath(path: circle.id, param: 0))
        var eval = GeometryEval(objects: [center, rim, circle, driver],
                                settings: CanvasSettings())

        // The mutating sweep stays outside the macro: `#require` rewrites a
        // function call into a closure whose receiver is immutable.
        let sampled = eval.locusCurve(driver: driver.id, target: driver.id)
        let curve = try #require(sampled)

        #expect(curve.count > GeometryEval.Metrics.locusSeedSamples + 1)
        #expect(curve.count <= GeometryEval.Metrics.locusMaximumSamples)
        for point in curve {
            #expect(abs(point.length - 20) < 1e-9)
        }
    }
}

@Suite("Evaluation cache and index")
struct EvalCacheTests {
    /// Verifies a second evaluator at the same revision reuses the box and can
    /// answer a proximity query once every object has an extent.
    @Test("an unchanged sketch seeds the next evaluator and the index")
    func cacheSurvivesAcrossEvaluators() {
        let a = freePoint(Vec2(0, 0))
        let b = freePoint(Vec2(3, 0))
        let segment = SketchObject(kind: .segment(a: a.id, b: b.id))
        let objects = [a, b, segment]
        let settings = CanvasSettings()
        let box = EvalCacheBox()

        var first = GeometryEval(objects: objects, settings: settings,
                                 cache: box, objectsRevision: 7)
        for object in objects {
            _ = first.evaluate(object.id)
        }

        var second = GeometryEval(objects: objects, settings: settings,
                                  cache: box, objectsRevision: 7)
        #expect(near(second.point(b.id), Vec2(3, 0)))
        let nearby = second.nearbyIDs(around: Vec2(1.5, 0), tolerance: 0.5)
        #expect(nearby?.contains(segment.id) == true)
    }

    /// Verifies changing the revision discards the entries and the index, so a
    /// moved point is re-evaluated instead of returning its old position.
    @Test("a new revision clears the cache")
    func revisionChangeClears() {
        let settings = CanvasSettings()
        let box = EvalCacheBox()
        let before = freePoint(Vec2(0, 0))
        var first = GeometryEval(objects: [before], settings: settings,
                                 cache: box, objectsRevision: 1)
        _ = first.evaluate(before.id)

        var moved = before
        moved.position = Vec2(9, 9)
        var second = GeometryEval(objects: [moved], settings: settings,
                                  cache: box, objectsRevision: 2)
        #expect(near(second.point(moved.id), Vec2(9, 9)))
        // A revision that has not been fully evaluated keeps unseen objects as
        // unbounded, so the query must still offer this one rather than skip it.
        #expect(second.nearbyIDs(around: Vec2(9, 9), tolerance: 1)?.contains(moved.id) == true)
    }

    /// Verifies changing the settings alone also invalidates, because units and
    /// scale feed evaluation and hit-test tolerances.
    @Test("changed settings clear the cache")
    func settingsChangeClears() {
        let point = freePoint(Vec2(0, 0))
        let box = EvalCacheBox()
        var base = CanvasSettings()
        var first = GeometryEval(objects: [point], settings: base,
                                 cache: box, objectsRevision: 1)
        _ = first.evaluate(point.id)

        base.scale = 120
        var second = GeometryEval(objects: [point], settings: base,
                                  cache: box, objectsRevision: 1)
        _ = second.evaluate(point.id)
        #expect(second.nearbyIDs(around: .zero, tolerance: 0.5) != nil)
    }

    /// Verifies view-only settings keep the cached results, so panning the
    /// canvas never re-evaluates the sketch, while an evaluation setting such
    /// as precision still clears the cache.
    @Test("view settings keep the cache and evaluation settings clear it")
    func viewSettingsKeepCache() {
        let point = freePoint(Vec2(0, 0))
        let box = EvalCacheBox()
        var settings = CanvasSettings()
        var first = GeometryEval(objects: [point], settings: settings,
                                 cache: box, objectsRevision: 1)
        _ = first.evaluate(point.id)
        #expect(box.seededResults[point.id] != nil)

        // Panning, grid style and theme are view state: cached results stay.
        settings.center = Vec2(120, -40)
        settings.gridType = .polar
        settings.theme = .dark
        _ = GeometryEval(objects: [point], settings: settings,
                         cache: box, objectsRevision: 1)
        #expect(box.seededResults[point.id] != nil)

        // Precision changes formatted measurement text, so the cache clears.
        settings.precision = 4
        _ = GeometryEval(objects: [point], settings: settings,
                         cache: box, objectsRevision: 1)
        #expect(box.seededResults[point.id] == nil)
    }

    /// Verifies the index keeps nearby shapes, drops far ones, and always keeps
    /// a shape with no finite bounds, such as a line.
    @Test("the index keeps nearby and unbounded objects only")
    func indexFiltersFarObjects() {
        let near = freePoint(Vec2(0.01, 0))
        let far = freePoint(Vec2(500, 500))
        let lineA = freePoint(Vec2(-4, -4))
        let lineB = freePoint(Vec2(4, 4))
        let line = SketchObject(kind: .line(a: lineA.id, b: lineB.id))
        let objects = [near, far, lineA, lineB, line]
        var evaluator = GeometryEval(objects: objects, settings: CanvasSettings(),
                                     cache: EvalCacheBox(), objectsRevision: 3)
        for object in objects {
            _ = evaluator.evaluate(object.id)
        }

        let nearby = evaluator.nearbyIDs(around: .zero, tolerance: 0.2)
        #expect(nearby?.contains(near.id) == true)
        #expect(nearby?.contains(far.id) == false)
        #expect(nearby?.contains(line.id) == true)
    }
}
