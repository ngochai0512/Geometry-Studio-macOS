// Construction availability: the selection predicates the Construct menu reads.


import Foundation

extension SketchModel {

    // MARK: availability

    /// Collects the selected objects into point, path, straight and circle IDs.
    /// Classifies everything in one evaluator pass so the menu predicates share the cost.
    private func selectionSnapshot() -> (points: [UUID], paths: [UUID],
                                         straights: [UUID], circles: [UUID]) {
        var e = evaluator()
        var points: [UUID] = []
        var paths: [UUID] = []
        var straights: [UUID] = []
        var circles: [UUID] = []
        for object in selectedObjects {
            let result = e.evaluate(object.id)
            if result.point != nil {
                points.append(object.id)
            }
            if let path = result.path {
                paths.append(object.id)
                if path.straight != nil {
                    straights.append(object.id)
                }
                if case .circle = path {
                    circles.append(object.id)
                }
            }
        }
        return (points, paths, straights, circles)
    }

    /// These mirror the guards in the commands, so a menu item is enabled only
    /// when its command can finish.
    var canConstructMidpoint: Bool {
        let s = selectionSnapshot()
        if s.points.count >= 2 {
            return true
        }
        guard let first = s.paths.first else {
            return false
        }
        return s.straights.contains(first)
    }

    var canConstructPerpendicular: Bool {
        let s = selectionSnapshot()
        return !s.points.isEmpty && !s.straights.isEmpty
    }

    var canConstructParallel: Bool {
        canConstructPerpendicular
    }

    var canConstructBisector: Bool {
        selectionSnapshot().points.count >= 3
    }

    var canConstructIntersection: Bool {
        selectionSnapshot().paths.count >= 2
    }

    var canConstructSegment: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructCircle: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructCircleRadius: Bool {
        !selectionSnapshot().points.isEmpty
    }

    var canConstructArcOnCircle: Bool {
        let s = selectionSnapshot()
        return !s.circles.isEmpty && s.points.count >= 2
    }

    var canConstructArcThroughPoints: Bool {
        selectionSnapshot().points.count >= 3
    }

    var canConstructPolygon: Bool {
        selectionSnapshot().points.count >= 3
    }

    var canConstructPointOnPath: Bool {
        !selectionSnapshot().paths.isEmpty
    }

    var canConstructPerpendicularBisector: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructTangents: Bool {
        let s = selectionSnapshot()
        if s.circles.count >= 2 {
            return true
        }
        return !s.circles.isEmpty && !s.points.isEmpty
    }

    var canConstructRadicalAxis: Bool {
        selectionSnapshot().circles.count >= 2
    }

    var canConstructVector: Bool {
        selectionSnapshot().points.count >= 2
    }

    var canConstructVectorSum: Bool {
        selection.compactMap { objectByID($0) }.filter { object in
            if case .vector = object.kind {
                return true
            }
            return false
        }.count >= 2
    }

    var canConstructLocus: Bool {
        let chosen = selection.compactMap { objectByID($0) }
        guard let driver = chosen.first(where: { object in
            if case .pointOnPath = object.kind {
                return true
            }
            return false
        }) else {
            return false
        }
        var probe = evaluator()
        return chosen.reversed().contains { object in
            object.id != driver.id && probe.evaluate(object.id).point != nil
        }
    }
}
