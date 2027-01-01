// Editing: selection, labels, locking, layers and ordering.


import Foundation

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
            statusMessage = Strings.Status.selectObjectsToGroup
            return
        }
        checkpoint(String(localized: "Group Selection"))
        let group = UUID()
        for i in objects.indices where ids.contains(objects[i].id) {
            objects[i].groupID = group
        }
        selection = ids
        statusMessage = Strings.Status.objectsGrouped(ids.count)
    }

    /// Removes every selected group from its members. Loose objects are left
    /// alone, so a mixed selection ungroups only the grouped items.
    func ungroupSelection() {
        let groups = Set(selection.compactMap { objectByID($0)?.groupID })
        guard !groups.isEmpty else {
            statusMessage = Strings.Status.selectAGroupToUngroup
            return
        }
        checkpoint(String(localized: "Ungroup Selection"))
        let members = Set(objects.filter { object in
            guard let group = object.groupID else { return false }
            return groups.contains(group)
        }.map(\.id))
        for i in objects.indices where members.contains(objects[i].id) {
            objects[i].groupID = nil
        }
        selection = expandedSelection(selection)
        statusMessage = Strings.Status.objectsUngrouped(members.count)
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
            statusMessage = Strings.Status.lockedObjectsCannotBeDeleted
            return
        }
        checkpoint(Strings.Undo.delete(unlocked.count))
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
        statusMessage = Strings.Status.objectsDeleted(doomed.count)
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
            return String(localized: "Free point")
        }
        if case .parameter = object.kind {
            // The name is the title; keep the value and range only.
            if let separator = definition.range(of: " = ") {
                return String(format: String(localized: "Value %@"),
                              String(definition[separator.upperBound...]))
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
            statusMessage = Strings.Status.lockedObjectsCannotBeHidden
            return
        }
        checkpoint(Strings.Undo.hide(editable.count))
        for id in editable {
            if let i = index(of: id) {
                objects[i].visible = false
            }
        }
        selection = []
        statusMessage = Strings.Status.objectsHidden
    }

    /// Hides one object directly for a Layers row action without changing the
    /// current selection.
    func hideObject(_ id: UUID) {
        guard let i = index(of: id), !objects[i].isLocked, objects[i].visible else {
            return
        }
        checkpoint(Strings.Undo.hide(1))
        objects[i].visible = false
        statusMessage = Strings.Status.objectsHidden
    }

    /// Makes every hidden object visible again, in one undo step.
    func showAll() {
        checkpoint(String(localized: "Show All Objects"))
        for i in objects.indices {
            objects[i].visible = true
        }
        statusMessage = Strings.Status.allHiddenObjectsVisible
    }

    /// Flips the label visibility of the given objects, skipping locked ones.
    func toggleLabels(for ids: [UUID]) {
        guard !ids.isEmpty else {
            return
        }
        checkpoint(String(localized: "Toggle Labels"))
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
    /// ignored and repeated edits on the same id coalesce into one undo step. A
    /// non-empty name turns the label on, so naming an unnamed object shows it.
    func setLabelText(_ id: UUID, _ text: String) {
        guard let i = index(of: id), !objects[i].isLocked else {
            return
        }
        checkpoint(String(localized: "Edit Label"), coalescing: "label-\(id)")
        if case .caption = objects[i].kind {
            objects[i].kind = .caption(text)
        } else {
            objects[i].label = text
            if !text.isEmpty {
                objects[i].showLabel = true
            }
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
        checkpoint(allLocked ? Strings.Undo.unlockObjects : Strings.Undo.lockObjects)
        for i in objects.indices where selection.contains(objects[i].id) {
            objects[i].isLocked = !allLocked
        }
        statusMessage = allLocked ? Strings.Status.objectsUnlocked : Strings.Status.objectsLocked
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
        checkpoint(toFront ? Strings.Undo.bringToFront : Strings.Undo.sendToBack)
        let selected = objects.filter { selection.contains($0.id) }
        let others = objects.filter { !selection.contains($0.id) }
        var ordered = toFront ? others + selected : selected + others
        for index in ordered.indices {
            ordered[index].order = index + 1
        }
        objects = ordered
        statusMessage = toFront
            ? Strings.Status.selectionMovedToFront
            : Strings.Status.selectionMovedToBack
    }

}
