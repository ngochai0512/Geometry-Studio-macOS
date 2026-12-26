// Clipboard operations: copy, cut, paste, duplicate and parent remapping.

import AppKit
import Foundation

/// Objects copied to the pasteboard. The payload carries parent objects too,
/// so pasting into another document keeps constructions intact.
private struct CopiedObjectPayload: Codable {
    var objects: [SketchObject]
}

private let sketchObjectPasteboardType =
    NSPasteboard.PasteboardType("com.geometrystudio.objects")

extension SketchModel {

    // MARK: duplicate, copy and paste

    var canPasteObjects: Bool {
        NSPasteboard.general.data(forType: sketchObjectPasteboardType) != nil
    }

    /// Writes the selection and its parents to the pasteboard as JSON.
    /// A failed encode is reported in the status bar rather than thrown.
    func copySelection() {
        guard let payload = copyPayload() else {
            statusMessage = Strings.Status.selectObjectsToCopy
            return
        }
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(payload) else {
            statusMessage = Strings.Status.copyFailed
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(data, forType: sketchObjectPasteboardType)
        statusMessage = Strings.Status.objectsCopied(payload.objects.count)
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
            statusMessage = Strings.Status.nothingToPaste
            return []
        }
        let offset = inPlace ? Vec2.zero : Vec2(0.6, -0.6)
        let action = inPlace ? Strings.Undo.pasteInPlace : Strings.Undo.pasteObjects
        let pasted = insertCopied(payload, offset: offset, action: action)
        statusMessage = Strings.Status.objectsPasted(pasted.count)
        return pasted
    }

    /// Duplicates the selection in place, offset by 0.6 world units.
    /// Returns the new ids, which also become the selection.
    @discardableResult
    func duplicateSelection() -> [UUID] {
        guard let payload = copyPayload() else {
            statusMessage = Strings.Status.selectObjectsToDuplicate
            return []
        }
        let duplicated = insertCopied(payload, offset: Vec2(0.6, -0.6),
                                      action: Strings.Undo.duplicateObjects)
        statusMessage = Strings.Status.objectsDuplicated(duplicated.count)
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
