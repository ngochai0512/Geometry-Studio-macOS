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
            object.kind = SketchClipboardCodec.remappedKind(original.kind, using: identifiers)
            object.label = SketchClipboardCodec.uniqueLabel(for: original,
                                                                    usedLabels: Set(objects.map(\.label)),
                                                                    nextPointLabel: nextPointLabel)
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


}
