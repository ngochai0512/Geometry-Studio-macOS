// Running a script against a sketch: statement lookup, evaluation and undo.

import Foundation

// MARK: - Running

extension SketchModel {

    /// Runs a script, creating the objects its lines describe. Lines whose name
    /// already exists are skipped, so an unchanged script run twice adds
    /// nothing; the new objects are selected and share one undo step.
    @discardableResult
    func runScript(_ source: String) -> SketchScript.Result {
        let statements: [SketchScript.Statement]
        do {
            statements = try SketchScript.statements(in: source)
        } catch let error as SketchScript.ScriptError {
            statusMessage = error.localizedDescription
            return SketchScript.Result(created: [], skipped: 0, error: error)
        } catch {
            // The parser throws only ScriptError; this keeps the call total.
            let message = Strings.Script.unreadableScript
            statusMessage = message
            return SketchScript.Result(created: [], skipped: 0,
                                       error: SketchScript.ScriptError(line: 0, message: message))
        }
        var runner = ScriptRunner(model: self)
        let result = runner.run(statements)
        // Report the outcome in the status bar and hand the copies the selection.
        if let error = result.error {
            statusMessage = error.localizedDescription
        } else if result.created.isEmpty {
            statusMessage = result.skipped > 0
                ? Strings.Status.scriptAlreadyBuilt
                : Strings.Status.scriptHasNoStatements
        } else {
            selection = result.created
            statusMessage = Strings.Status.scriptAdded(result.created.count)
        }
        return result
    }
}

/// Applies parsed statements to one sketch, resolving names as it goes.
@MainActor
private struct ScriptRunner {
    let model: SketchModel
    /// Names bound by this run, keyed exactly as the script wrote them.
    var bindings: [String: UUID] = [:]
    var created: [UUID] = []
    var skipped = 0
    var checkpointed = false

    /// Creates a runner for one sketch.
    init(model: SketchModel) {
        self.model = model
    }

    /// Applies every statement in order and stops at the first failure, keeping
    /// what earlier lines built.
    mutating func run(_ statements: [SketchScript.Statement]) -> SketchScript.Result {
        for statement in statements {
            do {
                try apply(statement)
            } catch let error as SketchScript.ScriptError {
                return SketchScript.Result(created: created, skipped: skipped, error: error)
            } catch {
                // Every throw site uses ScriptError; this keeps the loop total.
                return SketchScript.Result(
                    created: created,
                    skipped: skipped,
                    error: SketchScript.ScriptError(line: statement.line,
                                                    message: Strings.Script.statementFailed)
                )
            }
        }
        return SketchScript.Result(created: created, skipped: skipped, error: nil)
    }

    /// Applies one statement: a name already in the sketch is skipped, a new
    /// name is bound to what the line creates.
    private mutating func apply(_ statement: SketchScript.Statement) throws {
        if let name = statement.name {
            if bindings[name] != nil {
                throw SketchScript.ScriptError(line: statement.line,
                                               message: Strings.Script.definedTwice(name))
            }
            // A name the sketch already answers to needs no second object.
            if let existing = objectMatching(label: name) {
                bindings[name] = existing
                skipped += 1
                return
            }
        }
        let value = try evaluate(statement.expression, line: statement.line,
                                 label: statement.name)
        if let name = statement.name {
            guard case .object(let id) = value else {
                throw SketchScript.ScriptError(line: statement.line,
                                               message: Strings.Script.mustNameAnObject(name))
            }
            bindings[name] = id
        }
    }

    /// Evaluates one expression, creating objects for coordinates and commands.
    /// Only a statement's own `label` reaches a created object; nested arguments
    /// stay unnamed.
    private mutating func evaluate(_ expression: SketchScript.Expression, line: Int,
                                   label: String? = nil) throws -> SketchScript.Value {
        switch expression {
        case .number(let value):
            return .number(value)
        case .text(let text):
            return .text(text)
        case .coordinates(let x, let y):
            return .object(try newPoint(x: x, y: y, label: label))
        case .reference(let name):
            guard let id = resolve(name) else {
                throw SketchScript.ScriptError(line: line,
                                               message: Strings.Script.unknownObject(name))
            }
            return .object(id)
        case .call(let name, let arguments):
            return .object(try newObject(command: name, arguments: arguments,
                                         line: line, label: label))
        }
    }

    /// Creates a free point from display-unit coordinates.
    private mutating func newPoint(x: Double, y: Double, label: String?) throws -> UUID {
        let unit = max(model.settings.lengthUnit.perUnit, 1e-6)
        return append(kind: .freePoint,
                      label: label ?? model.labelForNewPoint(),
                      position: Vec2(x * unit, y * unit),
                      dedupe: label == nil)
    }

    /// Dispatches one command to the object kind it builds.
    private mutating func newObject(command name: String,
                                    arguments list: [SketchScript.Expression],
                                    line: Int,
                                    label: String?) throws -> UUID {
        guard let spec = ScriptCatalog.command(named: name) else {
            throw SketchScript.ScriptError(line: line,
                                            message: Strings.Script.unknownCommand(name))
        }
        let signature = name
        switch spec.id {
        case .point:
            let pair = try argumentCount(list, 2, signature, line)
            let x = try numberArgument(pair, 0, signature, line: line)
            let y = try numberArgument(pair, 1, signature, line: line)
            return try newPoint(x: x, y: y, label: label)

        case .segment, .ray, .line:
            let pair = try argumentCount(list, 2, signature, line)
            let a = try pointArgument(pair, 0, signature, line: line)
            let b = try pointArgument(pair, 1, signature, line: line)
            let kind: ObjectKind = spec.id == .segment ? .segment(a: a, b: b)
                : spec.id == .ray ? .ray(a: a, b: b) : .line(a: a, b: b)
            return append(kind: kind, label: label ?? "")

        case .midpoint:
            let pair = try argumentCount(list, 2, signature, line)
            let a = try pointArgument(pair, 0, signature, line: line)
            let b = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .midpoint(a: a, b: b), label: label ?? "")

        case .intersection:
            guard list.count == 2 || list.count == 3 else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: Strings.Script.takesTwoObjectsAndSolution(signature)
                )
            }
            let first = try pathArgument(list, 0, signature, line: line)
            let second = try pathArgument(list, 1, signature, line: line)
            var index = 0
            if list.count == 3 {
                let raw = try numberArgument(list, 2, signature, line: line)
                guard raw.isFinite, raw >= 1, raw <= 100 else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: Strings.Script.needsSolutionNumber(signature)
                    )
                }
                index = Int(raw) - 1
            }
            return append(kind: .intersection(a: first, b: second, index: index),
                          label: label ?? "")

        case .perpendicularLine:
            let pair = try argumentCount(list, 2, signature, line)
            let first = try objectArgument(pair, 0, signature, line: line)
            let second = try objectArgument(pair, 1, signature, line: line)
            if isPoint(first), let straight = straightObject(second) {
                return append(kind: .perpendicular(line: straight, point: first),
                              label: label ?? "")
            }
            if isPoint(second), let straight = straightObject(first) {
                return append(kind: .perpendicular(line: straight, point: second),
                              label: label ?? "")
            }
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.needsPointAndStraight(signature)
            )

        case .parallelLine:
            let pair = try argumentCount(list, 2, signature, line)
            let first = try objectArgument(pair, 0, signature, line: line)
            let second = try objectArgument(pair, 1, signature, line: line)
            if isPoint(first), let straight = straightObject(second) {
                return append(kind: .parallel(line: straight, point: first),
                              label: label ?? "")
            }
            if isPoint(second), let straight = straightObject(first) {
                return append(kind: .parallel(line: straight, point: second),
                              label: label ?? "")
            }
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.needsPointAndStraight(signature)
            )

        case .angleBisector:
            let triple = try argumentCount(list, 3, signature, line)
            let a = try pointArgument(triple, 0, signature, line: line)
            let vertex = try pointArgument(triple, 1, signature, line: line)
            let c = try pointArgument(triple, 2, signature, line: line)
            return append(kind: .angleBisector(a: a, vertex: vertex, c: c),
                          label: label ?? "")

        case .perpendicularBisector:
            let pair = try argumentCount(list, 2, signature, line)
            let a = try pointArgument(pair, 0, signature, line: line)
            let b = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .construction(.perpendicularBisector(a: a, b: b)),
                          label: label ?? "")

        case .circle:
            let pair = try argumentCount(list, 2, signature, line)
            let center = try pointArgument(pair, 0, signature, line: line)
            // A numeric second argument is a radius; a point sets the rim.
            if case .number = pair[1] {
                let radius = try numberArgument(pair, 1, signature, line: line)
                guard radius.isFinite, radius > 0 else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: Strings.Script.needsRadiusAboveZero(signature)
                    )
                }
                let unit = max(model.settings.lengthUnit.perUnit, 1e-6)
                return append(kind: .circleRadius(center: center, radius: radius * unit),
                              label: label ?? "")
            }
            let through = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .circle(center: center, through: through),
                          label: label ?? "")

        case .arc:
            let triple = try argumentCount(list, 3, signature, line)
            let circle = try circleArgument(triple, 0, signature, line: line)
            let start = try pointArgument(triple, 1, signature, line: line)
            let end = try pointArgument(triple, 2, signature, line: line)
            return append(kind: .arcOnCircle(circle: circle, start: start, end: end),
                          label: label ?? "")

        case .arcThrough:
            let triple = try argumentCount(list, 3, signature, line)
            let a = try pointArgument(triple, 0, signature, line: line)
            let b = try pointArgument(triple, 1, signature, line: line)
            let c = try pointArgument(triple, 2, signature, line: line)
            return append(kind: .arcThroughPoints(a: a, b: b, c: c),
                          label: label ?? "")

        case .polygon:
            guard list.count >= 3 else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: Strings.Script.needsAtLeastThreePoints(signature)
                )
            }
            var vertices: [UUID] = []
            for index in list.indices {
                vertices.append(try pointArgument(list, index, signature, line: line))
            }
            return append(kind: .polygon(vertices: vertices), label: label ?? "")

        case .angle:
            let triple = try argumentCount(list, 3, signature, line)
            let a = try pointArgument(triple, 0, signature, line: line)
            let vertex = try pointArgument(triple, 1, signature, line: line)
            let c = try pointArgument(triple, 2, signature, line: line)
            // An unnamed angle takes its three point labels, as the tool does.
            let derived = "\(model.objectByID(a)?.label ?? "")"
                + "\(model.objectByID(vertex)?.label ?? "")"
                + "\(model.objectByID(c)?.label ?? "")"
            return append(kind: .angle(a: a, vertex: vertex, c: c),
                          label: label ?? derived,
                          dedupe: label == nil)

        case .vector:
            let pair = try argumentCount(list, 2, signature, line)
            let from = try pointArgument(pair, 0, signature, line: line)
            let to = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .vector(.fromPoints(from: from, to: to)),
                          label: label ?? "")

        case .tangent:
            guard list.count == 2 || list.count == 3 else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: Strings.Script.takesTwoObjectsAndTangent(signature)
                )
            }
            let first = try objectArgument(list, 0, signature, line: line)
            let second = try objectArgument(list, 1, signature, line: line)
            var index = 0
            if list.count == 3 {
                let raw = try numberArgument(list, 2, signature, line: line)
                guard raw.isFinite, raw >= 1, raw <= 100 else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: Strings.Script.needsTangentNumber(signature)
                    )
                }
                index = Int(raw) - 1
            }
            if isPoint(first), isCircle(second) {
                return append(kind: .construction(.tangentPointToCircle(point: first,
                                                                        circle: second,
                                                                        index: index)),
                              label: label ?? "")
            }
            if isCircle(first), isCircle(second) {
                return append(kind: .construction(.tangentCircleToCircle(a: first, b: second,
                                                                        index: index)),
                              label: label ?? "")
            }
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.needsPointAndCircle(signature)
            )

        case .radicalAxis:
            let pair = try argumentCount(list, 2, signature, line)
            let first = try circleArgument(pair, 0, signature, line: line)
            let second = try circleArgument(pair, 1, signature, line: line)
            return append(kind: .construction(.radicalAxis(a: first, b: second)),
                          label: label ?? "")

        case .distance, .length, .perimeter, .circumference, .angleMeasure,
             .arcAngle, .arcLength, .area, .radius, .ratio, .coordinates,
             .abscissa, .ordinate, .polarDistance, .polarDirection,
             .coordinateDistance, .equation, .slope:
            guard let kind = spec.measureKind else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: Strings.Script.notAMeasurement(signature)
                )
            }
            return try newMeasurement(kind: kind, signature: signature,
                                      arguments: list, line: line, label: label)

        case .function:
            let single = try argumentCount(list, 1, signature, line)
            let expression = try textArgument(single, 0, signature, line: line)
            guard Expression(expression) != nil else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: Strings.Script.cannotRead(signature, SketchScript.quoted(expression))
                )
            }
            return append(kind: .functionPlot(expression), label: label ?? "")

        case .text:
            let triple = try argumentCount(list, 3, signature, line)
            let x = try numberArgument(triple, 0, signature, line: line)
            let y = try numberArgument(triple, 1, signature, line: line)
            let content = try textArgument(triple, 2, signature, line: line)
            let unit = max(model.settings.lengthUnit.perUnit, 1e-6)
            return append(kind: .caption(content), label: label ?? "",
                          position: Vec2(x * unit, y * unit))
        }
    }

    /// Builds one measurement from its kind and the objects it refers to.
    private mutating func newMeasurement(kind: MeasureKind, signature: String,
                                         arguments list: [SketchScript.Expression],
                                         line: Int, label: String?) throws -> UUID {
        var refs: [UUID] = []
        switch kind {
        case .distance:
            let pair = try argumentCount(list, 2, signature, line)
            refs = [try pointArgument(pair, 0, signature, line: line),
                    try pointArgument(pair, 1, signature, line: line)]
        case .length:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pathArgument(single, 0, signature, line: line)]
        case .perimeter:
            let single = try argumentCount(list, 1, signature, line)
            let id = try pathArgument(single, 0, signature, line: line)
            guard isPolygon(id) else {
                throw SketchScript.ScriptError(line: line,
                                               message: Strings.Script.needsPolygon(signature))
            }
            refs = [id]
        case .circumference:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try circleArgument(single, 0, signature, line: line)]
        case .angle:
            let triple = try argumentCount(list, 3, signature, line)
            refs = [try pointArgument(triple, 0, signature, line: line),
                    try pointArgument(triple, 1, signature, line: line),
                    try pointArgument(triple, 2, signature, line: line)]
        case .arcAngle:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try arcArgument(single, 0, signature, line: line)]
        case .arcLength:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try arcArgument(single, 0, signature, line: line)]
        case .area:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pathArgument(single, 0, signature, line: line)]
        case .radius:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try circleArgument(single, 0, signature, line: line)]
        case .ratio:
            let pair = try argumentCount(list, 2, signature, line)
            refs = [try pathArgument(pair, 0, signature, line: line),
                    try pathArgument(pair, 1, signature, line: line)]
        case .coordinates:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .abscissa:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .ordinate:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .polarDistance:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .polarDirection:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .coordinateDistance:
            let pair = try argumentCount(list, 2, signature, line)
            refs = [try pointArgument(pair, 0, signature, line: line),
                    try pointArgument(pair, 1, signature, line: line)]
        case .equation:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pathArgument(single, 0, signature, line: line)]
        case .slope:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try straightArgument(single, 0, signature, line: line)]
        }
        return append(kind: .measurement(kind, refs: refs), label: label ?? "")
    }

    // MARK: arguments

    /// Checks an argument count and returns the list unchanged.
    private func argumentCount(_ list: [SketchScript.Expression], _ count: Int,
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
    private mutating func objectArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> UUID {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: Strings.Script.needsMoreArguments(signature))
        }
        let value = try evaluate(list[index], line: line)
        guard case .object(let id) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.anObject)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a point.
    private mutating func pointArgument(_ list: [SketchScript.Expression], _ index: Int,
                                        _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard isPoint(id) else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.aPoint)
            )
        }
        return id
    }

    /// Evaluates one argument and requires any object that draws a path.
    private mutating func pathArgument(_ list: [SketchScript.Expression], _ index: Int,
                                       _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard model.evaluated(id).path != nil else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.aPath)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a straight path.
    private mutating func straightArgument(_ list: [SketchScript.Expression], _ index: Int,
                                           _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard straightObject(id) != nil else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.aStraightObject)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a circle.
    private mutating func circleArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard isCircle(id) else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.aCircle)
            )
        }
        return id
    }

    /// Evaluates one argument and requires an arc.
    private mutating func arcArgument(_ list: [SketchScript.Expression], _ index: Int,
                                      _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard let path = model.evaluated(id).path, case .arc = path else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.anArc)
            )
        }
        return id
    }

    /// Evaluates one argument and requires a number.
    private mutating func numberArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> Double {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: Strings.Script.needsMoreArguments(signature))
        }
        let value = try evaluate(list[index], line: line)
        guard case .number(let number) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.aNumber)
            )
        }
        return number
    }

    /// Evaluates one argument and requires quoted text.
    private mutating func textArgument(_ list: [SketchScript.Expression], _ index: Int,
                                       _ signature: String, line: Int) throws -> String {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: Strings.Script.needsMoreArguments(signature))
        }
        let value = try evaluate(list[index], line: line)
        guard case .text(let text) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: Strings.Script.notAKind(signature, describe(list[index]),
                                                 Strings.Script.text)
            )
        }
        return text
    }

    // MARK: resolution and checks

    /// Describes an argument for an error message.
    private func describe(_ expression: SketchScript.Expression) -> String {
        switch expression {
        case .reference(let name):
            return name
        case .number(let value):
            return SketchScript.numberText(value)
        case .text(let text):
            return SketchScript.quoted(text)
        case .coordinates:
            return Strings.Script.aCoordinatePair
        case .call(let name, _):
            return "\(name)(…)"
        }
    }

    /// Resolves a name through this run's bindings, then exact labels, then
    /// case-insensitive labels.
    private func resolve(_ name: String) -> UUID? {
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
    private func objectMatching(label: String) -> UUID? {
        if let object = model.objects.first(where: { $0.label == label }) {
            return object.id
        }
        return model.objects.first {
            $0.label.caseInsensitiveCompare(label) == .orderedSame
        }?.id
    }

    /// Returns whether an object resolves to a point.
    private func isPoint(_ id: UUID) -> Bool {
        model.evaluated(id).point != nil
    }

    /// Returns whether an object resolves to a circle.
    private func isCircle(_ id: UUID) -> Bool {
        guard let path = model.evaluated(id).path, case .circle = path else {
            return false
        }
        return true
    }

    /// Returns whether an object resolves to a polygon.
    private func isPolygon(_ id: UUID) -> Bool {
        guard let path = model.evaluated(id).path, case .polygon = path else {
            return false
        }
        return true
    }

    /// Returns the object when it draws a straight path, so a perpendicular or
    /// parallel command can name its direction.
    private func straightObject(_ id: UUID) -> UUID? {
        model.evaluated(id).path?.straight == nil ? nil : id
    }

    /// Appends a new object to the sketch, opening the run's single undo step
    /// before the first one lands. An unnamed line reuses an identical object
    /// instead of adding a copy, so pressing Run twice cannot pile up
    /// duplicates; a named line always creates, because the name is the reason
    /// it exists.
    private mutating func append(kind: ObjectKind, label: String,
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
