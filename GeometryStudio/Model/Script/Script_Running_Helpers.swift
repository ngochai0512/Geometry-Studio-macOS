// Script argument parsing and name resolution helpers for ScriptRunner.

import Foundation

extension ScriptRunner {
    // MARK: arguments

    /// Checks an argument count and returns the list unchanged.
    func argumentCount(_ list: [SketchScript.Expression], _ count: Int,
                               _ signature: String, _ line: Int) throws
        -> [SketchScript.Expression] {
        guard list.count == count else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.takesArguments(signature, count)
            )
        }
        return list
    }

    /// Evaluates one argument and requires it to resolve to an object.
    mutating func objectArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> UUID {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: Strings.Script.needsMoreArguments(signature))
        }
        let value = try evaluate(list[index], line: line)
        guard case .object(let id) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.anObject)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a point.
    mutating func pointArgument(_ list: [SketchScript.Expression], _ index: Int,
                                        _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard isPoint(id) else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.aPoint)
            )
        }
        return id
    }

    /// Evaluates one argument and requires any object that draws a path.
    mutating func pathArgument(_ list: [SketchScript.Expression], _ index: Int,
                                       _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard model.evaluated(id).path != nil else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.aPath)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a straight path.
    mutating func straightArgument(_ list: [SketchScript.Expression], _ index: Int,
                                           _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard straightObject(id) != nil else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.aStraightObject)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a circle.
    mutating func circleArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard isCircle(id) else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.aCircle)
            )
        }
        return id
    }

    /// Evaluates one argument and requires an arc.
    mutating func arcArgument(_ list: [SketchScript.Expression], _ index: Int,
                                      _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard let path = model.evaluated(id).path, case .arc = path else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.anArc)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a number.
    mutating func numberArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> Double {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: Strings.Script.needsMoreArguments(signature))
        }
        let value = try evaluate(list[index], line: line)
        guard case .number(let number) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.aNumber)
            )
        }
        return number
    }

    /// Evaluates one argument and requires quoted text.
    mutating func textArgument(_ list: [SketchScript.Expression], _ index: Int,
                                       _ signature: String, line: Int) throws -> String {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: Strings.Script.needsMoreArguments(signature))
        }
        let value = try evaluate(list[index], line: line)
        guard case .text(let text) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, SketchScript.describe(list[index]),
                                                 Strings.Script.text)
            )
        }
        return text
    }

    // MARK: resolution and checks

    /// Resolves a name through this run's bindings, then exact labels, then
    /// case-insensitive labels.
    func resolve(_ name: String) -> UUID? {
        if let id = bindings[name] {
            return id
        }
        if let object = model.objects.first(where: { $0.label == name }) {
            return object.id
        }
        return model.objects.first {
            $0.label.caseInsensitiveCompare(name) == .orderedSame
        }?.id
    }

    /// Finds an object the name already refers to in the sketch, so a repeated
    /// run can skip it.
    func objectMatching(label: String) -> UUID? {
        if let object = model.objects.first(where: { $0.label == label }) {
            return object.id
        }
        return model.objects.first {
            $0.label.caseInsensitiveCompare(label) == .orderedSame
        }?.id
    }

    /// Returns whether an object resolves to a point.
    func isPoint(_ id: UUID) -> Bool {
        model.evaluated(id).point != nil
    }

    /// Returns whether an object resolves to a circle.
    func isCircle(_ id: UUID) -> Bool {
        guard let path = model.evaluated(id).path, case .circle = path else {
            return false
        }
        return true
    }

    /// Returns whether an object resolves to a polygon.
    func isPolygon(_ id: UUID) -> Bool {
        guard let path = model.evaluated(id).path, case .polygon = path else {
            return false
        }
        return true
    }

    /// Returns the object when it draws a straight path, so a perpendicular or
    /// parallel command can name its direction.
    func straightObject(_ id: UUID) -> UUID? {
        model.evaluated(id).path?.straight == nil ? nil : id
    }

    /// Appends a new object to the sketch, opening the run's single undo step
    /// before the first one lands. An unnamed line reuses an identical object
    /// instead of adding a copy, so pressing Run twice cannot pile up
    /// duplicates; a named line always creates, because the name is the reason
    /// it exists.
    mutating func append(kind: ObjectKind, label: String,
                                 position: Vec2? = nil,
                                 dedupe: Bool? = nil) -> UUID {
        let shouldDedupe = dedupe ?? label.isEmpty
        if shouldDedupe, let existing = model.objects.first(where: {
            $0.kind == kind && $0.position == position
        }) {
            skipped += 1
            return existing.id
        }
        if !checkpointed {
            checkpointed = true
            model.checkpoint(String(localized: "Run Script"))
        }
        var object = model.makeObject(kind: kind)
        object.label = label
        object.position = position
        object.order = (model.objects.map(\.order).max() ?? 0) + 1
        object.showLabel = model.isLabelWorthy(kind)
        model.objects.append(object)
        created.append(object.id)
        return object.id
    }
}
