// Live script diagnostics: unknown names, argument kinds, duplicates and warnings.

import Foundation

/// Checks parsed statements for unknown names, wrong argument counts and
/// kinds, duplicate definitions and names the sketch already contains.
struct ScriptDiagnosticAnalyzer {
    private enum Kind: Equatable {
        case number
        case text
        case product(ScriptProduct)
        case placeholder
    }

    private let existing: [String: ScriptProduct]
    private let placeholders: Set<String>
    private var bindings: [String: Kind] = [:]
    private var defined: Set<String> = []
    private var diagnostics: [SketchScript.Diagnostic] = []

    /// Creates an analyzer over the sketch's existing labels and placeholder
    /// wildcard names.
    init(existing: [String: ScriptProduct], placeholders: Set<String>) {
        self.existing = existing
        self.placeholders = placeholders
    }

    /// Analyzes statements top-to-bottom, stopping at the first error exactly
    /// like script execution does. Warnings do not stop the walk.
    mutating func analyze(_ statements: [SketchScript.Statement]) -> [SketchScript.Diagnostic] {
        for statement in statements {
            if !analyze(statement: statement) {
                break
            }
        }
        return diagnostics
    }

    /// Analyzes one statement and returns false when execution would stop.
    private mutating func analyze(statement: SketchScript.Statement) -> Bool {
        if let name = statement.name {
            if defined.contains(name) {
                report(.error, line: statement.line,
                       message: Strings.Script.definedTwice(name), term: name)
                return false
            }
            defined.insert(name)
            if let product = existingProduct(named: name) {
                bindings[name] = .product(product)
                report(.warning, line: statement.line,
                       message: Strings.Script.alreadyExists(name),
                       term: name)
                return true
            }
            guard let kind = analyze(statement.expression, line: statement.line) else {
                return false
            }
            switch kind {
            case .number, .text:
                report(.error, line: statement.line,
                       message: Strings.Script.mustNameAnObject(name), term: name)
                bindings[name] = kind
                return false
            default:
                bindings[name] = kind
                return true
            }
        }
        return analyze(statement.expression, line: statement.line) != nil
    }

    /// Analyzes one expression left-to-right and returns its kind, or nil when
    /// an error stops execution.
    private mutating func analyze(_ expression: SketchScript.Expression,
                                  line: Int) -> Kind? {
        switch expression {
        case .number:
            return .number
        case .text:
            return .text
        case .coordinates:
            return .product(.point)
        case .reference(let name):
            if placeholders.contains(name) {
                return .placeholder
            }
            if let kind = bindings[name] {
                return kind
            }
            if let product = existingProduct(named: name) {
                return .product(product)
            }
            report(.error, line: line, message: Strings.Script.unknownObject(name), term: name)
            return nil
        case .call(let name, let arguments):
            guard let spec = ScriptCatalog.command(named: name) else {
                report(.error, line: line, message: Strings.Script.unknownCommand(name), term: name)
                return nil
            }
            let minimum = spec.variadic ? spec.minimumArgumentCount : spec.arguments.count
            let maximum = spec.variadic ? Int.max : spec.arguments.count + spec.optionalCount
            guard arguments.count >= minimum, arguments.count <= maximum else {
                let message: String
                if spec.variadic {
                    message = Strings.Script.needsAtLeastArguments(name, minimum)
                } else if maximum > minimum {
                    message = Strings.Script.takesArgumentsRange(name, minimum, maximum)
                } else {
                    message = Strings.Script.takesArguments(name, minimum)
                }
                report(.error, line: line, message: message, term: name)
                return nil
            }

            // These two commands evaluate both objects, then accept the point
            // and line in either order.
            if spec.id == .perpendicularLine || spec.id == .parallelLine {
                guard let first = analyzeObject(arguments[0], spelling: name, line: line),
                      let second = analyzeObject(arguments[1], spelling: name, line: line) else {
                    return nil
                }
                if isResolved(first), isResolved(second) {
                    let valid = (compatible(first, .point) && compatible(second, .straight))
                        || (compatible(first, .straight) && compatible(second, .point))
                    guard valid else {
                        report(.error, line: line,
                               message: Strings.Script.needsPointAndStraight(name),
                               term: term(for: arguments[0]) ?? term(for: arguments[1]))
                        return nil
                    }
                }
                return .product(spec.produces)
            }

            // A tangent evaluates both objects, then its optional number, and
            // finally checks the point/circle pair.
            if spec.id == .tangent {
                guard let first = analyzeObject(arguments[0], spelling: name, line: line),
                      let second = analyzeObject(arguments[1], spelling: name, line: line) else {
                    return nil
                }
                if arguments.count == 3 {
                    guard let third = analyze(arguments[2], line: line) else {
                        return nil
                    }
                    if third != .placeholder, !compatible(third, .solutionIndex) {
                        report(.error, line: line,
                               message: Strings.Script.notAKind(name,
                                                                SketchScript.describe(arguments[2]),
                                                                Strings.Script.aSolutionNumber),
                               term: term(for: arguments[2]))
                        return nil
                    }
                    if case .number(let raw) = arguments[2],
                       !raw.isFinite || raw < 1 || raw > 100 {
                        report(.error, line: line,
                               message: Strings.Script.needsTangentNumber(name),
                               term: name)
                        return nil
                    }
                }
                if isResolved(first), isResolved(second) {
                    let valid = (compatible(first, .point) && compatible(second, .circle))
                        || (compatible(first, .circle) && compatible(second, .circle))
                    guard valid else {
                        report(.error, line: line,
                               message: Strings.Script.needsPointAndCircle(name),
                               term: term(for: arguments[0]) ?? term(for: arguments[1]))
                        return nil
                    }
                }
                return .product(spec.produces)
            }

            // Evaluate and type-check every argument left-to-right.
            for index in arguments.indices {
                guard let kind = analyze(arguments[index], line: line) else {
                    return nil
                }
                guard let expected = expectedArgument(for: spec, at: index),
                      kind != .placeholder else {
                    continue
                }
                guard compatible(kind, expected) else {
                    report(.error, line: line,
                           message: Strings.Script.notAKind(name,
                                                            SketchScript.describe(arguments[index]),
                                                            argumentDescription(expected)),
                           term: term(for: arguments[index]))
                    return nil
                }
            }

            if spec.id == .intersection, arguments.count == 3,
               case .number(let index) = arguments[2],
               !index.isFinite || index < 1 || index > 100 {
                report(.error, line: line,
                       message: Strings.Script.needsSolutionNumber(name), term: name)
                return nil
            }
            if spec.id == .circle, arguments.count == 2,
               case .number(let radius) = arguments[1],
               !radius.isFinite || radius <= 0 {
                report(.error, line: line,
                       message: Strings.Script.needsRadiusAboveZero(name), term: name)
                return nil
            }
            return .product(spec.produces)
        }
    }

    /// Evaluates one argument and requires it to resolve to an object.
    private mutating func analyzeObject(_ expression: SketchScript.Expression,
                                        spelling: String, line: Int) -> Kind? {
        guard let kind = analyze(expression, line: line) else {
            return nil
        }
        switch kind {
        case .number, .text:
            report(.error, line: line,
                   message: Strings.Script.notAKind(spelling, SketchScript.describe(expression),
                                                    Strings.Script.anObject),
                   term: term(for: expression))
            return nil
        default:
            return kind
        }
    }

    /// Returns the argument kind expected at an index, including variadic and
    /// optional trailing arguments.
    private func expectedArgument(for spec: ScriptCommand, at index: Int) -> ScriptArgument? {
        if index < spec.arguments.count {
            return spec.arguments[index]
        }
        if spec.variadic {
            return spec.arguments.last
        }
        if spec.optionalCount > 0, index == spec.arguments.count {
            return .solutionIndex
        }
        return nil
    }

    /// Reports whether a value kind fits an argument kind. Placeholder slots
    /// fit every kind so partly filled snippets stay quiet.
    private func compatible(_ kind: Kind, _ argument: ScriptArgument) -> Bool {
        switch kind {
        case .placeholder:
            return true
        case .number:
            switch argument {
            case .number, .solutionIndex, .pointOrNumber:
                return true
            default:
                return false
            }
        case .text:
            return argument == .text
        case .product(let product):
            switch argument {
            case .number, .text, .solutionIndex:
                return false
            case .object:
                return true
            case .point, .pointOrNumber:
                return product == .point
            case .path:
                return product == .straight || product == .circle || product == .arc
                    || product == .polygon || product == .graph || product == .object
            case .straight:
                return product == .straight
            case .circle:
                return product == .circle
            case .arc:
                return product == .arc
            case .polygon:
                return product == .polygon
            }
        }
    }

    /// Reports whether an expression has a known kind, not a placeholder slot.
    private func isResolved(_ kind: Kind) -> Bool {
        kind != .placeholder
    }

    /// The phrase following "is not" for an expected argument kind.
    private func argumentDescription(_ argument: ScriptArgument) -> String {
        switch argument {
        case .number:
            return Strings.Script.aNumber
        case .text:
            return Strings.Script.text
        case .point:
            return Strings.Script.aPoint
        case .path:
            return Strings.Script.aPath
        case .straight:
            return Strings.Script.aStraightObject
        case .circle:
            return Strings.Script.aCircle
        case .arc:
            return Strings.Script.anArc
        case .polygon:
            return Strings.Script.aPolygon
        case .object:
            return Strings.Script.anObject
        case .solutionIndex:
            return Strings.Script.aSolutionNumber
        case .pointOrNumber:
            return Strings.Script.aPointOrANumber
        }
    }

    /// Returns the source term to underline for an expression, or nil to
    /// underline the whole line.
    private func term(for expression: SketchScript.Expression) -> String? {
        switch expression {
        case .reference(let name), .call(let name, _):
            return name
        default:
            return nil
        }
    }

    /// Finds an existing sketch object's product by exact or case-insensitive
    /// label.
    private func existingProduct(named name: String) -> ScriptProduct? {
        if let product = existing[name] {
            return product
        }
        return existing.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    /// Appends one diagnostic to the result.
    private mutating func report(_ severity: SketchScript.DiagnosticSeverity,
                                 line: Int, message: String, term: String? = nil) {
        diagnostics.append(SketchScript.Diagnostic(line: line, message: message,
                                                   term: term, severity: severity))
    }
}
