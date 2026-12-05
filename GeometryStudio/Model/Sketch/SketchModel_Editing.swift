// Editing: selection, dragging, labels, duplicate, copy/paste and ordering.

import AppKit
import SwiftUI

/// Objects copied to the pasteboard. The payload carries parent objects too,
/// so pasting into another document keeps constructions intact.
private struct CopiedObjectPayload: Codable {
    var objects: [SketchObject]
}

private let sketchObjectPasteboardType =
    NSPasteboard.PasteboardType("com.geometrystudio.gsp.objects")

extension SketchModel {

    // MARK: selection

    /// Returns whether the object with this id is in the selection.
    func isSelected(_ id: UUID) -> Bool {
        selection.contains(id)
    }

    /// Adds or removes one object from the selection; a grouped object expands
    /// to its whole group. `additive` toggles the group, otherwise it becomes
    /// the only selection. Clears the status message.
    func select(_ id: UUID, additive: Bool = false) {
        let ids = expandedSelection([id])
        if additive {
            let allSelected = ids.allSatisfy(selection.contains)
            if allSelected {
                selection.removeAll { ids.contains($0) }
            } else {
                for member in ids where !selection.contains(member) {
                    selection.append(member)
                }
            }
        } else {
            selection = ids
        }
        statusMessage = ""
    }

    /// Expands a list of ids to include every member of any group it touches,
    /// preserving first-seen order.
    func expandedSelection(_ ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        var result: [UUID] = []
        for id in ids {
            let members: [UUID]
            if let group = objectByID(id)?.groupID {
                members = objects.filter { $0.groupID == group }.map(\.id)
            } else {
                members = [id]
            }
            for member in members where !seen.contains(member) {
                seen.insert(member)
                result.append(member)
            }
        }
        return result
    }

    /// Returns the group id for an object, or nil when it is ungrouped.
    func groupID(for id: UUID) -> UUID? {
        objectByID(id)?.groupID
    }

    /// True when at least two selected objects can be grouped.
    var canGroupSelection: Bool {
        expandedSelection(selection).count >= 2
    }

    /// True when the selection contains an object that belongs to a group.
    var canUngroupSelection: Bool {
        selection.contains { objectByID($0)?.groupID != nil }
    }

    /// True when every selected object shares one group id.
    var selectionIsSingleGroup: Bool {
        let groups = Set(selection.compactMap { objectByID($0)?.groupID })
        return groups.count == 1 && selection.count >= 2
    }

    /// Groups the current selection under one new id. Grouping a member of an
    /// existing group brings the whole existing group along.
    func groupSelection() {
        let ids = expandedSelection(selection)
        guard ids.count >= 2 else {
            statusMessage = "Select at least two objects to group"
            return
        }
        checkpoint("Group Selection")
        let group = UUID()
        for i in objects.indices where ids.contains(objects[i].id) {
            objects[i].groupID = group
        }
        selection = ids
        statusMessage = "Grouped \(ids.count) objects"
    }

    /// Removes every selected group from its members. Loose objects are left
    /// alone, so a mixed selection ungroups only the grouped items.
    func ungroupSelection() {
        let groups = Set(selection.compactMap { objectByID($0)?.groupID })
        guard !groups.isEmpty else {
            statusMessage = "Select a group to ungroup"
            return
        }
        checkpoint("Ungroup Selection")
        let members = Set(objects.filter { object in
            guard let group = object.groupID else { return false }
            return groups.contains(group)
        }.map(\.id))
        for i in objects.indices where members.contains(objects[i].id) {
            objects[i].groupID = nil
        }
        selection = expandedSelection(selection)
        statusMessage = "Ungrouped \(members.count) object\(members.count == 1 ? "" : "s")"
    }

    /// Empties the selection without touching the objects.
    func clearSelection() {
        selection = []
    }

    /// Selects every visible object, leaving hidden ones out.
    func selectAll() {
        selection = objects.filter(\.visible).map(\.id)
    }

    /// Deletes the selected objects and everything built on them. Locked objects
    /// are skipped; a locked-only selection reports why nothing happened.
    func deleteSelection() {
        guard !selection.isEmpty else {
            return
        }
        // Drop locked objects and stop if none are editable.
        let unlocked = selection.filter { objectByID($0)?.isLocked != true }
        guard !unlocked.isEmpty else {
            statusMessage = "Locked objects cannot be deleted"
            return
        }
        checkpoint(unlocked.count == 1 ? "Delete Object" : "Delete \(unlocked.count) Objects")
        // Collect the transitive dependents so the whole construction goes.
        var doomed = Set(unlocked)
        var changed = true
        while changed {
            changed = false
            for object in objects where !doomed.contains(object.id) && !object.isLocked {
                if parents(of: object).contains(where: { doomed.contains($0) }) {
                    doomed.insert(object.id)
                    changed = true
                }
            }
        }
        // Remove the objects and reset the editing state.
        objects.removeAll { doomed.contains($0.id) }
        if let animated = animationPointID, doomed.contains(animated) {
            stopAnimationClock()
            animationPointID = nil
        }
        pruneMarks(removing: doomed)
        selection = []
        draft = []
        statusMessage = "Deleted \(doomed.count) object\(doomed.count == 1 ? "" : "s")"
    }

    /// The objects this object is built from, in the order its kind stores them.
    /// Cascade deletes, duplicate ordering and drag exclusions all read this list.
    func parents(of object: SketchObject) -> [UUID] {
        switch object.kind {
        case .freePoint, .caption, .functionPlot, .calculation:
            return []
        case .pointOnPath(let p, _):
            return [p]
        case .midpoint(let a, let b):
            return [a, b]
        case .intersection(let a, let b, _):
            return [a, b]
        case .segment(let a, let b), .ray(let a, let b), .line(let a, let b):
            return [a, b]
        case .perpendicular(let l, let p), .parallel(let l, let p):
            return [l, p]
        case .angleBisector(let a, let v, let c):
            return [a, v, c]
        case .circle(let c, let t):
            return [c, t]
        case .circleRadius(let c, _):
            return [c]
        case .arcOnCircle(let circle, let start, let end):
            return [circle, start, end]
        case .arcThroughPoints(let a, let b, let c):
            return [a, b, c]
        case .polygon(let v):
            return v
        case .angle(let a, let v, let c):
            return [a, v, c]
        case .measurement(_, let refs):
            return refs
        case .table(let driver, let measures):
            return [driver] + measures
        case .transformed(let s, let spec):
            var out = [s]
            if let r = spec.reference {
                out.append(r)
            }
            if let r = spec.secondReference {
                out.append(r)
            }
            if let mark = spec.angleMark {
                out.append(contentsOf: [mark.a, mark.vertex, mark.c])
            }
            if let mark = spec.ratioMark {
                out.append(contentsOf: [mark.first, mark.second])
            }
            return out
        case .locus(let driver, let target):
            return [driver, target]
        case .parameter, .graph:
            return []
        case .construction(let kind):
            switch kind {
            case .perpendicularBisector(let a, let b):
                return [a, b]
            case .tangentPointToCircle(let point, let circle, _):
                return [point, circle]
            case .tangentCircleToCircle(let a, let b, _):
                return [a, b]
            case .radicalAxis(let a, let b):
                return [a, b]
            }
        case .vector(let kind):
            switch kind {
            case .fromPoints(let from, let to):
                return [from, to]
            case .sum(let a, let b, _):
                return [a, b]
            }
        case .coordinateSystem(_, let origin, _, _):
            return [origin]
        }
    }

    /// The evaluator's written definition of the object, as the inspector and
    /// the label builder show it.
    func definition(for object: SketchObject) -> String {
        let eval = evaluator()
        return eval.definition(of: object.id)
    }

    /// The definition with the name removed, for the inspector header where the
    /// name is the title. Free points show the kind only because Position shows
    /// their coordinates; parameters show their value and range.
    func headerDefinition(for object: SketchObject) -> String {
        let definition = definition(for: object)
        // The Position fields already show x and y, so the header names the
        // kind only.
        if case .freePoint = object.kind {
            return "Free point"
        }
        if case .parameter = object.kind {
            // The name is the title; keep the value and range only.
            if let separator = definition.range(of: " = ") {
                return "Value " + String(definition[separator.upperBound...])
            }
            return definition
        }
        let name = shortName(for: object)
        guard !name.isEmpty else {
            return definition
        }
        for token in [" \(name) ", " \(name)"] {
            if let range = definition.range(of: token) {
                return definition.replacingCharacters(in: range, with: " ")
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        return definition
    }

    /// Hides the selected objects that are not locked, as one undo step named
    /// after the object count.
    func hideSelection() {
        guard !selection.isEmpty else {
            return
        }
        // Skip locked objects and refuse when none are editable.
        let editable = selection.filter { objectByID($0)?.isLocked != true }
        guard !editable.isEmpty else {
            statusMessage = "Locked objects cannot be hidden"
            return
        }
        checkpoint(editable.count == 1 ? "Hide Object" : "Hide \(editable.count) Objects")
        for id in editable {
            if let i = index(of: id) {
                objects[i].visible = false
            }
        }
        selection = []
        statusMessage = "Objects hidden"
    }

    /// Makes every hidden object visible again, in one undo step.
    func showAll() {
        checkpoint("Show All Objects")
        for i in objects.indices {
            objects[i].visible = true
        }
        statusMessage = "All hidden objects are visible again"
    }

    /// Flips the label visibility of the given objects, skipping locked ones.
    func toggleLabels(for ids: [UUID]) {
        guard !ids.isEmpty else {
            return
        }
        checkpoint("Toggle Labels")
        for id in ids {
            if let i = index(of: id), !objects[i].isLocked {
                objects[i].showLabel.toggle()
            }
        }
    }

    // MARK: labels

    /// The world point where an object's label hangs. Measurements, calculations,
    /// captions, angles and tables use the anchor; point-like objects add their offset.
    func labelAnchor(for object: SketchObject) -> Vec2? {
        switch object.kind {
        case .measurement, .calculation, .caption, .angle, .table:
            return evaluated(object.id).anchor
        default:
            guard object.isPointLike else {
                return nil
            }
            return evaluated(object.id).point.map { $0 + object.offset }
        }
    }

    /// The world rectangle a label occupies, or nil when labels are off or the
    /// object is hidden or unanchored. The evaluated text is used so an angle or
    /// measurement card is draggable across its whole value, not just its name.
    func labelBounds(for object: SketchObject) -> WorldRect? {
        guard settings.showLabels, object.visible, object.showLabel else {
            return nil
        }
        let result = evaluated(object.id)
        let text = result.text ?? object.label
        guard !text.isEmpty else {
            return nil
        }
        let anchor: Vec2?
        if let resultAnchor = result.anchor {
            anchor = resultAnchor
        } else if let point = result.point {
            anchor = point + object.offset
        } else {
            anchor = nil
        }
        guard let anchor else {
            return nil
        }
        return textBounds(text: text, anchor: anchor)
    }

    /// Returns the topmost visible label under the pointer; labels drag on their
    /// own so a letter can move without its point. The hit area is the bounds
    /// grown by `tolerance`, at least 0.05 so small labels stay clickable.
    func hitTestLabel(_ p: Vec2, tolerance: Double) -> UUID? {
        for object in objects.reversed() where object.visible {
            if let bounds = labelBounds(for: object),
               bounds.inset(-max(tolerance, 0.05)).contains(p) {
                return object.id
            }
        }
        return nil
    }

    /// Sets the label text of an object, or a caption's text. Locked objects are
    /// ignored and repeated edits on the same id coalesce into one undo step.
    func setLabelText(_ id: UUID, _ text: String) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        checkpoint("Edit Label", coalescing: "label-\(id)")
        if case .caption = objects[i].kind {
            objects[i].kind = .caption(text)
        } else {
            objects[i].label = text
        }
    }

    // MARK: locking and layers

    /// Locks the selection, or unlocks it when every selected object is already
    /// locked, in one undo step.
    func toggleLockSelection() {
        guard !selection.isEmpty else {
            return
        }
        let allLocked = selectedObjects.allSatisfy(\.isLocked)
        checkpoint(allLocked ? "Unlock Objects" : "Lock Objects")
        for i in objects.indices where selection.contains(objects[i].id) {
            objects[i].isLocked = !allLocked
        }
        statusMessage = allLocked ? "Objects unlocked" : "Objects locked"
    }

    /// Moves the selected objects above everything else in draw order.
    func bringSelectionToFront() {
        reorderSelection(toFront: true)
    }

    /// Moves the selected objects below everything else in draw order.
    func sendSelectionToBack() {
        reorderSelection(toFront: false)
    }

    /// Rebuilds the object array with the selection at the front or the back,
    /// renumbering stored orders from 1 to match array position.
    private func reorderSelection(toFront: Bool) {
        guard !selection.isEmpty else {
            return
        }
        checkpoint(toFront ? "Bring to Front" : "Send to Back")
        let selected = objects.filter { selection.contains($0.id) }
        let others = objects.filter { !selection.contains($0.id) }
        var ordered = toFront ? others + selected : selected + others
        for index in ordered.indices {
            ordered[index].order = index + 1
        }
        objects = ordered
        statusMessage = toFront ? "Selection moved to the front" : "Selection moved to the back"
    }

    // MARK: duplicate, copy and paste

    var canPasteObjects: Bool {
        NSPasteboard.general.data(forType: sketchObjectPasteboardType) != nil
    }

    /// Writes the selection and its parents to the pasteboard as JSON.
    /// A failed encode is reported in the status bar rather than thrown.
    func copySelection() {
        guard let payload = copyPayload() else {
            statusMessage = "Select objects to copy"
            return
        }
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(payload) else {
            statusMessage = "Could not copy the selection"
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(data, forType: sketchObjectPasteboardType)
        statusMessage = "Copied \(payload.objects.count) object\(payload.objects.count == 1 ? "" : "s")"
    }

    /// Copies the selection, then deletes it once the pasteboard holds it.
    func cutSelection() {
        copySelection()
        guard canPasteObjects else {
            return
        }
        deleteSelection()
    }

    /// Pastes the copied objects, nudged by 0.6 world units unless `inPlace`.
    /// Returns the new ids, which also become the selection.
    @discardableResult
    func pasteObjects(inPlace: Bool = false) -> [UUID] {
        guard let data = NSPasteboard.general.data(forType: sketchObjectPasteboardType),
              let payload = try? JSONDecoder().decode(CopiedObjectPayload.self, from: data) else {
            statusMessage = "There are no copied objects"
            return []
        }
        let offset = inPlace ? Vec2.zero : Vec2(0.6, -0.6)
        let pasted = insertCopied(payload, offset: offset, action: inPlace ? "Paste in Place" : "Paste Objects")
        statusMessage = "Pasted \(pasted.count) object\(pasted.count == 1 ? "" : "s")"
        return pasted
    }

    /// Duplicates the selection in place, offset by 0.6 world units.
    /// Returns the new ids, which also become the selection.
    @discardableResult
    func duplicateSelection() -> [UUID] {
        guard let payload = copyPayload() else {
            statusMessage = "Select objects to duplicate"
            return []
        }
        let duplicated = insertCopied(payload, offset: Vec2(0.6, -0.6), action: "Duplicate Objects")
        statusMessage = "Duplicated \(duplicated.count) object\(duplicated.count == 1 ? "" : "s")"
        return duplicated
    }

    /// Collects the selection and all its parents into a payload in draw order,
    /// walking parents transitively so a pasted copy keeps its construction.
    private func copyPayload() -> CopiedObjectPayload? {
        guard !selection.isEmpty else {
            return nil
        }
        // Walk up the parent graph until no new object appears.
        var included = Set<UUID>()
        var pending = selection
        while let id = pending.popLast() {
            guard !included.contains(id), let object = objectByID(id) else {
                continue
            }
            included.insert(id)
            pending.append(contentsOf: parents(of: object))
        }
        let copied = objects
            .filter { included.contains($0.id) }
            .sorted { $0.order < $1.order }
        guard !copied.isEmpty else {
            return nil
        }
        return CopiedObjectPayload(objects: copied)
    }

    /// Adds a copy of every payload object with fresh ids and remapped parents.
    /// Copies land above the stack, are nudged by `offset`, start unlocked and
    /// keep a unique label.
    private func insertCopied(_ payload: CopiedObjectPayload,
                              offset: Vec2,
                              action: String) -> [UUID] {
        guard !payload.objects.isEmpty else {
            return []
        }
        checkpoint(action)
        // Give each original a new id before any kind is rewritten.
        var identifiers: [UUID: UUID] = [:]
        for object in payload.objects {
            identifiers[object.id] = UUID()
        }
        let baseOrder = (objects.map(\.order).max() ?? 0) + 1
        // Copies keep the grouping structure but never join the originals.
        var groups: [UUID: UUID] = [:]
        // Copy each object with remapped parents and the shared offset.
        var newIDs: [UUID] = []
        for (index, original) in payload.objects.enumerated() {
            var object = original
            object.id = identifiers[original.id] ?? UUID()
            object.kind = remappedKind(original.kind, using: identifiers)
            object.label = uniqueCopiedLabel(original)
            if let position = object.position {
                object.position = position + offset
            }
            if let group = object.groupID {
                if let copy = groups[group] {
                    object.groupID = copy
                } else {
                    let copy = UUID()
                    groups[group] = copy
                    object.groupID = copy
                }
            }
            object.order = baseOrder + index
            object.isLocked = false
            objects.append(object)
            newIDs.append(object.id)
        }
        // Hand the selection to the copies.
        selection = newIDs
        return newIDs
    }

    /// Keeps the original label when it is still unique. Points get the next free
    /// letter; other objects a numeric suffix such as "d 2" so calculation
    /// variables do not collide.
    func uniqueCopiedLabel(_ original: SketchObject) -> String {
        let label = original.label
        guard !label.isEmpty else {
            return label
        }
        let used = Set(objects.map(\.label))
        guard used.contains(label) else {
            return label
        }
        switch original.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return nextPointLabel()
        default:
            var index = 2
            while used.contains("\(label) \(index)") {
                index += 1
            }
            return "\(label) \(index)"
        }
    }

    /// Rewrites every parent id inside a kind through the copy map. Ids outside
    /// the payload are left alone, so the copy still resolves them.
    func remappedKind(_ kind: ObjectKind, using map: [UUID: UUID]) -> ObjectKind {
        /// Maps a parent id to its copy, leaving ids outside the payload alone.
        func m(_ id: UUID) -> UUID {
            map[id] ?? id
        }
        switch kind {
        case .freePoint:
            return .freePoint
        case .pointOnPath(let path, let param):
            return .pointOnPath(path: m(path), param: param)
        case .midpoint(let a, let b):
            return .midpoint(a: m(a), b: m(b))
        case .intersection(let a, let b, let index):
            return .intersection(a: m(a), b: m(b), index: index)
        case .segment(let a, let b):
            return .segment(a: m(a), b: m(b))
        case .ray(let a, let b):
            return .ray(a: m(a), b: m(b))
        case .line(let a, let b):
            return .line(a: m(a), b: m(b))
        case .perpendicular(let line, let point):
            return .perpendicular(line: m(line), point: m(point))
        case .parallel(let line, let point):
            return .parallel(line: m(line), point: m(point))
        case .angleBisector(let a, let vertex, let c):
            return .angleBisector(a: m(a), vertex: m(vertex), c: m(c))
        case .circle(let center, let through):
            return .circle(center: m(center), through: m(through))
        case .circleRadius(let center, let radius):
            return .circleRadius(center: m(center), radius: radius)
        case .arcOnCircle(let circle, let start, let end):
            return .arcOnCircle(circle: m(circle), start: m(start), end: m(end))
        case .arcThroughPoints(let a, let b, let c):
            return .arcThroughPoints(a: m(a), b: m(b), c: m(c))
        case .polygon(let vertices):
            return .polygon(vertices: vertices.map { m($0) })
        case .angle(let a, let vertex, let c):
            return .angle(a: m(a), vertex: m(vertex), c: m(c))
        case .measurement(let measure, let refs):
            return .measurement(measure, refs: refs.map { m($0) })
        case .calculation(let expression):
            return .calculation(expression)
        case .caption(let text):
            return .caption(text)
        case .functionPlot(let expression):
            return .functionPlot(expression)
        case .transformed(let source, let spec):
            var copied = spec
            copied.reference = spec.reference.map { m($0) }
            copied.secondReference = spec.secondReference.map { m($0) }
            if let mark = spec.angleMark {
                copied.angleMark = AngleMark(a: m(mark.a), vertex: m(mark.vertex), c: m(mark.c))
            }
            if let mark = spec.ratioMark {
                copied.ratioMark = RatioMark(first: m(mark.first), second: m(mark.second))
            }
            return .transformed(source: m(source), spec: copied)
        case .locus(let driver, let target):
            return .locus(driver: m(driver), target: m(target))
        case .parameter(let value, let minimum, let maximum):
            return .parameter(value: value, minimum: minimum, maximum: maximum)
        case .construction(let construction):
            switch construction {
            case .perpendicularBisector(let a, let b):
                return .construction(.perpendicularBisector(a: m(a), b: m(b)))
            case .tangentPointToCircle(let point, let circle, let index):
                return .construction(.tangentPointToCircle(point: m(point),
                                                           circle: m(circle),
                                                           index: index))
            case .tangentCircleToCircle(let a, let b, let index):
                return .construction(.tangentCircleToCircle(a: m(a), b: m(b), index: index))
            case .radicalAxis(let a, let b):
                return .construction(.radicalAxis(a: m(a), b: m(b)))
            }
        case .vector(let vector):
            switch vector {
            case .fromPoints(let from, let to):
                return .vector(.fromPoints(from: m(from), to: m(to)))
            case .sum(let a, let b, let subtract):
                return .vector(.sum(a: m(a), b: m(b), subtract: subtract))
            }
        case .coordinateSystem(let coordinateKind, let origin, let step, let unit):
            return .coordinateSystem(kind: coordinateKind,
                                     origin: m(origin),
                                     step: step,
                                     unit: unit)
        case .graph(let feature):
            return .graph(feature)
        case .table(let driver, let measures):
            return .table(driver: m(driver), measures: measures.map { m($0) })
        }
    }

}

extension SketchModel {

    // MARK: drag

    /// The moved object plus everything that derives from it, followed
    /// transitively. These are excluded from snapping so a point does not chase
    /// itself.
    func dependentIDs(of id: UUID) -> Set<UUID> {
        var included: Set<UUID> = [id]
        var changed = true
        while changed {
            changed = false
            for object in objects where !included.contains(object.id) {
                if parents(of: object).contains(where: { included.contains($0) }) {
                    included.insert(object.id)
                    changed = true
                }
            }
        }
        return included
    }

    /// Starts a drag on the point under the pointer and returns its id. Only free
    /// points and points on a path can drag; a hit records the drag exclusions.
    func beginDrag(at p: Vec2, tolerance: Double) -> UUID? {
        guard let hit = hitTest(p, tolerance: tolerance), let object = objectByID(hit),
              !object.isLocked else {
            return nil
        }
        switch object.kind {
        case .freePoint, .pointOnPath:
            dragSnapExclusions = dependentIDs(of: hit)
            return hit
        default:
            return nil
        }
    }

    /// Moves a free point to an exact world position from the inspector or the
    /// coordinate field. Only free points qualify, and non-finite coordinates are
    /// rejected before any checkpoint is taken.
    func moveFreePoint(_ id: UUID, to p: Vec2, coalescing key: String? = nil) {
        guard let i = index(of: id), !objects[i].isLocked,
              case .freePoint = objects[i].kind,
              p.x.isFinite, p.y.isFinite else {
            return
        }
        checkpoint("Move Point", coalescing: key)
        objects[i].position = p
        recordTraceSamples()
    }

    /// Drags a free or path point towards the pointer and returns where it landed.
    /// With `smartTolerance` above zero the target comes from smart snapping minus
    /// the drag exclusions. A point on a circle stays on it, in 15° steps when
    /// snapping is on.
    @discardableResult
    func dragPoint(_ id: UUID, to p: Vec2, smartTolerance: Double = 0) -> Vec2? {
        guard let i = index(of: id), !objects[i].isLocked else {
            return nil
        }
        // Resolve the target from smart snapping or plain snapping.
        let target: Vec2
        if smartTolerance > 0 {
            let exclusions = dragSnapExclusions.isEmpty ? Set([id]) : dragSnapExclusions
            let smart = smartSnappedPoint(p, tolerance: smartTolerance,
                                          excluding: exclusions)
            target = smart.point
            smartGuides = smart.guides
        } else {
            target = snapped(p)
            smartGuides = []
        }
        switch objects[i].kind {
        case .freePoint:
            objects[i].position = target
            recordTraceSamples()
            return target
        case .pointOnPath(let parent, let oldParam):
            // Keep the point on its path and store the new parameter.
            var e = evaluator()
            guard let path = e.path(parent) else {
                return nil
            }
            var pointOnPath = target
            if settings.snap, case .circle(let c, _) = path {
                let a = atan2(pointOnPath.y - c.y, pointOnPath.x - c.x)
                let radius = c.distance(to: pointOnPath)
                pointOnPath = c + Vec2(cos(a), sin(a)) * radius
                // Round the drag angle to 15° buckets; on a cardinal direction keep the
                // previous x or y so the point does not jitter.
                let bucket = ((Int((a / (Double.pi / 12)).rounded()) % 12) + 12) % 12
                if let old = path.point(at: oldParam) {
                    if bucket == 0 {
                        let dy = old.y - c.y
                        let dx = max(radius * radius - dy * dy, 0).squareRoot()
                        pointOnPath = Vec2(c.x + (cos(a) >= 0 ? dx : -dx), old.y)
                    } else if bucket == 6 {
                        let dx = old.x - c.x
                        let dy = max(radius * radius - dx * dx, 0).squareRoot()
                        pointOnPath = Vec2(old.x, c.y + (sin(a) >= 0 ? dy : -dy))
                    }
                }
            }
            let param = path.nearestParam(to: pointOnPath)
            objects[i].kind = .pointOnPath(path: parent, param: param)
            recordTraceSamples()
            return pointOnPath
        default:
            return nil
        }
    }

    /// Moves an object by a world delta: free points and captions move position,
    /// measurements, calculations, angles and tables move their label offset, and
    /// other kinds ignore it.
    func translateObject(_ id: UUID, by delta: Vec2) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        switch objects[i].kind {
        case .freePoint, .caption:
            objects[i].position = (objects[i].position ?? .zero) + delta
        case .measurement, .calculation, .angle, .table:
            objects[i].offset = objects[i].offset + delta
        default:
            break
        }
    }

    /// Stores where an object's label sits relative to its anchor, in world units.
    func setLabelOffset(_ id: UUID, _ offset: Vec2) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        objects[i].offset = offset
    }

    /// Places a caption at an exact world position.
    func setCaptionPosition(_ id: UUID, _ position: Vec2) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        objects[i].position = position
    }

    /// Replaces the text of a caption, in one undo step.
    func setCaptionText(_ id: UUID, _ text: String) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        if case .caption = objects[i].kind {
            checkpoint("Edit Text")
            objects[i].kind = .caption(text)
        }
    }

    /// Nudges a label by a world delta: measurements, calculations, angles and
    /// tables move their offset, captions their position.
    func moveLabel(_ id: UUID, by delta: Vec2) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        if case .measurement = objects[i].kind {
            objects[i].offset = objects[i].offset + delta
        } else if case .calculation = objects[i].kind {
            objects[i].offset = objects[i].offset + delta
        } else if case .caption = objects[i].kind {
            objects[i].position = (objects[i].position ?? .zero) + delta
        } else if case .angle = objects[i].kind {
            objects[i].offset = objects[i].offset + delta
        } else if case .table = objects[i].kind {
            objects[i].offset = objects[i].offset + delta
        }
    }

}
