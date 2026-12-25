// Evaluated results and the spatial cache shared between evaluators.

import Foundation

struct EvalResult {
    var point: Vec2?
    var path: EvalPath?
    var fill: EvalPath?
    var text: String?
    var anchor: Vec2?
    var value: Double?
    var anglePoints: (Vec2, Vec2, Vec2)?
    var angleValue: Double?
    /// A directed vector drawn from `from` to `to`, used for the arrowhead.
    var arrow: (from: Vec2, to: Vec2)?
}

/// A cache that outlives a single draw. The model owns one box and hands it to
/// every evaluator; entries are dropped whenever the objects or the evaluation
/// settings that produced them change, so a redraw that changes nothing — or a
/// pan, grid or theme change — reuses the results.
final class EvalCacheBox {
    /// One object's conservative extent: a finite box, or a shape that may
    /// reach anywhere (text, angles, rays, function plots) and must therefore
    /// be considered by every proximity query.
    enum Extent {
        case finite(WorldRect)
        case unbounded
    }

    /// The canvas settings that can change an evaluated result: units, angle
    /// mode and precision for formatted text, and zoom because locus sampling
    /// keeps its tolerance in screen points. View settings such as the pan
    /// centre, grid, axes, theme or snapping never invalidate cached results.
    struct SettingsKey: Equatable {
        var lengthUnit: LengthUnit
        var angleUnit: AngleUnit
        var precision: Int
        var scale: Double

        /// Extracts the evaluation-relevant fields from full canvas settings.
        init(_ settings: CanvasSettings) {
            lengthUnit = settings.lengthUnit
            angleUnit = settings.angleUnit
            precision = settings.precision
            scale = settings.scale
        }
    }

    private struct GridCell: Hashable {
        let x: Int
        let y: Int
    }

    /// Maps closer than this share a uniform-grid cell at the default zoom.
    private static let cellPoints = 64.0
    /// A single object spanning more than this many cells is kept in the
    /// always-considered set instead of fanning out across the grid.
    private static let maximumCellsPerObject = 4096

    private var results: [UUID: EvalResult] = [:]
    private var extents: [UUID: Extent] = [:]
    private var objectsRevision = Int.min
    private var settingsKey: SettingsKey?
    private var objectCount = 0

    private var cells: [GridCell: [UUID]] = [:]
    private var wideIDs: Set<UUID> = []
    private var unboundedIDs: Set<UUID> = []
    private var cellSize = 0.0
    private var indexed = false

    /// Drops every entry when the objects or the evaluation-relevant settings
    /// that produced it changed, then records the revisions now in force.
    /// View-only changes such as panning, grid or theme keep the cache. Objects
    /// nothing has evaluated yet start unbounded, so a query still considers
    /// them instead of skipping them for want of an extent; store() replaces
    /// the placeholder later.
    func prepare(objectsRevision: Int, settings: CanvasSettings, objectIDs: [UUID]) {
        let key = SettingsKey(settings)
        if self.objectsRevision != objectsRevision || settingsKey != key {
            results.removeAll(keepingCapacity: true)
            extents.removeAll(keepingCapacity: true)
            cells.removeAll(keepingCapacity: true)
            wideIDs.removeAll(keepingCapacity: true)
            unboundedIDs.removeAll(keepingCapacity: true)
            indexed = false
            self.objectsRevision = objectsRevision
            self.settingsKey = key
        }
        var addedPlaceholder = false
        for id in objectIDs where extents[id] == nil {
            extents[id] = .unbounded
            addedPlaceholder = true
        }
        // A new placeholder is not in the grid yet; rebuild before answering.
        if addedPlaceholder {
            indexed = false
        }
        objectCount = objectIDs.count
    }

    /// The results computed for the objects, ready to seed an evaluator.
    var seededResults: [UUID: EvalResult] {
        results
    }

    /// Records one result and its extent. The grid is rebuilt lazily, because a
    /// draw stores many results before anything queries them.
    func store(_ result: EvalResult, for id: UUID) {
        results[id] = result
        extents[id] = Extent.of(result)
        indexed = false
    }

    /// The ids that may lie within `tolerance` of `point`, or nil when the box
    /// cannot answer safely (partial contents or no grid), in which case the
    /// caller must scan everything.
    func nearbyIDs(around point: Vec2, tolerance: Double, settings: CanvasSettings) -> Set<UUID>? {
        guard objectCount > 0, extents.count == objectCount else {
            return nil
        }
        let size = max(Self.cellPoints / max(settings.scale, 1e-9), 1e-9)
        if !indexed || cellSize != size {
            buildIndex(cellSize: size)
        }
        // Always-considered shapes, plus every cell the query box touches.
        var candidates = unboundedIDs.union(wideIDs)
        let minCell = cellIndex(point.x - tolerance, size)
        let maxCell = cellIndex(point.x + tolerance, size)
        let minRow = cellIndex(point.y - tolerance, size)
        let maxRow = cellIndex(point.y + tolerance, size)
        for x in minCell...maxCell {
            for y in minRow...maxRow {
                if let ids = cells[GridCell(x: x, y: y)] {
                    candidates.formUnion(ids)
                }
            }
        }
        return candidates
    }

    /// Buckets every finitely bounded extent into the uniform grid.
    private func buildIndex(cellSize: Double) {
        cells.removeAll(keepingCapacity: true)
        wideIDs.removeAll(keepingCapacity: true)
        unboundedIDs.removeAll(keepingCapacity: true)
        self.cellSize = cellSize
        for (id, extent) in extents {
            switch extent {
            case .unbounded:
                unboundedIDs.insert(id)
            case .finite(let rect):
                let x0 = cellIndex(rect.minX, cellSize)
                let x1 = cellIndex(rect.maxX, cellSize)
                let y0 = cellIndex(rect.minY, cellSize)
                let y1 = cellIndex(rect.maxY, cellSize)
                let span = (x1 - x0 + 1) * (y1 - y0 + 1)
                if span > Self.maximumCellsPerObject {
                    wideIDs.insert(id)
                    continue
                }
                for x in x0...x1 {
                    for y in y0...y1 {
                        cells[GridCell(x: x, y: y), default: []].append(id)
                    }
                }
            }
        }
        indexed = true
    }

    /// The integer cell containing `value`, with negative coordinates flooring
    /// toward minus infinity rather than toward zero.
    private func cellIndex(_ value: Double, _ size: Double) -> Int {
        Int((value / size).rounded(.down))
    }
}

extension EvalCacheBox.Extent {
    /// The conservative extent of one evaluated result. Anything drawn around
    /// an anchor, or along an infinite path, is unbounded so a hit test can
    /// never skip it on a bounds argument alone.
    static func of(_ result: EvalResult) -> EvalCacheBox.Extent {
        if result.text != nil || result.anglePoints != nil
            || result.value != nil || result.arrow != nil {
            return .unbounded
        }
        var rect: WorldRect?
        if let point = result.point, let box = WorldRect.enclosing([point]) {
            rect = box
        }
        if let path = result.path {
            guard let box = path.bounds else {
                return .unbounded
            }
            rect = rect.map { $0.union(box) } ?? box
        }
        if let fill = result.fill {
            guard let box = fill.bounds else {
                return .unbounded
            }
            rect = rect.map { $0.union(box) } ?? box
        }
        if let anchor = result.anchor, let box = WorldRect.enclosing([anchor]) {
            rect = rect.map { $0.union(box) } ?? box
        }
        guard let rect else {
            return .unbounded
        }
        return .finite(rect)
    }
}

