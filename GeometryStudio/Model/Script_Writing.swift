// Writing a sketch out as a script: one command per line, in draw order.

import Foundation

// MARK: - Writing

extension SketchModel {

    /// Writes the sketch as a script in draw order. Named objects become
    /// `name = …` lines, unnamed objects nothing else uses become bare
    /// commands, and unnamed parents are written inline into the command that
    /// needs them. Kinds without a script form leave a comment instead.
    func scriptText() -> String {
        let ordered = objects.sorted { $0.order < $1.order }
        // Two objects can share a label; only the first keeps the script name.
        var names: [UUID: String] = [:]
        var used: Set<String> = []
        for object in ordered where SketchScript.isIdentifier(object.label) {
            guard !used.contains(object.label) else {
                continue
            }
            used.insert(object.label)
            names[object.id] = object.label
        }
        var referenced: Set<UUID> = []
        for object in ordered {
            for parent in parents(of: object) {
                referenced.insert(parent)
            }
        }
        var lines: [String] = [
            "# Geometry Studio script",
            "# One command per line · coordinates in \(settings.lengthUnit.name.lowercased())",
            ""
        ]
        for object in ordered {
            guard let expression = scriptExpression(for: object, names: names, depth: 0) else {
                lines.append("# \(displayName(for: object)) has no script form")
                continue
            }
            if let name = names[object.id] {
                lines.append("\(name) = \(expression)")
            } else if !referenced.contains(object.id) {
                lines.append(expression)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Builds the command text for one object, naming its parents through
    /// `names` or inlining them up to six levels deep.
    private func scriptExpression(for object: SketchObject,
                                  names: [UUID: String],
                                  depth: Int) -> String? {
        /// Resolves a parent to its name, or to its inlined command.
        func reference(_ id: UUID) -> String? {
            if let name = names[id] {
                return name
            }
            guard depth < 6, let parent = objectByID(id) else {
                return nil
            }
            return scriptExpression(for: parent, names: names, depth: depth + 1)
        }
        /// Builds `Command(a, b)` from a command and its parent ids.
        func call(_ command: String, _ ids: [UUID]) -> String? {
            var parts: [String] = []
            for id in ids {
                guard let text = reference(id) else {
                    return nil
                }
                parts.append(text)
            }
            return "\(command)(\(parts.joined(separator: ", ")))"
        }
        /// Formats a world length in the canvas unit.
        func lengthText(_ worldLength: Double) -> String {
            let unit = max(settings.lengthUnit.perUnit, 1e-6)
            return SketchScript.numberText(worldLength / unit)
        }

        switch object.kind {
        case .freePoint:
            guard let position = object.position else {
                return nil
            }
            let unit = max(settings.lengthUnit.perUnit, 1e-6)
            return "(\(SketchScript.numberText(position.x / unit)), "
                + "\(SketchScript.numberText(position.y / unit)))"

        case .midpoint(let a, let b):
            return call("Midpoint", [a, b])

        case .intersection(let a, let b, let index):
            guard index > 0, let first = reference(a), let second = reference(b) else {
                return call("Intersect", [a, b])
            }
            return "Intersect(\(first), \(second), \(index + 1))"

        case .segment(let a, let b):
            return call("Segment", [a, b])

        case .ray(let a, let b):
            return call("Ray", [a, b])

        case .line(let a, let b):
            return call("Line", [a, b])

        case .perpendicular(let line, let point):
            return call("PerpendicularLine", [point, line])

        case .parallel(let line, let point):
            return call("ParallelLine", [point, line])

        case .angleBisector(let a, let vertex, let c):
            return call("AngleBisector", [a, vertex, c])

        case .circle(let center, let through):
            return call("Circle", [center, through])

        case .circleRadius(let center, let radius):
            guard let centerName = reference(center) else {
                return nil
            }
            return "Circle(\(centerName), \(lengthText(radius)))"

        case .arcOnCircle(let circle, let start, let end):
            return call("Arc", [circle, start, end])

        case .arcThroughPoints(let a, let b, let c):
            return call("ArcThrough", [a, b, c])

        case .polygon(let vertices):
            return call("Polygon", vertices)

        case .angle(let a, let vertex, let c):
            return call("Angle", [a, vertex, c])

        case .measurement(let kind, let refs):
            guard let command = SketchScript.command(for: kind) else {
                return nil
            }
            return call(command, refs)

        case .functionPlot(let expression):
            return "Function(\(SketchScript.quoted(expression)))"

        case .construction(let kind):
            switch kind {
            case .perpendicularBisector(let a, let b):
                return call("PerpendicularBisector", [a, b])
            case .radicalAxis(let a, let b):
                return call("RadicalAxis", [a, b])
            case .tangentPointToCircle, .tangentCircleToCircle:
                return nil
            }

        case .vector(let kind):
            switch kind {
            case .fromPoints(let from, let to):
                return call("Vector", [from, to])
            case .sum:
                return nil
            }

        case .pointOnPath, .calculation, .caption, .transformed, .locus, .parameter,
             .coordinateSystem, .graph, .table:
            return nil
        }
    }
}
