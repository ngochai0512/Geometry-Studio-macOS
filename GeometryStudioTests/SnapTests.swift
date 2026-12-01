// Tests for snap priority, intersection snapping and intersection identity.

import Foundation
import Testing
@testable import GeometryStudio

@Suite("Snapping")
struct SnapTests {
    private func crossingModel() -> SketchModel {
        let model = SketchModel()
        let a = model.add(kind: .freePoint, label: "A", position: Vec2(0, 0), silent: true)
        let b = model.add(kind: .freePoint, label: "B", position: Vec2(4, 4), silent: true)
        let c = model.add(kind: .freePoint, label: "C", position: Vec2(0, 3), silent: true)
        let d = model.add(kind: .freePoint, label: "D", position: Vec2(1, 0), silent: true)
        model.add(kind: .segment(a: a, b: b), silent: true)
        model.add(kind: .segment(a: c, b: d), silent: true)
        return model
    }

    @Test("an existing point wins over a crossing")
    func pointWins() {
        let model = crossingModel()
        model.add(kind: .freePoint, label: "P", position: Vec2(0.8, 0.8), silent: true)
        let snapped = model.smartSnappedPoint(Vec2(0.77, 0.75), tolerance: 0.1)
        #expect(abs(snapped.point.distance(to: Vec2(0.8, 0.8))) < 1e-6)
    }

    @Test("a crossing wins over the grid")
    func crossingWinsOverGrid() {
        let model = crossingModel()
        model.settings.snap = true
        model.settings.smartGuides = false
        let snapped = model.smartSnappedPoint(Vec2(0.77, 0.73), tolerance: 0.1)
        #expect(abs(snapped.point.distance(to: Vec2(0.75, 0.75))) < 1e-6)
        #expect(snapped.guides.contains { $0.kind == .intersection })
    }

    @Test("turning intersection snapping off falls back to the grid")
    func intersectionOff() {
        let model = crossingModel()
        model.settings.snap = true
        model.settings.smartGuides = false
        model.settings.snapToIntersections = false
        let snapped = model.smartSnappedPoint(Vec2(0.77, 0.73), tolerance: 0.1)
        #expect(abs(snapped.point.distance(to: Vec2(0.75, 0.75))) > 1e-6)
    }

    @Test("a function plot crossing is a snap target")
    func plotCrossing() {
        let model = SketchModel()
        model.add(kind: .functionPlot("2x+1"), silent: true)
        let a = model.add(kind: .freePoint, label: "A", position: Vec2(0, 3), silent: true)
        let b = model.add(kind: .freePoint, label: "B", position: Vec2(2, 3), silent: true)
        model.add(kind: .segment(a: a, b: b), silent: true)
        model.settings.snap = true
        model.settings.smartGuides = false
        let snapped = model.smartSnappedPoint(Vec2(1.03, 2.97), tolerance: 0.1)
        #expect(abs(snapped.point.distance(to: Vec2(1, 3))) < 1e-6)
    }

    @Test("a placed crossing becomes an intersection that follows its parents")
    func placedIntersection() throws {
        let model = crossingModel()
        model.tool = .point
        model.clickCanvas(at: Vec2(0.76, 0.74), tolerance: 0.3, additive: false)
        let placed = try #require(model.objects.last)
        guard case .intersection = placed.kind else {
            Issue.record("expected an intersection")
            return
        }
        let before = try #require(model.evaluated(placed.id).point)
        #expect(abs(before.distance(to: Vec2(0.75, 0.75))) < 1e-6)

        let b = try #require(model.objects.first { object in
            if case .freePoint = object.kind, object.label == "B" {
                return true
            }
            return false
        })
        model.objects[try #require(model.index(of: b.id))].position = Vec2(4, 2)
        let after = try #require(model.evaluated(placed.id).point)
        #expect(after.distance(to: before) > 1e-3)
    }

    @Test("a stored intersection keeps its root when the index is wrong")
    func storedRoot() throws {
        let model = SketchModel()
        model.settings.angleUnit = .radians
        let first = model.add(kind: .functionPlot("sin x"), silent: true)
        let second = model.add(kind: .functionPlot("0.5"), silent: true)
        model.selection = [first, second]
        model.constructIntersection()

        let created = model.selection.compactMap { model.objectByID($0) }
        let root = try #require(created.first { object in
            guard let point = model.evaluated(object.id).point else {
                return false
            }
            return abs(point.x - .pi / 6) < 1e-3
        })
        guard case .intersection(let a, let b, _) = root.kind else {
            Issue.record("expected an intersection")
            return
        }
        model.objects[try #require(model.index(of: root.id))].kind =
            .intersection(a: a, b: b, index: 999)
        let point = try #require(model.evaluated(root.id).point)
        #expect(abs(point.x - .pi / 6) < 1e-3)
    }

    @Test("crossings are cached until the objects change")
    func crossingCache() throws {
        let model = crossingModel()
        #expect(model.crossings().count == 1)
        #expect(model.cachedCrossingsRevision == model.objectsRevision)
        let a = try #require(model.objects.first)
        model.objects[try #require(model.index(of: a.id))].position = Vec2(-1, 0)
        #expect(model.cachedCrossingsRevision != model.objectsRevision)
    }

    @Test("a plot meets a vertical segment")
    func verticalPlot() throws {
        let model = SketchModel()
        let plot = model.add(kind: .functionPlot("2x+1"), silent: true)
        let a = model.add(kind: .freePoint, position: Vec2(1, -1), silent: true)
        let b = model.add(kind: .freePoint, position: Vec2(1, 4), silent: true)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)

        var e = model.evaluator()
        let hits = e.intersections(between: plot, and: segment)
        #expect(hits.count == 1)
        let hit = try #require(hits.first)
        #expect(hit.distance(to: Vec2(1, 3)) < 1e-6)
    }

    @Test("a plot meets a line past its defining points")
    func lineBeyondEndpoints() throws {
        let model = SketchModel()
        let plot = model.add(kind: .functionPlot("x^2-4"), silent: true)
        let a = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        let b = model.add(kind: .freePoint, position: Vec2(1, 1), silent: true)
        let line = model.add(kind: .line(a: a, b: b), silent: true)

        var e = model.evaluator()
        let hits = e.intersections(between: plot, and: line)
        let expected = (1 + 17.0.squareRoot()) / 2
        let root = try #require(hits.min {
            abs($0.x - expected) < abs($1.x - expected)
        })
        #expect(abs(root.x - expected) < 1e-6)
        #expect(abs(root.y - root.x) < 1e-6)
    }

    @Test("a plot crossing sits on the curve, not on a chord")
    func refinedPlotHit() throws {
        let model = SketchModel()
        model.settings.angleUnit = .radians
        let plot = model.add(kind: .functionPlot("sin(20x)"), silent: true)
        let a = model.add(kind: .freePoint, position: Vec2(-6, 0), silent: true)
        let b = model.add(kind: .freePoint, position: Vec2(6, 0), silent: true)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)

        var e = model.evaluator()
        let hits = e.intersections(between: plot, and: segment)
        #expect(!hits.isEmpty)
        var parser = try #require(Expression("sin(20x)"))
        parser.setAngleUnit(model.settings.angleUnit)
        for hit in hits {
            // `#require` captures its receiver immutably, and `evaluate` is
            // mutating, so the call has to happen before the macro.
            let evaluated = parser.evaluate(x: hit.x)
            let y = try #require(evaluated)
            #expect(abs(y - hit.y) < 1e-5)
            #expect(abs(hit.y) < 1e-6)
        }
    }

    @Test("sibling intersections keep separate roots")
    func siblingRoots() throws {
        let model = SketchModel()
        let firstCenter = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        let firstEdge = model.add(kind: .freePoint, position: Vec2(3, 0), silent: true)
        let secondCenter = model.add(kind: .freePoint, position: Vec2(2, 0), silent: true)
        let secondEdge = model.add(kind: .freePoint, position: Vec2(5, 0), silent: true)
        let firstCircle = model.add(kind: .circle(center: firstCenter, through: firstEdge),
                                    silent: true)
        let secondCircle = model.add(kind: .circle(center: secondCenter, through: secondEdge),
                                     silent: true)

        model.selection = [firstCircle, secondCircle]
        model.constructIntersection()
        let before = model.selection.compactMap { model.evaluated($0).point }
        #expect(before.count == 2)
        if before.count == 2 {
            #expect(before[0].distance(to: before[1]) > 1e-3)
        }

        let index = try #require(model.index(of: secondCenter))
        model.objects[index].position = Vec2(2, 0.5)
        let after = model.selection.compactMap { model.evaluated($0).point }
        #expect(after.count == 2)
        guard after.count == 2, before.count == 2 else {
            return
        }
        #expect(after[0].distance(to: after[1]) > 1e-3)
        #expect(after[0].distance(to: before[0]) < 1)
        #expect(after[1].distance(to: before[1]) < 1)
    }
}
