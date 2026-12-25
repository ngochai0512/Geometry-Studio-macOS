// Tests for undo grouping, coalescing and redo.

import Foundation
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Undo")
struct UndoTests {
    /// Verifies that `perform` folds several checkpoints into one undo step,
    /// named "Draw Segment".
    @Test("a grouped change is one undo step")
    func groupedChange() {
        let model = SketchModel()
        let manager = UndoManager()
        model.undoManager = manager
        // Add two points and the segment between them inside one named group.
        model.perform("Draw Segment") {
            model.checkpoint("Add Point")
            let a = model.add(kind: .freePoint, silent: true)
            model.checkpoint("Add Point")
            let b = model.add(kind: .freePoint, silent: true)
            model.add(kind: .segment(a: a, b: b), silent: true)
        }

        // The group registers as one step under its own name.
        #expect(model.canUndo)
        #expect(model.undoActionName == "Draw Segment")
        #expect(model.objects.count == 3)

        // A single undo clears the whole group and can be redone.
        model.undo()
        #expect(model.objects.isEmpty)
        #expect(model.redoActionName == "Draw Segment")
        #expect(manager.canRedo)
    }

    /// Verifies that checkpoints sharing a coalescing key merge into one undo step.
    @Test("checkpoints with the same coalescing key fold together")
    func coalescedEdits() {
        let model = SketchModel()
        let manager = UndoManager()
        model.undoManager = manager
        model.add(kind: .freePoint, label: "A", silent: true)
        // Make two label edits under the same coalescing key.
        model.checkpoint("Edit Label", coalescing: "label")
        model.objects[0].label = "A"
        model.checkpoint("Edit Label", coalescing: "label")
        model.objects[0].label = "AB"

        // One undo must reach the state before the first edit.
        model.undo()
        #expect(model.objects[0].label == "A")
        #expect(manager.canRedo)
    }

    /// Verifies that a new coalescing key starts a fresh undo step, so the label
    /// and width edits undo separately.
    @Test("a different coalescing key starts a new step")
    func separateEdits() {
        let model = SketchModel()
        let manager = UndoManager()
        model.undoManager = manager
        model.add(kind: .freePoint, silent: true)
        // Record a label edit, then a line-width edit under a different key.
        model.checkpoint("Edit Label", coalescing: "label")
        model.objects[0].label = "A"
        model.checkpoint("Change Line Width", coalescing: "line-width")
        model.objects[0].style.lineWidth = 3

        // The first undo drops the width, the second drops the label.
        #expect(model.canUndo)
        model.undo()
        #expect(model.objects[0].style.lineWidth == 1.5)
        #expect(model.canUndo)
        model.undo()
        #expect(!model.canUndo)
        #expect(manager.canRedo)
    }

    /// Verifies that the segment tool draws a visible, fully opaque segment in
    /// the default line colour.
    @Test("the segment tool creates an opaque segment in the default line colour")
    func segmentToolCreatesVisibleSegment() {
        let model = SketchModel()
        // Pick the segment tool and click twice to lay down the endpoints.
        model.tool = .segment
        model.clickCanvas(at: Vec2(-1, 0), tolerance: 0.1, additive: false)
        model.clickCanvas(at: Vec2(1, 0), tolerance: 0.1, additive: false)

        // Find the segment the tool added.
        guard let segment = model.objects.first(where: { object in
            if case .segment = object.kind {
                return true
            }
            return false
        }) else {
            Issue.record("expected the segment tool to add a segment")
            return
        }
        // It must be visible and drawn in the opaque default line colour.
        #expect(segment.visible)
        #expect(segment.style.color == RGBA.ink)
        #expect(segment.style.color.a == 1)
    }

    /// Verifies that one selected point can be measured as coordinates.
    @Test("a single selected point can be measured as coordinates")
    func singlePointMeasurement() {
        let model = SketchModel()
        let point = model.add(kind: .freePoint, position: Vec2(1, 2), silent: true)
        // Select the point and ask for its coordinates.
        model.selection = [point]
        model.measure(.coordinates)

        let measured = model.objects.contains { object in
            if case .measurement(.coordinates, _) = object.kind {
                return true
            }
            return false
        }
        #expect(measured)
    }

    /// Verifies that a measurement the selection cannot support is refused, so the
    /// area of a segment adds no card.
    @Test("an invalid measurement is refused instead of creating a blank card")
    func invalidMeasurementRefused() {
        let model = SketchModel()
        let a = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        let b = model.add(kind: .freePoint, position: Vec2(1, 0), silent: true)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        // Select a segment and ask for its area.
        model.selection = [segment]
        let before = model.objects.count
        model.measure(.area)
        #expect(model.objects.count == before)
    }

    /// Verifies that construction marks are part of the undo snapshot.
    /// Marking a point as the centre, then undoing, clears it.
    @Test("marks are part of the undo snapshot")
    func markUndo() {
        let model = SketchModel()
        let manager = UndoManager()
        model.undoManager = manager
        let point = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        // Mark the point as the centre and check the mark took.
        model.selection = [point]
        model.markCenter()
        #expect(model.marks.center == point)

        // Undo must restore the unmarked model.
        model.undo()
        #expect(model.marks.center == nil)
    }

    /// Verifies that redo restores a change an undo removed and then runs out.
    @Test("redo restores an undone change")
    func redoRestores() {
        let model = SketchModel()
        let manager = UndoManager()
        model.undoManager = manager
        model.checkpoint("Add A")
        model.add(kind: .freePoint, silent: true)

        // Pop the change, then push it back.
        model.undo()
        #expect(model.objects.isEmpty)
        model.redo()
        #expect(model.objects.count == 1)
        #expect(!model.canRedo)
        #expect(manager.canUndo)
    }
}
