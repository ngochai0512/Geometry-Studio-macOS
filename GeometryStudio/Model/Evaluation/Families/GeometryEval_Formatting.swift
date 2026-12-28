// Measurement formatting, labels and equation text.

import Foundation

extension GeometryEval {

    /// Places an arc's label one 0.3 unit outside its middle, or returns nil when
    /// the path is not an arc.
    func arcLabelAnchor(_ path: EvalPath) -> Vec2? {
        guard case .arc(let center, let radius, let start, let sweep) = path else {
            return nil
        }
        let angle = start + sweep / 2
        return center + Vec2(cos(angle), sin(angle)) * (radius + 0.3)
    }

    /// Returns the short name an object is referred to by in labels and definitions.
    /// Points use their own label and may be empty; segments and lines join their
    /// endpoint labels, circles and arcs get a kind word, and others use their label.
    func name(of id: UUID) -> String {
        guard let object = objects[id] else {
            return "?"
        }
        switch object.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return object.label
        case .segment(let a, let b), .ray(let a, let b), .line(let a, let b):
            return label(of: a) + label(of: b)
        case .circle(let center, _), .circleRadius(let center, _):
            if !object.label.isEmpty {
                return object.label
            }
            let centerName = label(of: center)
            return centerName.isEmpty ? "circle" : "circle \(centerName)"
        case .arcOnCircle(_, let start, let end):
            return arcName(object, labels: joinedLabels([start, end]))
        case .arcThroughPoints(let a, let b, let c):
            return arcName(object, labels: joinedLabels([a, b, c]))
        case .polygon(let vertices):
            return joinedLabels(vertices)
        default:
            return object.label
        }
    }

    /// Returns the object's own label, or an empty string when it is unknown or
    /// unlabelled.
    func label(of id: UUID) -> String {
        objects[id]?.label ?? ""
    }

    /// Returns the name preceded by a space, or nothing when the object has no
    /// name, so a card reads "m = 3.2 cm" rather than "m  = 3.2 cm".
    func nameSuffix(_ id: UUID) -> String {
        let text = name(of: id)
        return text.isEmpty ? "" : " \(text)"
    }

    /// Joins several parent names and prefixes the non-empty result with a
    /// space, for labels such as "m AB".
    func namesSuffix(_ ids: [UUID]) -> String {
        let text = ids.map { name(of: $0) }.joined()
        return text.isEmpty ? "" : " \(text)"
    }

    /// Joins the non-empty labels of several objects with no separators, as a
    /// segment name does.
    func joinedLabels(_ ids: [UUID]) -> String {
        ids.compactMap { objects[$0]?.label }.filter { !$0.isEmpty }.joined()
    }

    /// Returns the name an arc shows: its own label, else "arc" plus the joined
    /// endpoint labels, else just "arc".
    func arcName(_ object: SketchObject, labels: String) -> String {
        if !object.label.isEmpty {
            return object.label
        }
        return labels.isEmpty ? "arc" : "arc \(labels)"
    }

    /// Evaluates a calculation expression against the sketch's named values from
    /// `calculationVariables`, printing "expression = value" at `settings.precision`,
    /// or "undefined" when it cannot be parsed or evaluated.
    mutating func calculationResult(_ expression: String) -> EvalResult {
        var result = EvalResult()
        var parser = Expression(expression)
        parser?.setAngleUnit(settings.angleUnit)
        // Gather the values the expression may name.
        let variables = calculationVariables()
        guard var parsed = parser, let value = parsed.evaluate(variables: variables) else {
            result.text = "\(expression) = undefined"
            return result
        }
        result.text = "\(expression) = \(formatNumber(value, precision: settings.precision))"
        result.value = value
        result.anchor = objects.values.first(where: { object in
            if case .measurement = object.kind {
                return true
            }
            return false
        })?.position ?? .zero
        return result
    }

    /// Maps every labelled measurement and parameter to the name a calculation can
    /// use, with spaces turned into underscores.
    mutating func calculationVariables() -> [String: Double] {
        var variables: [String: Double] = [:]
        for object in objects.values {
            // Measurements contribute their resolved value under their label.
            if case .measurement(let kind, let refs) = object.kind {
                let result = measurement(kind: kind, refs: refs)
                if let value = result.value, !object.label.isEmpty {
                    variables[object.label.replacingOccurrences(of: " ", with: "_")] = value
                }
            }
            if case .parameter(let value, _, _) = object.kind, !object.label.isEmpty {
                variables[object.label.replacingOccurrences(of: " ", with: "_")] = value
            }
        }
        return variables
    }

    /// Resolves an angle object into its arc points, value and label, placed
    /// `Metrics.angleLabelRadius` out along the bisector; a label prefixes "label = 42°".
    mutating func angleResult(
        a: UUID,
        vertex: UUID,
        c: UUID,
        label: String
    ) -> EvalResult {
        var result = EvalResult()
        guard let angle = angleGeometry(a: a, vertex: vertex, c: c) else {
            return result
        }
        let text = formatAngle(angle.value)
        result.value = angle.value
        result.angleValue = angle.value
        result.anglePoints = (angle.start, angle.vertex, angle.end)
        result.anchor = angle.vertex + angle.bisector * Metrics.angleLabelRadius
        // Older sketches stored angle labels as "m∠ABC". Strip that prefix so
        // the card and inspector agree with the current "ABC" naming.
        let displayLabel = label.hasPrefix("m∠") ? String(label.dropFirst(2)) : label
        result.text = displayLabel.isEmpty ? text : "\(displayLabel) = \(text)"
        return result
    }

    /// Measures the angle at `vertex` between the legs to `a` and `c` and builds the
    /// bisector used to place its label; nil when any parent is missing.
    mutating func angleGeometry(a: UUID, vertex: UUID, c: UUID) -> AngleGeometry? {
        guard let pa = point(a), let pv = point(vertex), let pc = point(c) else {
            return nil
        }
        let u = (pa - pv).normalized()
        let v = (pc - pv).normalized()
        let unsigned = acos(min(max(u.dot(v), -1), 1))
        // Plain degrees are undirected (0–180°); directed degrees and
        // radians keep the sign.
        let value = settings.angleUnit == .degrees ? unsigned : atan2(u.cross(v), u.dot(v))
        // Fall back to a perpendicular when the legs are back to back.
        var bisector = (u + v).normalized()
        if bisector.length < Metrics.epsilon {
            bisector = u.perpendicular()
        }
        return AngleGeometry(start: pa, vertex: pv, end: pc, value: value, bisector: bisector)
    }

    /// Formats a number for a label at `precision` decimals, capped at
    /// `Metrics.maximumFractionDigits`. Non-finite values read "undefined" and large
    /// magnitudes switch to `Metrics.scientificDigits` significant figures.
    func formatNumber(_ value: Double, precision: Int) -> String {
        if !value.isFinite {
            return "undefined"
        }
        if abs(value) >= Metrics.scientificThreshold {
            return String(format: "%.\(Metrics.scientificDigits)g", value)
        }
        let digits = max(0, min(precision, Metrics.maximumFractionDigits))
        return String(format: "%.\(digits)f", value)
    }

    /// Converts a world length to `settings.lengthUnit` and appends its short unit,
    /// for example "4.25 cm".
    func formatLength(_ cm: Double) -> String {
        let value = cm / settings.lengthUnit.perUnit
        return "\(formatNumber(value, precision: settings.precision)) \(settings.lengthUnit.short)"
    }

    /// Converts a world area to the square of `settings.lengthUnit` and appends the
    /// short unit with a superscript two.
    func formatArea(_ cm2: Double) -> String {
        let perUnit = settings.lengthUnit.perUnit
        let value = cm2 / (perUnit * perUnit)
        return "\(formatNumber(value, precision: settings.precision)) \(settings.lengthUnit.short)²"
    }

    /// Formats an angle in radians as degrees with a degree sign, or as radians with
    /// "rad" when `settings.angleUnit` is `.radians`.
    func formatAngle(_ radians: Double) -> String {
        if settings.angleUnit != .radians {
            return "\(formatNumber(radians * 180 / .pi, precision: settings.precision))°"
        }
        return "\(formatNumber(radians, precision: settings.precision)) rad"
    }

    /// Returns the equation text a path can show, or nil when it has none. Straight
    /// paths take the line form and circles the centre-radius form.
    func equationText(for path: EvalPath, name: String) -> String? {
        if let straight = path.straight {
            return lineEquationText(straight, name: name)
        }
        if case .circle(let center, let radius) = path {
            return circleEquationText(center: center, radius: radius, name: name)
        }
        return nil
    }

    /// Writes a straight path as "name: y = mx + b" at `settings.precision`, or as
    /// "name: x = c" when it is vertical within `Metrics.epsilon`.
    func lineEquationText(
        _ straight: (a: Vec2, b: Vec2, kind: Int),
        name: String
    ) -> String {
        let precision = settings.precision
        let delta = straight.b - straight.a
        let prefix = name.isEmpty ? "" : "\(name): "
        if abs(delta.x) < Metrics.epsilon {
            let x = formatNumber(straight.a.x / settings.lengthUnit.perUnit, precision: precision)
            return "\(prefix)x = \(x)"
        }
        let slope = delta.y / delta.x
        let intercept = straight.a.y - slope * straight.a.x
        let sign = intercept >= 0 ? "+" : "−"
        let slopeText = formatNumber(slope, precision: precision)
        let interceptText = formatNumber(abs(intercept), precision: precision)
        return "\(prefix)y = \(slopeText)x \(sign) \(interceptText)"
    }

    /// Writes a circle as "name: (x − h)² + (y − k)² = r²" in the canvas unit and
    /// precision, flipping the sign inside each bracket for negative coordinates.
    func circleEquationText(center: Vec2, radius: Double, name: String) -> String {
        let precision = settings.precision
        let perUnit = settings.lengthUnit.perUnit
        let x = center.x / perUnit
        let y = center.y / perUnit
        let r = radius / perUnit
        let xSign = x >= 0 ? "−" : "+"
        let ySign = y >= 0 ? "−" : "+"
        let xText = formatNumber(abs(x), precision: precision)
        let yText = formatNumber(abs(y), precision: precision)
        let radiusSquared = formatNumber(r * r, precision: precision)
        let prefix = name.isEmpty ? "" : "\(name): "
        return "\(prefix)(x \(xSign) \(xText))² + (y \(ySign) \(yText))² = \(radiusSquared)"
    }
}
