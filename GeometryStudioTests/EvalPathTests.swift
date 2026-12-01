// Tests for Vec2, path sampling, clipping and intersections.

import Testing
@testable import GeometryStudio

/// Compares two points within the `EvalPath` dedupe threshold, default 1e-7, or false when the
/// point is nil.
private func near(_ a: Vec2?, _ b: Vec2, tolerance: Double = 1e-7) -> Bool {
    guard let a else {
        return false
    }
    return a.distance(to: b) <= tolerance
}

@Suite("Vec2")
struct Vec2Tests {
    /// Verifies a 3-4-5 triangle measures 5 and that the midpoint lerp lands at (1.5, 2).
    @Test("distance and lerp")
    func distanceAndLerp() {
        let a = Vec2(0, 0)
        let b = Vec2(3, 4)
        #expect(abs(a.distance(to: b) - 5) < 1e-12)
        #expect(near(a.lerp(to: b, 0.5), Vec2(1.5, 2)))
    }

    /// Verifies a quarter turn gives the perpendicular, both directly and by a π/2 rotation.
    @Test("perpendicular and rotation")
    func perpendicularAndRotation() {
        #expect(near(Vec2(1, 0).perpendicular(), Vec2(0, 1)))
        #expect(near(Vec2(1, 0).rotated(by: .pi / 2), Vec2(0, 1)))
    }
}

@Suite("EvalPath intersections")
struct EvalPathIntersectionTests {
    /// Verifies two crossing lines produce exactly one intersection at (1, 1).
    @Test("line and line cross once")
    func lineLine() {
        let hits = EvalPath.line(Vec2(0, 0), Vec2(2, 2))
            .intersections(with: .line(Vec2(0, 2), Vec2(2, 0)))
        #expect(hits.count == 1)
        #expect(near(hits.first, Vec2(1, 1)))
    }

    /// Verifies parallel horizontal lines yield no intersection.
    @Test("parallel lines do not intersect")
    func parallelLines() {
        let hits = EvalPath.line(Vec2(0, 0), Vec2(1, 0))
            .intersections(with: .line(Vec2(0, 1), Vec2(1, 1)))
        #expect(hits.isEmpty)
    }

    /// Verifies segment hits stay inside the endpoints, so a crossing line past the segment's end
    /// returns nothing.
    @Test("segments clamp to their bounds")
    func segmentBounds() {
        let hits = EvalPath.segment(Vec2(0, 0), Vec2(1, 0))
            .intersections(with: .segment(Vec2(2, -1), Vec2(2, 1)))
        #expect(hits.isEmpty)
    }

    /// Verifies a line through a unit circle's centre cuts it twice, at (-1, 0) and (1, 0).
    @Test("line cuts a circle twice")
    func lineCircle() {
        let hits = EvalPath.line(Vec2(-2, 0), Vec2(2, 0))
            .intersections(with: .circle(Vec2(0, 0), 1))
        #expect(hits.count == 2)
        #expect(hits.contains { near($0, Vec2(-1, 0)) })
        #expect(hits.contains { near($0, Vec2(1, 0)) })
    }

    /// Verifies a tangent line produces a single touch point at (0, 1).
    @Test("a tangent line touches once")
    func tangent() {
        let hits = EvalPath.line(Vec2(-2, 1), Vec2(2, 1))
            .intersections(with: .circle(Vec2(0, 0), 1))
        #expect(hits.count == 1)
        #expect(near(hits.first, Vec2(0, 1)))
    }

    /// Verifies two unit circles one unit apart cross twice, at (0.5, ±√3/2).
    @Test("overlapping circles cross twice")
    func circleCircle() {
        let hits = EvalPath.circle(Vec2(0, 0), 1)
            .intersections(with: .circle(Vec2(1, 0), 1))
        #expect(hits.count == 2)
        #expect(hits.contains { near($0, Vec2(0.5, 3.0.squareRoot() / 2)) })
        #expect(hits.contains { near($0, Vec2(0.5, -3.0.squareRoot() / 2)) })
    }

    /// Verifies unit circles five units apart do not intersect.
    @Test("distant circles do not intersect")
    func distantCircles() {
        let hits = EvalPath.circle(Vec2(0, 0), 1)
            .intersections(with: .circle(Vec2(5, 0), 1))
        #expect(hits.isEmpty)
    }
}

@Suite("EvalPath geometry")
struct EvalPathGeometryTests {
    /// Verifies polygon containment uses the winding number: a point inside the triangle counts,
    /// one past the hypotenuse does not.
    @Test("polygon containment uses the winding number")
    func polygonContainment() {
        let triangle = EvalPath.polygon([Vec2(0, 0), Vec2(2, 0), Vec2(0, 2)])
        #expect(triangle.contains(Vec2(0.5, 0.5)))
        #expect(!triangle.contains(Vec2(2, 2)))
    }

    /// Verifies the nearest parameter clamps to 1 past the segment's end and reads 0.5 at its
    /// midpoint.
    @Test("nearest parameter clamps on a segment")
    func nearestParamClamps() {
        let segment = EvalPath.segment(Vec2(0, 0), Vec2(10, 0))
        #expect(abs(segment.nearestParam(to: Vec2(20, 5)) - 1) < 1e-12)
        #expect(abs(segment.nearestParam(to: Vec2(5, 3)) - 0.5) < 1e-12)
    }

    /// Verifies circle distance is the gap to its rim: the centre distance minus the radius.
    @Test("circle distance is the gap to the rim")
    func circleDistance() {
        #expect(abs(EvalPath.circle(Vec2(0, 0), 1).distance(to: Vec2(2, 0)) - 1) < 1e-12)
    }

    /// Verifies a unit circle's length is its circumference of 2π.
    @Test("circle length is the circumference")
    func circleLength() {
        let value = EvalPath.circle(Vec2(0, 0), 1).length(settings: CanvasSettings())
        #expect(abs((value ?? 0) - 2 * .pi) < 1e-12)
    }

    /// Verifies a quarter arc of radius 1 samples at 45°, measures π/2 and finds its nearest
    /// parameter and rim distance.
    @Test("arc parameter, length and distance")
    func arcGeometry() {
        let arc = EvalPath.arc(center: Vec2(0, 0), radius: 1, start: 0, sweep: .pi / 2)
        let root = 2.0.squareRoot() / 2
        #expect(near(arc.point(at: 0.5), Vec2(root, root)))
        let length = arc.length(settings: CanvasSettings())
        #expect(abs((length ?? 0) - .pi / 2) < 1e-12)
        #expect(abs(arc.nearestParam(to: Vec2(1, 1)) - 0.5) < 1e-12)
        #expect(abs(arc.distance(to: Vec2(1, 0))) < 1e-12)
    }

    /// Verifies a line meets an arc only inside its sweep: once in the first quadrant, never in the
    /// second.
    @Test("a line crosses an arc only inside its sweep")
    func arcLineIntersection() {
        let arc = EvalPath.arc(center: Vec2(0, 0), radius: 1, start: 0, sweep: .pi / 2)
        let hits = arc.intersections(with: .line(Vec2(-2, 0.5), Vec2(2, 0.5)))
        #expect(hits.count == 1)
        #expect(near(hits.first, Vec2(3.0.squareRoot() / 2, 0.5)))

        let outside = EvalPath.arc(center: Vec2(0, 0), radius: 1, start: .pi, sweep: .pi / 2)
        #expect(outside.intersections(with: .line(Vec2(-2, 0.5), Vec2(2, 0.5))).isEmpty)
    }

    /// Verifies the shoelace area ignores winding direction and treats a two-point path as zero.
    @Test("polygon area is independent of winding direction")
    func shoelaceArea() {
        let square = [Vec2(0, 0), Vec2(2, 0), Vec2(2, 2), Vec2(0, 2)]
        #expect(abs(polygonArea(square) - 4) < 1e-9)
        #expect(abs(polygonArea(Array(square.reversed())) - 4) < 1e-9)
        #expect(abs(polygonArea([Vec2(0, 0), Vec2(1, 0)]) - 0) < 1e-12)
    }
}
