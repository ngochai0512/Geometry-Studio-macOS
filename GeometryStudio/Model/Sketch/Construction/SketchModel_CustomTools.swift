// Construction protocol and reusable custom tools built from selections.


import Foundation

extension SketchModel {

    // MARK: protocol

    /// Lists the construction steps in the order they were built.
    /// Sorts by `order` and append position, then asks the evaluator for each definition.
    func constructionProtocol() -> [String] {
        let eval = evaluator()
        let ordered = objects.enumerated()
            .sorted { left, right in
                if left.element.order == right.element.order {
                    return left.offset < right.offset
                }
                return left.element.order < right.element.order
            }
            .map { $0.element }
        return ordered.map { eval.definition(of: $0.id) }
    }

    // MARK: custom tools

    /// Whether the selection can become a tool: its construction must contain
    /// at least one free point and one construction step.
    var canCreateCustomTool: Bool {
        guard !selection.isEmpty else {
            return false
        }
        let included = customToolAncestors()
        let inputs = included.filter(isFreePoint)
        return !inputs.isEmpty && inputs.count < included.count
    }

    /// Saves the selected construction as a reusable tool. Reports why the
    /// selection cannot be used, and returns false in that case.
    @discardableResult
    func createCustomTool(named rawName: String) -> Bool {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            statusMessage = Strings.Status.nameTheToolFirst
            return false
        }
        let included = customToolAncestors()
        guard !included.isEmpty else {
            statusMessage = Strings.Status.selectAConstructionFirst
            return false
        }
        let inputObjects = included.filter(isFreePoint)
        guard !inputObjects.isEmpty else {
            statusMessage = Strings.Status.toolNeedsPointInput
            return false
        }
        let steps = included.filter { !isFreePoint($0) }
        guard !steps.isEmpty else {
            statusMessage = Strings.Status.toolNeedsConstructionStep
            return false
        }
        // Give every input a placeholder id; the template refers to placeholders.
        var placeholders: [UUID: UUID] = [:]
        var inputs: [CustomTool.Input] = []
        for (index, object) in inputObjects.enumerated() {
            let placeholder = UUID()
            placeholders[object.id] = placeholder
            inputs.append(CustomTool.Input(
                id: placeholder,
                name: object.label.isEmpty ? "Input \(index + 1)" : object.label,
                kind: .point
            ))
        }
        let template = steps.map { object -> SketchObject in
            var copy = object
            copy.kind = SketchClipboardCodec.remappedKind(object.kind, using: placeholders)
            return copy
        }
        // The outputs are what the user selected; otherwise the construction's
        // topmost steps.
        let references = Set(template.flatMap { parents(of: $0) })
        let leaves = template.map(\.id).filter { !references.contains($0) }
        let selectedOutputs = included
            .filter { selection.contains($0.id) && !isFreePoint($0) }
            .map(\.id)
        let outputs = selectedOutputs.isEmpty
            ? (leaves.isEmpty ? template.map(\.id) : leaves)
            : selectedOutputs
        let tool = CustomTool(
            name: name,
            inputs: inputs,
            template: template,
            outputs: outputs
        )
        checkpoint(String(localized: "Create Tool"))
        customTools.append(tool)
        statusMessage = Strings.Status.toolCreated(name)
        return true
    }

    /// Removes a saved tool and makes the change undoable.
    func deleteCustomTool(_ id: UUID) {
        guard customTools.contains(where: { $0.id == id }) else {
            return
        }
        checkpoint(String(localized: "Delete Tool"))
        customTools.removeAll { $0.id == id }
        statusMessage = Strings.Status.toolDeleted
    }

    /// Whether the selection has the right number and kind of points for the tool.
    func canApplyCustomTool(_ tool: CustomTool) -> Bool {
        guard tool.inputs.allSatisfy({ $0.kind == .point }), !tool.template.isEmpty else {
            return false
        }
        let selected = objects.filter { selection.contains($0.id) }
        return selected.count == tool.inputs.count && selected.allSatisfy(\.isPointLike)
    }

    /// Rebuilds the tool on the selected points and selects its outputs.
    /// Returns false, with a status message, when the selection does not match.
    @discardableResult
    func applyCustomTool(_ id: UUID) -> Bool {
        guard let tool = customTools.first(where: { $0.id == id }) else {
            return false
        }
        guard tool.inputs.allSatisfy({ $0.kind == .point }), !tool.template.isEmpty else {
            statusMessage = Strings.Status.toolNeedsPointInputs(tool.name)
            return false
        }
        let points = selectedToolObjects().filter(\.isPointLike)
        guard points.count == tool.inputs.count, points.count == selection.count else {
            let count = tool.inputs.count
            statusMessage = Strings.Status.selectPointsForTool(count, tool.name)
            return false
        }
        checkpoint(String(format: String(localized: "Apply %@"), tool.name))
        // Map placeholders to the selected points and template ids to copies.
        var mapping: [UUID: UUID] = [:]
        for (index, input) in tool.inputs.enumerated() {
            mapping[input.id] = points[index].id
        }
        for object in tool.template {
            mapping[object.id] = UUID()
        }
        let baseOrder = (objects.map(\.order).max() ?? 0) + 1
        var created: [UUID] = []
        for (index, original) in tool.template.enumerated() {
            var object = original
            object.id = mapping[original.id] ?? UUID()
            object.kind = SketchClipboardCodec.remappedKind(original.kind, using: mapping)
            object.label = SketchClipboardCodec.uniqueLabel(for: original,
                                                                  usedLabels: Set(objects.map(\.label)),
                                                                  nextPointLabel: nextPointLabel)
            object.order = baseOrder + index
            object.isLocked = false
            objects.append(object)
            created.append(object.id)
        }
        let outputs = tool.outputs.compactMap { mapping[$0] }
        selection = outputs.isEmpty ? created : outputs
        statusMessage = Strings.Status.toolApplied(tool.name)
        return true
    }

    /// The selection and every ancestor it uses, in draw order: the whole
    /// construction a tool captures.
    private func customToolAncestors() -> [SketchObject] {
        var included = Set<UUID>()
        var pending = selection
        while let id = pending.popLast() {
            guard !included.contains(id), let object = objectByID(id) else {
                continue
            }
            included.insert(id)
            pending.append(contentsOf: parents(of: object))
        }
        return objects
            .filter { included.contains($0.id) }
            .sorted { $0.order < $1.order }
    }

    /// The selected objects in draw order.
    private func selectedToolObjects() -> [SketchObject] {
        objects
            .filter { selection.contains($0.id) }
            .sorted { $0.order < $1.order }
    }

    /// Whether the object is an independent point, which can become a tool input.
    private func isFreePoint(_ object: SketchObject) -> Bool {
        if case .freePoint = object.kind {
            return true
        }
        return false
    }

}
