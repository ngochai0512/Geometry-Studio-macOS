// Pointer dragging, coordinate moves and label placement.


import Foundation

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
        checkpoint(String(localized: "Move Point"), coalescing: key)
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

}
