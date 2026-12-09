// End-to-end drawing workflows: the tools click the canvas, constructions build
// from the selection, and the result is measured, dragged, undone and reloaded.

import Foundation
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Drawing workflows")
struct WorkflowTests {

    // MARK: - helpers

    /// Creates a blank model with a fixed view and the grid and guides held
    /// still, so a click at a world point lands exactly where the test asks.
    private func blankModel() -> SketchModel {
        let model = SketchModel()
        model.settings.scale = 28.35
        model.settings.center = .zero
        model.settings.snap = false
        model.settings.smartGuides = false
        model.settings.angleSnap = 0
        model.settings.grid = false
        model.settings.axes = false
        model.canvasSize = CGSize(width: 640, height: 480)
        return model
    }

    /// Clicks the current tool at each world point in turn.
    private func draw(_ model: SketchModel, _ tool: SketchTool, _ points: [Vec2]) {
        model.tool = tool
        for point in points {
            model.clickCanvas(at: point, tolerance: 0.2, additive: false)
        }
    }

    /// Clicks once at a world point with the current tool.
    private func click(_ model: SketchModel, _ point: Vec2) {
        model.clickCanvas(at: point, tolerance: 0.2, additive: false)
    }

    /// Returns the first object whose kind satisfies the test, or nil.
    private func first(_ model: SketchModel,
                       where test: (ObjectKind) -> Bool) -> SketchObject? {
        model.objects.first { test($0.kind) }
    }

    /// The radius a circle object evaluates to, or nil for any other path.
    private func radius(_ model: SketchModel, _ id: UUID) -> Double? {
        guard let path = model.evaluated(id).path,
              case .circle(_, let radius) = path else {
            return nil
        }
        return radius
    }

    // MARK: - tools

    /// Verifies the segment tool's two clicks make two free points and one
    /// segment that references them, and leaves the segment selected.
    @Test("the segment tool draws two points and the segment between them")
    func segmentTool() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])

        #expect(model.objects.count == 3)
        let points = model.objects.filter(\.isPointLike)
        #expect(points.count == 2)

        let segment = try #require(first(model) { kind in
            if case .segment = kind {
                return true
            }
            return false
        })
        guard case .segment(let a, let b) = segment.kind else {
            Issue.record("expected a segment")
            return
        }
        #expect(Set([a, b]) == Set(points.map(\.id)))
        #expect(model.selection == [segment.id])

        let path = try #require(model.evaluated(segment.id).path)
        #expect(path.isStraight)
        let pa = try #require(model.evaluated(a).point)
        let pb = try #require(model.evaluated(b).point)
        #expect(abs(pa.distance(to: pb) - 4) < 1e-9)
    }

    /// Verifies a second tool clicked on the same two points reuses them
    /// instead of leaving duplicate points behind.
    @Test("a second tool reuses the points it clicks")
    func secondToolReusesPoints() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])
        let pointIDs = Set(model.objects.filter(\.isPointLike).map(\.id))

        draw(model, .line, [Vec2(0, 0), Vec2(4, 0)])

        #expect(model.objects.count == 4)
        let line = try #require(first(model) { kind in
            if case .line = kind {
                return true
            }
            return false
        })
        guard case .line(let a, let b) = line.kind else {
            Issue.record("expected a line")
            return
        }
        #expect(pointIDs.contains(a))
        #expect(pointIDs.contains(b))
    }

    /// Verifies clicking the first vertex again closes a polygon without
    /// adding a fourth point.
    @Test("the polygon tool closes on its first vertex")
    func polygonTool() throws {
        let model = blankModel()
        draw(model, .polygon, [Vec2(0, 0), Vec2(4, 0), Vec2(0, 3)])
        click(model, Vec2(0, 0))

        let polygon = try #require(first(model) { kind in
            if case .polygon = kind {
                return true
            }
            return false
        })
        guard case .polygon(let vertices) = polygon.kind else {
            Issue.record("expected a polygon")
            return
        }
        #expect(vertices.count == 3)
        #expect(model.objects.filter(\.isPointLike).count == 3)
        #expect(model.selection == [polygon.id])
    }

    /// Verifies that closing on the first vertex works with point snapping off,
    /// and that an early click there explains the three-vertex minimum instead
    /// of adding a duplicate point.
    @Test("the polygon tool closes without point snapping")
    func polygonClosesWithoutSnapping() throws {
        let model = blankModel()
        model.settings.snapToPoints = false
        draw(model, .polygon, [Vec2(0, 0), Vec2(4, 0)])

        click(model, Vec2(0, 0))
        #expect(model.objects.filter(\.isPointLike).count == 2)
        #expect(model.draft.count == 2)
        #expect(model.statusMessage == Strings.Status.polygonNeedsThreePoints)

        click(model, Vec2(0, 3))
        click(model, Vec2(0, 0))

        let polygon = try #require(first(model) { kind in
            if case .polygon = kind {
                return true
            }
            return false
        })
        guard case .polygon(let vertices) = polygon.kind else {
            Issue.record("expected a polygon")
            return
        }
        #expect(vertices.count == 3)
        #expect(model.objects.filter(\.isPointLike).count == 3)
        #expect(model.selection == [polygon.id])
    }

    /// Verifies dragging a circle's rim point resizes the evaluated circle.
    @Test("dragging a circle's rim point resizes the circle")
    func circleRimDrag() throws {
        let model = blankModel()
        draw(model, .circle, [Vec2(0, 0), Vec2(3, 0)])

        let circle = try #require(first(model) { kind in
            if case .circle = kind {
                return true
            }
            return false
        })
        guard case .circle(_, let rim) = circle.kind else {
            Issue.record("expected a circle")
            return
        }
        let before = try #require(radius(model, circle.id))
        #expect(abs(before - 3) < 1e-9)

        model.dragPoint(rim, to: Vec2(6, 0))
        let after = try #require(radius(model, circle.id))
        #expect(abs(after - 6) < 1e-9)
    }

    // MARK: - constructions

    /// Verifies a midpoint built from two clicked points stays halfway between
    /// them after one endpoint is dragged.
    @Test("a constructed midpoint follows its endpoint")
    func midpointFollows() throws {
        let model = blankModel()
        draw(model, .point, [Vec2(0, 0), Vec2(4, 2)])
        let ids = model.objects.map(\.id)

        model.select(ids[0])
        model.select(ids[1], additive: true)
        model.constructMidpoint()

        let midpoint = try #require(first(model) { kind in
            if case .midpoint = kind {
                return true
            }
            return false
        })
        let before = try #require(model.evaluated(midpoint.id).point)
        #expect(before.distance(to: Vec2(2, 1)) < 1e-9)

        model.dragPoint(ids[1], to: Vec2(8, 2))
        let after = try #require(model.evaluated(midpoint.id).point)
        #expect(after.distance(to: Vec2(4, 1)) < 1e-9)
    }

    /// Verifies a perpendicular built from a clicked point and a clicked
    /// segment passes through the point and stands at a right angle.
    @Test("a perpendicular through a point is vertical off a horizontal segment")
    func perpendicularFromSelection() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(6, 0)])
        let segmentID = try #require(model.selection.first)

        draw(model, .point, [Vec2(2, 4)])
        let pointID = try #require(model.selection.first)

        model.select(pointID)
        model.select(segmentID, additive: true)
        model.constructPerpendicular()

        let perpendicular = try #require(first(model) { kind in
            if case .perpendicular = kind {
                return true
            }
            return false
        })
        let straight = try #require(model.evaluated(perpendicular.id).path?.straight)
        #expect(straight.a.distance(to: Vec2(2, 4)) < 1e-9)
        #expect(abs((straight.b - straight.a).normalized().x) < 1e-9)
    }

    /// Verifies two drawn lines that cross produce one intersection point where
    /// they meet.
    @Test("two drawn lines meet at one constructed intersection")
    func intersectionOfLines() throws {
        let model = blankModel()
        draw(model, .line, [Vec2(0, 0), Vec2(4, 4)])
        let firstLine = try #require(model.selection.first)
        draw(model, .line, [Vec2(0, 4), Vec2(4, 0)])
        let secondLine = try #require(model.selection.first)

        model.select(firstLine)
        model.select(secondLine, additive: true)
        model.constructIntersection()

        let hit = try #require(first(model) { kind in
            if case .intersection = kind {
                return true
            }
            return false
        })
        let point = try #require(model.evaluated(hit.id).point)
        #expect(point.distance(to: Vec2(2, 2)) < 1e-9)
    }

    // MARK: - measuring, selection and editing

    /// Verifies a length card drawn from a selected segment follows the segment
    /// when its endpoint is dragged.
    @Test("a length measurement follows its segment")
    func lengthFollowsSegment() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])

        let segment = try #require(first(model) { kind in
            if case .segment = kind {
                return true
            }
            return false
        })
        guard case .segment(_, let endpoint) = segment.kind else {
            Issue.record("expected a segment")
            return
        }

        model.select(segment.id)
        model.measure(.length)
        let measurement = try #require(first(model) { kind in
            if case .measurement = kind {
                return true
            }
            return false
        })

        let before = try #require(model.evaluated(measurement.id).value)
        #expect(abs(before - 4) < 1e-9)

        model.dragPoint(endpoint, to: Vec2(8, 0))
        let after = try #require(model.evaluated(measurement.id).value)
        #expect(abs(after - 8) < 1e-9)
        #expect(model.evaluated(measurement.id).text?.contains("8") == true)
    }

    /// Verifies dragging an angle's second arm changes the measured opening.
    @Test("dragging an angle's arm changes the measured opening")
    func angleDragChangesValue() throws {
        let model = blankModel()
        draw(model, .angle, [Vec2(3, 0), Vec2(0, 0), Vec2(0, 3)])

        let angle = try #require(first(model) { kind in
            if case .angle = kind {
                return true
            }
            return false
        })
        guard case .angle(_, _, let arm) = angle.kind else {
            Issue.record("expected an angle")
            return
        }
        let before = try #require(model.evaluated(angle.id).value)
        #expect(abs(before - .pi / 2) < 1e-9)

        model.dragPoint(arm, to: Vec2(3, 3))
        let after = try #require(model.evaluated(angle.id).value)
        #expect(abs(after - .pi / 4) < 1e-9)
    }

    /// Verifies a click selects the geometry under the pointer, Shift-click
    /// adds a second object, and a click on empty space clears the selection.
    @Test("clicking geometry selects it and Shift adds to the selection")
    func clickSelection() throws {
        let model = blankModel()
        draw(model, .point, [Vec2(0, 0), Vec2(4, 0)])
        let ids = model.objects.map(\.id)

        model.tool = .select
        click(model, Vec2(0.05, 0.05))
        #expect(model.selection == [ids[0]])

        model.clickCanvas(at: Vec2(4, 0), tolerance: 0.2, additive: true)
        #expect(Set(model.selection) == Set(ids))

        click(model, Vec2(20, 20))
        #expect(model.selection.isEmpty)
    }

    /// Verifies clicking the body of a drawn segment selects the segment, not
    /// one of its endpoints.
    @Test("clicking a segment's body selects the segment")
    func clickSegmentBody() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])
        let segment = try #require(first(model) { kind in
            if case .segment = kind {
                return true
            }
            return false
        })

        model.tool = .select
        model.clearSelection()
        click(model, Vec2(2, 0.05))

        #expect(model.selection == [segment.id])
    }

    /// Verifies grouping two segments drawn with the tool makes a click on
    /// either one select both.
    @Test("grouping two drawn segments makes a click select both")
    func groupDrawnSegments() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])
        let firstSegment = try #require(model.selection.first)
        draw(model, .segment, [Vec2(0, 2), Vec2(4, 2)])
        let secondSegment = try #require(model.selection.first)

        model.select(firstSegment)
        model.select(secondSegment, additive: true)
        model.groupSelection()
        #expect(model.selectionIsSingleGroup)

        model.clearSelection()
        model.tool = .select
        click(model, Vec2(2, 0.05))
        #expect(Set(model.selection) == Set([firstSegment, secondSegment]))
    }

    /// Verifies deleting a point also removes the segment built on it while the
    /// other endpoint stays.
    @Test("deleting a point removes the segment built on it")
    func deleteCascades() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])

        let segment = try #require(first(model) { kind in
            if case .segment = kind {
                return true
            }
            return false
        })
        guard case .segment(let a, let b) = segment.kind else {
            Issue.record("expected a segment")
            return
        }

        model.select(b)
        model.deleteSelection()

        #expect(model.objectByID(b) == nil)
        #expect(model.objectByID(segment.id) == nil)
        #expect(model.objectByID(a) != nil)
    }

    // MARK: - history and persistence

    /// Verifies undoing a drawn segment takes back the second point and the
    /// segment, then the first point, and redo restores all three.
    @Test("undo takes back a drawn segment and redo restores it")
    func undoDrawing() {
        let model = blankModel()
        let manager = UndoManager()
        model.undoManager = manager

        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])
        #expect(model.objects.count == 3)

        model.undo()
        #expect(model.objects.count == 1)
        model.undo()
        #expect(model.objects.isEmpty)

        model.redo()
        model.redo()
        #expect(model.objects.count == 3)
    }

    /// Verifies a drawn segment and its measurement survive a document round
    /// trip and still evaluate to the same length.
    @Test("a drawn construction survives a document round trip")
    func reloadRoundTrip() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(6, 0)])
        model.measure(.length)

        let data = try JSONEncoder().encode(model.document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)
        let copy = SketchModel()
        copy.adopt(decoded)

        #expect(copy.objects.count == model.objects.count)
        let measurement = try #require(copy.objects.first { object in
            if case .measurement = object.kind {
                return true
            }
            return false
        })
        let value = try #require(copy.evaluated(measurement.id).value)
        #expect(abs(value - 6) < 1e-9)
    }

    // MARK: - measurement tables

    /// Verifies a table built from drawn geometry samples a point on a path and
    /// the distance card that reads it.
    @Test("a measurement table builds from drawn geometry")
    func tableFromDrawing() throws {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(10, 0)])

        // A point placed on the segment becomes the table's driver.
        draw(model, .point, [Vec2(3, 0)])
        let driverID = try #require(model.selection.first)
        let driver = try #require(model.objectByID(driverID))
        guard case .pointOnPath = driver.kind else {
            Issue.record("expected a point on the segment")
            return
        }

        // A free point off the path gives the measurement something to read.
        draw(model, .point, [Vec2(0, 6)])
        let freeID = try #require(model.selection.first)

        model.select(driverID)
        model.select(freeID, additive: true)
        model.measure(.distance)
        let measurement = try #require(first(model) { kind in
            if case .measurement = kind {
                return true
            }
            return false
        })

        model.select(measurement.id)
        #expect(model.canAddMeasurementTable)
        model.addMeasurementTable()

        let table = try #require(first(model) { kind in
            if case .table = kind {
                return true
            }
            return false
        })
        let text = try #require(model.evaluated(table.id).text)
        #expect(text.split(separator: "\n").count == SketchMetrics.measurementTableRows + 1)
        #expect(text.contains("Distance"))
    }

    // MARK: - export

    /// Verifies exporting a sketch built by the tools produces a valid SVG with
    /// the drawn segment and its point markers.
    @Test("exporting a drawn sketch writes its segment and points")
    func exportDrawnSketch() {
        let model = blankModel()
        draw(model, .segment, [Vec2(0, 0), Vec2(4, 0)])

        let exporter = SVGExporter(objects: model.objects,
                                   settings: model.settings,
                                   size: CGSize(width: 320, height: 240))
        let svg = exporter.svg()

        #expect(svg.contains("<line "))
        #expect(svg.contains("<circle "))
        let parser = XMLParser(data: Data(svg.utf8))
        #expect(parser.parse())
    }
}
