// On-canvas selection transforms: movable points, bounds and handle changes.

import Foundation

extension SketchModel {

    // MARK: on-canvas selection transforms

    /// Free positions that can be moved for the current selection. Selecting a
    /// polygon, circle or measurement collects the free points its construction
    /// depends on, so handles transform the whole object rather than nothing.
    var canTransformSelection: Bool {
        movablePointIDs(for: selection).count >= 2
    }

    /// The free positions that moving the given objects would change. Walks the
    /// parents and keeps free points, captions and parameters; a locked object
    /// stops the walk.
    func movablePointIDs(for ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        var result: [UUID] = []
        var pending = ids
        while let id = pending.popLast() {
            guard !seen.contains(id), let object = objectByID(id) else {
                continue
            }
            seen.insert(id)
            guard !object.isLocked else {
                continue
            }
            switch object.kind {
            case .freePoint, .caption, .parameter:
                result.append(id)
            default:
                pending.append(contentsOf: parents(of: object))
            }
        }
        return result
    }

    /// The current positions of the free points behind one object.
    func movablePositions(for id: UUID) -> [UUID: Vec2] {
        movablePositions(for: [id])
    }

    /// The current positions of the free points behind a set of objects, dropping
    /// any without a stored position.
    func movablePositions(for ids: [UUID]) -> [UUID: Vec2] {
        var positions: [UUID: Vec2] = [:]
        for pointID in movablePointIDs(for: ids) {
            if let position = objectByID(pointID)?.position {
                positions[pointID] = position
            }
        }
        return positions
    }

    /// Whether a whole construction can be dragged by its free ancestors. Rejects
    /// locked objects and kinds that follow other state, then needs at least one
    /// movable point. Angles move as a whole through their three defining
    /// points; measurements, captions and parameters move by their label only.
    func canMoveObject(_ id: UUID) -> Bool {
        guard let object = objectByID(id), !object.isLocked else {
            return false
        }
        switch object.kind {
        case .transformed, .locus, .measurement, .calculation, .caption,
             .parameter, .graph, .functionPlot, .table:
            return false
        default:
            return !movablePositions(for: id).isEmpty
        }
    }

    /// Moves free positions by a delta from a captured starting state, so a live
    /// drag recomputes from its start rather than accumulating. Locked points are
    /// skipped and the trace samples refresh afterwards.
    func translateMovablePoints(_ base: [UUID: Vec2], by delta: Vec2) {
        for (id, start) in base {
            guard let index = index(of: id), !objects[index].isLocked else {
                continue
            }
            objects[index].position = start + delta
        }
        recordTraceSamples()
    }

    /// Nudges the free points under the selection by a world-space delta,
    /// checkpointing under "nudge-selection" so a run of arrow keys undoes as one
    /// step.
    func nudgeSelection(by delta: Vec2) {
        guard !selection.isEmpty, delta.x.isFinite, delta.y.isFinite else {
            return
        }
        let positions = movablePositions(for: selection)
        guard !positions.isEmpty else {
            return
        }
        checkpoint(String(localized: "Nudge Selection"), coalescing: "nudge-selection")
        translateMovablePoints(positions, by: delta)
    }

    /// The world rectangle around the selection's movable points, or nil without
    /// two of them. A degenerate width or height is widened to 0.6 world units so
    /// the handles stay grabbable.
    func movableSelectionBounds() -> WorldRect? {
        guard canTransformSelection else {
            return nil
        }
        let points = movablePointIDs(for: selection).compactMap { id -> Vec2? in
            objectByID(id)?.position
        }
        guard var box = points.first.map({
            WorldRect(minX: $0.x, minY: $0.y, maxX: $0.x, maxY: $0.y)
        }) else {
            return nil
        }
        for p in points.dropFirst() {
            box.minX = min(box.minX, p.x)
            box.maxX = max(box.maxX, p.x)
            box.minY = min(box.minY, p.y)
            box.maxY = max(box.maxY, p.y)
        }
        let minimum = 0.6
        if box.width < minimum {
            let mid = (box.minX + box.maxX) / 2
            box.minX = mid - minimum / 2
            box.maxX = mid + minimum / 2
        }
        if box.height < minimum {
            let mid = (box.minY + box.maxY) / 2
            box.minY = mid - minimum / 2
            box.maxY = mid + minimum / 2
        }
        return box
    }

    /// The current positions of the free points behind the selection, keyed by
    /// point id.
    func movableSelectionPositions() -> [UUID: Vec2] {
        var positions: [UUID: Vec2] = [:]
        for id in movablePointIDs(for: selection) {
            if let position = objectByID(id)?.position {
                positions[id] = position
            }
        }
        return positions
    }

    /// Applies a scale and rotation to an earlier snapshot of free positions around
    /// `center`, so a live handle drag does not compound. A scale below 0.001 is
    /// rejected, and locked points stay put.
    func applyMovableSelection(_ base: [UUID: Vec2],
                               around center: Vec2,
                               scale: Double,
                               rotation: Double) {
        guard scale.isFinite, scale > 0.001 else {
            return
        }
        for i in objects.indices {
            guard let position = base[objects[i].id], !objects[i].isLocked else {
                continue
            }
            let relative = (position - center).scaled(scale)
            objects[i].position = center + (rotation == 0 ? relative : relative.rotated(by: rotation))
        }
    }

}
