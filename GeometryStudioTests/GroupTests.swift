// Tests for grouping objects so they select and move together.

import Foundation
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Grouping")
struct GroupTests {
    /// Builds two free points joined by a segment, all ungrouped.
    private func groupedModel() -> (SketchModel, UUID, UUID, UUID) {
        let model = SketchModel()
        let a = model.add(kind: .freePoint, label: "A", position: Vec2(-1, 0), silent: true)
        let b = model.add(kind: .freePoint, label: "B", position: Vec2(1, 0), silent: true)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        return (model, a, b, segment)
    }

    /// Verifies that grouping shares one id and selecting any member selects
    /// the whole group.
    @Test("selecting one group member selects every member")
    func selectionExpands() {
        let (model, a, b, segment) = groupedModel()
        model.selection = [a, b, segment]
        model.groupSelection()

        let group = model.groupID(for: a)
        #expect(group != nil)
        #expect(model.groupID(for: b) == group)
        #expect(model.groupID(for: segment) == group)
        #expect(model.selectionIsSingleGroup)
        #expect(model.canUngroupSelection)

        model.selection = []
        model.select(b)
        #expect(Set(model.selection) == Set([a, b, segment]))
    }

    /// Verifies that one drag moves every free point behind a group.
    @Test("a grouped selection moves as one")
    func groupMovesTogether() {
        let (model, a, b, _) = groupedModel()
        model.selection = [a, b]
        model.groupSelection()

        model.selection = []
        model.select(a)
        let positions = model.movablePositions(for: model.selection)
        #expect(positions.count == 2)
        model.translateMovablePoints(positions, by: Vec2(2.5, -1.5))

        #expect(model.objectByID(a)?.position == Vec2(1.5, -1.5))
        #expect(model.objectByID(b)?.position == Vec2(3.5, -1.5))
    }

    /// Verifies that ungrouping clears the shared id but keeps the selection.
    @Test("ungrouping releases every member")
    func ungroup() {
        let (model, a, b, segment) = groupedModel()
        model.selection = [a, b, segment]
        model.groupSelection()
        model.ungroupSelection()

        #expect(model.groupID(for: a) == nil)
        #expect(model.groupID(for: b) == nil)
        #expect(model.groupID(for: segment) == nil)
        #expect(model.selection.count == 3)
        #expect(!model.canUngroupSelection)
    }

    /// Verifies that grouping survives the document round trip.
    @Test("group ids round-trip with the document")
    func persistence() throws {
        let (model, a, b, segment) = groupedModel()
        model.selection = [a, b, segment]
        model.groupSelection()
        let group = try #require(model.groupID(for: a))

        var document = SketchDocument()
        document.objects = model.objects
        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)
        let copied = try #require(decoded.objects.first { $0.id == a })
        #expect(copied.groupID == group)
    }

    /// Verifies that duplicating a group creates a fresh group id, so the copy
    /// and the original move independently.
    @Test("duplicating a group gives the copy a new group id")
    func duplicateRemapsGroup() throws {
        let (model, a, b, _) = groupedModel()
        model.selection = [a, b]
        model.groupSelection()
        let originalGroup = try #require(model.groupID(for: a))

        model.selection = []
        model.select(a)
        let copies = model.duplicateSelection()
        #expect(copies.count == 2)
        let copiedGroups = Set(copies.compactMap { model.groupID(for: $0) })
        #expect(copiedGroups.count == 1)
        let copiedGroup = try #require(copiedGroups.first)
        #expect(copiedGroup != originalGroup)
    }
}
