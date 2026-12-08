// Measurement, angle and calculation results, with their display text.

import Foundation

extension GeometryEval {

    /// Resolves one measurement into its value, display text and label anchor.
    /// Lengths print in `settings.lengthUnit` and angles in `settings.angleUnit` at
    /// `settings.precision`; a coordinate-system reference supplies the frame, and
    /// a missing parent leaves the result empty.
    mutating func measurement(kind: MeasureKind, refs: [UUID]) -> EvalResult {
        var result = EvalResult()
        let precision = settings.precision
        var frameOrigin = Vec2.zero
        var frameUnit = settings.lengthUnit
        // Read the coordinate frame when one of the references names it.
        if refs.count >= 2,
           let object = objects[refs[1]],
           case .coordinateSystem(_, let originID, _, let unit) = object.kind,
           let origin = point(originID) {
            frameOrigin = origin
            frameUnit = unit
        }
        let framePerUnit = max(frameUnit.perUnit, 1e-6)
        /// Joins the parent names for a label, with no separators.
        func labels(_ ids: [UUID]) -> String {
            ids.map { name(of: $0) }.joined()
        }
        // Compute the number, its text and where the label sits.
        switch kind {
        case .distance:
            if refs.count >= 2, let a = point(refs[0]), let b = point(refs[1]) {
                let value = a.distance(to: b)
                result.value = value
                result.text = "m\(namesSuffix(Array(refs.prefix(2)))) = \(formatLength(value))"
                result.anchor = a.lerp(to: b, 0.5) + Vec2(0, 0.28)
            }
        case .length:
            if let first = refs.first,
               let evaluated = path(first),
               let value = evaluated.length(settings: settings) {
                result.value = value
                result.text = "m\(nameSuffix(first)) = \(formatLength(value))"
                result.anchor = (evaluated.boundingBox?.center ?? .zero) + Vec2(0, 0.28)
            }
        case .perimeter:
            if let first = refs.first,
               let evaluated = path(first),
               case .polygon(let points) = evaluated {
                let value = polygonLength(points)
                result.value = value
                result.text = "Perimeter\(nameSuffix(first)) = \(formatLength(value))"
                result.anchor = (evaluated.boundingBox?.center ?? .zero) + Vec2(0, 0.3)
            }
        case .circumference:
            if let first = refs.first,
               let evaluated = path(first),
               case .circle(let center, let radius) = evaluated {
                let value = 2 * Double.pi * radius
                result.value = value
                result.text = "Circumference\(nameSuffix(first)) = \(formatLength(value))"
                result.anchor = center + Vec2(0, radius + 0.3)
            }
        case .angle:
            if refs.count >= 3, let angle = angleGeometry(a: refs[0], vertex: refs[1], c: refs[2]) {
                result.value = angle.value
                result.anglePoints = (angle.start, angle.vertex, angle.end)
                result.angleValue = angle.value
                let names = labels(Array(refs.prefix(3)))
                result.text = names.isEmpty
                    ? "angle = \(formatAngle(angle.value))"
                    : "\(names) = \(formatAngle(angle.value))"
                result.anchor = angle.vertex + angle.bisector * Metrics.measuredAngleLabelRadius
            }
        case .arcAngle:
            if let first = refs.first,
               let evaluated = path(first),
               case .arc(_, _, _, let sweep) = evaluated {
                let angle = settings.angleUnit == .degrees ? abs(sweep) : sweep
                result.value = angle
                result.text = "m\(nameSuffix(first)) = \(formatAngle(angle))"
                result.anchor = arcLabelAnchor(evaluated)
            }
        case .arcLength:
            if let first = refs.first,
               let evaluated = path(first),
               case .arc(_, let radius, _, let sweep) = evaluated {
                let length = radius * abs(sweep)
                result.value = length
                let arcName = name(of: first)
                result.text = arcName.isEmpty
                    ? "length = \(formatLength(length))"
                    : "\(arcName) length = \(formatLength(length))"
                result.anchor = arcLabelAnchor(evaluated)
            }
        case .area:
            if let first = refs.first, let evaluated = path(first) {
                var area: Double?
                if case .polygon(let points) = evaluated, points.count >= 3 {
                    area = polygonArea(points)
                } else if case .circle(_, let radius) = evaluated {
                    area = Double.pi * radius * radius
                }
                if let area {
                    result.value = area
                    result.text = "Area\(nameSuffix(first)) = \(formatArea(area))"
                    result.anchor = (evaluated.boundingBox?.center ?? .zero) + Vec2(0, -0.3)
                }
            }
        case .radius:
            if let first = refs.first,
               let evaluated = path(first),
               case .circle(let center, let radius) = evaluated {
                result.value = radius
                result.text = "r\(nameSuffix(first)) = \(formatLength(radius))"
                result.anchor = center + Vec2(radius * 0.55, 0.3)
            }
        case .ratio:
            if refs.count >= 2,
               let firstPath = path(refs[0]),
               let secondPath = path(refs[1]),
               let firstLength = firstPath.length(settings: settings),
               let secondLength = secondPath.length(settings: settings),
               secondLength > Metrics.degenerate {
                let value = firstLength / secondLength
                let names = [refs[0], refs[1]].map { name(of: $0) }.filter { !$0.isEmpty }
                let label = names.isEmpty ? "ratio" : names.joined(separator: "/")
                result.value = value
                result.text = "\(label) = \(formatNumber(value, precision: precision))"
                result.anchor = (firstPath.boundingBox?.center ?? .zero) + Vec2(0, 0.3)
            }
        case .coordinates:
            if let first = refs.first, let p = point(first) {
                let name = name(of: first)
                let local = p - frameOrigin
                let x = formatNumber(local.x / framePerUnit, precision: precision)
                let y = formatNumber(local.y / framePerUnit, precision: precision)
                result.value = local.x
                result.text = name.isEmpty ? "(\(x),\(y))" : "\(name) = (\(x),\(y))"
                result.anchor = p + Vec2(0.55, 0.5)
            }
        case .abscissa:
            if let first = refs.first, let p = point(first) {
                let local = p.x - frameOrigin.x
                result.value = local
                result.text = "x\(nameSuffix(first)) = \(formatNumber(local / framePerUnit, precision: precision)) \(frameUnit.short)"
                result.anchor = p + Vec2(0.55, 0.35)
            }
        case .ordinate:
            if let first = refs.first, let p = point(first) {
                let local = p.y - frameOrigin.y
                result.value = local
                result.text = "y\(nameSuffix(first)) = \(formatNumber(local / framePerUnit, precision: precision)) \(frameUnit.short)"
                result.anchor = p + Vec2(0.55, 0.1)
            }
        case .polarDistance:
            if let first = refs.first, let p = point(first) {
                let distance = (p - frameOrigin).length
                result.value = distance
                result.text = "r\(nameSuffix(first)) = \(formatNumber(distance / framePerUnit, precision: precision)) \(frameUnit.short)"
                result.anchor = p + Vec2(0.55, -0.15)
            }
        case .polarDirection:
            if let first = refs.first, let p = point(first) {
                var direction = atan2(p.y - frameOrigin.y, p.x - frameOrigin.x)
                if settings.angleUnit == .degrees, direction < 0 {
                    direction += 2 * .pi
                }
                result.value = direction
                result.text = "θ\(nameSuffix(first)) = \(formatAngle(direction))"
                result.anchor = p + Vec2(0.55, -0.4)
            }
        case .coordinateDistance:
            if refs.count >= 2, let a = point(refs[0]), let b = point(refs[1]) {
                var first = a
                var second = b
                var unit = settings.lengthUnit
                if refs.count >= 3,
                   let object = objects[refs[2]],
                   case .coordinateSystem(_, let originID, _, let systemUnit) = object.kind,
                   let origin = point(originID) {
                    first = a - origin
                    second = b - origin
                    unit = systemUnit
                }
                let dx = second.x - first.x
                let dy = second.y - first.y
                let perUnit = max(unit.perUnit, 1e-6)
                result.value = hypot(b.x - a.x, b.y - a.y)
                let pair = [refs[0], refs[1]].map { name(of: $0) }
                    .filter { !$0.isEmpty }.joined(separator: " ")
                result.text = (pair.isEmpty ? "Δx" : "Δx \(pair)") + " = "
                    + "\(formatNumber(dx / perUnit, precision: settings.precision)) \(unit.short), "
                    + "Δy = \(formatNumber(dy / perUnit, precision: settings.precision)) \(unit.short)"
                result.anchor = a.lerp(to: b, 0.5) + Vec2(0, 0.28)
            }
        case .equation:
            if let first = refs.first, let evaluated = path(first) {
                result.text = equationText(for: evaluated, name: name(of: first))
                result.anchor = (evaluated.boundingBox?.center ?? .zero) + Vec2(0, 0.3)
            }
        case .slope:
            if let first = refs.first, let evaluated = path(first), let straight = evaluated.straight {
                let delta = straight.b - straight.a
                if abs(delta.x) < Metrics.epsilon {
                    result.text = "Slope\(nameSuffix(first)) = undefined"
                } else {
                    let slope = delta.y / delta.x
                    result.value = slope
                    let text = formatNumber(slope, precision: precision)
                    result.text = "Slope\(nameSuffix(first)) = \(text)"
                }
                result.anchor = (evaluated.boundingBox?.center ?? .zero) + Vec2(0, 0.28)
            }
        }
        return result
    }

    /// Resolves a measurement table into a header row and one row per driver
    /// sample, with the driver's coordinates in the canvas unit and each
    /// measurement's value in its own display unit.
    mutating func tableResult(driver: UUID, measures: [UUID]) -> EvalResult {
        var result = EvalResult()
        guard let driverObject = objects[driver],
              case .pointOnPath(let pathID, _) = driverObject.kind,
              let driverPath = path(pathID) else {
            return result
        }
        let range = tableParameterRange(for: driverPath)
        let rows = max(2, SketchMetrics.measurementTableRows)
        let unit = max(settings.lengthUnit.perUnit, 1e-6)
        // Build the header and every sampled row.
        var cells: [[String]] = [["x", "y"] + measures.map { tableHeader($0) }]
        for row in 0..<rows {
            let progress = Double(row) / Double(rows - 1)
            let param = range.lowerBound + (range.upperBound - range.lowerBound) * progress
            var sample = tableEvaluator(driver: driver, param: param)
            var line: [String] = []
            if let point = sample.point(driver) {
                line.append(formatNumber(point.x / unit, precision: settings.precision))
                line.append(formatNumber(point.y / unit, precision: settings.precision))
            } else {
                line.append("—")
                line.append("—")
            }
            for id in measures {
                line.append(tableCell(id, evaluator: &sample))
            }
            cells.append(line)
        }
        result.text = tableText(cells)
        result.anchor = point(driver)
        return result
    }

    /// The parameter interval a table sweeps: the whole 0–1 domain of a measured
    /// path, or a default x window for a function plot.
    private func tableParameterRange(for path: EvalPath) -> ClosedRange<Double> {
        switch path {
        case .functionPlot:
            return -10.0...10.0
        default:
            return 0.0...1.0
        }
    }

    /// A fresh evaluator with the driver's parameter replaced, so a table can
    /// read dependent measurements at a sample without moving the point.
    private func tableEvaluator(driver: UUID, param: Double) -> GeometryEval {
        var copy = objects
        if let object = copy[driver], case .pointOnPath(let pathID, _) = object.kind {
            copy[driver]?.kind = .pointOnPath(path: pathID, param: param)
        }
        return GeometryEval(objects: Array(copy.values), settings: settings)
    }

    /// The column heading for a table measurement: its label, else the measure
    /// name, else the derivation's own name.
    private func tableHeader(_ id: UUID) -> String {
        guard let object = objects[id] else {
            return "?"
        }
        if !object.label.isEmpty {
            return object.label
        }
        switch object.kind {
        case .measurement(let kind, _):
            switch kind {
            case .distance, .length, .perimeter, .circumference, .arcLength, .radius,
                 .abscissa, .ordinate, .polarDistance, .coordinateDistance:
                return "\(kind.title) (\(settings.lengthUnit.short))"
            case .angle, .arcAngle, .polarDirection:
                return "\(kind.title) (\(settings.angleUnit.short))"
            case .area:
                return "\(kind.title) (\(settings.lengthUnit.short)²)"
            case .ratio, .slope, .coordinates, .equation:
                return kind.title
            }
        case .calculation:
            return "Value"
        default:
            let name = name(of: id)
            return name.isEmpty ? "Value" : name
        }
    }

    /// One sampled cell: a measurement's value in display units, a calculation's
    /// number, or a dash when the object does not evaluate.
    private func tableCell(_ id: UUID, evaluator: inout GeometryEval) -> String {
        let value = evaluator.evaluate(id).value
        guard let value, value.isFinite else {
            return "—"
        }
        if case .measurement(let kind, _)? = objects[id]?.kind {
            return tableNumber(value, kind: kind)
        }
        return formatNumber(value, precision: settings.precision)
    }

    /// Formats a measurement value for a table: lengths and areas in the display
    /// unit, angles in the chosen angle unit, plain numbers otherwise.
    private func tableNumber(_ value: Double, kind: MeasureKind) -> String {
        let precision = settings.precision
        let perUnit = max(settings.lengthUnit.perUnit, 1e-6)
        switch kind {
        case .distance, .length, .perimeter, .circumference, .arcLength, .radius,
             .abscissa, .ordinate, .polarDistance, .coordinateDistance:
            return formatNumber(value / perUnit, precision: precision)
        case .angle, .arcAngle, .polarDirection:
            let shown = settings.angleUnit == .radians ? value : value * 180 / .pi
            return formatNumber(shown, precision: precision)
        case .area:
            return formatNumber(value / (perUnit * perUnit), precision: precision)
        case .ratio, .slope, .coordinates, .equation:
            return formatNumber(value, precision: precision)
        }
    }

    /// Lays the table out as fixed-width columns for a monospaced label: the
    /// header left-aligned and every number right-aligned.
    private func tableText(_ cells: [[String]]) -> String {
        guard let first = cells.first else {
            return ""
        }
        var widths = Array(repeating: 0, count: first.count)
        for row in cells {
            for (index, cell) in row.enumerated() where index < widths.count {
                widths[index] = max(widths[index], cell.count)
            }
        }
        var lines: [String] = []
        for (rowIndex, row) in cells.enumerated() {
            var parts: [String] = []
            for (index, cell) in row.enumerated() {
                guard index < widths.count else {
                    parts.append(cell)
                    continue
                }
                let missing = max(0, widths[index] - cell.count)
                let padding = String(repeating: " ", count: missing)
                parts.append(rowIndex == 0 ? cell + padding : padding + cell)
            }
            lines.append(parts.joined(separator: "  "))
        }
        return lines.joined(separator: "\n")
    }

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

    /// Wraps an angle into 0..<2π with one modulo of a full turn, keeping arc
    /// sweeps and root angles comparable.
    func positiveAngle(_ angle: Double) -> Double {
        let twoPi = 2 * Double.pi
        var value = angle.truncatingRemainder(dividingBy: twoPi)
        if value < 0 {
            value += twoPi
        }
        return value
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

    // MARK: - hot text

    /// Resolves `{{name}}` tokens in a caption to the live value of the
    /// measurement, calculation, parameter or angle that carries that name.
    /// Unknown tokens stay as typed, so a half-written caption keeps its text.
    mutating func resolveHotText(_ text: String) -> String {
        guard text.contains("{{") else {
            return text
        }
        var result = ""
        var rest = Substring(text)
        while let open = rest.range(of: "{{") {
            result += rest[..<open.lowerBound]
            let after = rest[open.upperBound...]
            guard let close = after.range(of: "}}") else {
                result += "{{" + after
                return result
            }
            let name = after[..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            if let value = hotTextValue(named: name) {
                result += value
            } else {
                result += "{{" + after[..<close.upperBound]
            }
            rest = after[close.upperBound...]
        }
        result += rest
        return result
    }

    /// The names a caption can embed, in draw order, derived from the printed
    /// card text of each measurement-like object and de-duplicated.
    mutating func hotTextNames() -> [String] {
        var names: [String] = []
        var seen: Set<String> = []
        for object in objects.values.sorted(by: { $0.order < $1.order }) {
            guard isHotTextSource(object.kind), let name = hotTextName(object) else {
                continue
            }
            if seen.insert(name).inserted {
                names.append(name)
            }
        }
        return names
    }

    /// The live value behind one `{{name}}` token: the value half of the
    /// referenced card, or the object's name when it has no text.
    private mutating func hotTextValue(named token: String) -> String? {
        guard let id = hotTextObject(named: token), let object = objects[id] else {
            return nil
        }
        let result = evaluate(id)
        guard let text = result.text, !text.isEmpty else {
            return result.point != nil ? name(of: id) : nil
        }
        return hotTextValue(of: text, kind: object.kind)
    }

    /// Finds the object a token names: an exact label first, then the printed
    /// name of an unlabelled card.
    private mutating func hotTextObject(named name: String) -> UUID? {
        let ordered = objects.values.sorted { $0.order < $1.order }
        for object in ordered where isHotTextSource(object.kind) && object.label == name {
            return object.id
        }
        for object in ordered where isHotTextSource(object.kind) && object.label.isEmpty {
            if hotTextName(object) == name {
                return object.id
            }
        }
        return nil
    }

    /// Whether a kind carries text a caption can embed.
    private func isHotTextSource(_ kind: ObjectKind) -> Bool {
        switch kind {
        case .measurement, .calculation, .parameter, .angle:
            return true
        default:
            return false
        }
    }

    /// The name shown for an embeddable object: its label, else the left half of
    /// its printed value. Unlabelled cards add a short id suffix, so several
    /// measurements with the same printed prefix stay separately addressable.
    private mutating func hotTextName(_ object: SketchObject) -> String? {
        if !object.label.isEmpty {
            return object.label
        }
        guard let text = evaluate(object.id).text, !text.isEmpty,
              let name = hotTextSplit(text, kind: object.kind)?.name,
              !name.isEmpty else {
            return nil
        }
        return "\(name) #\(object.id.uuidString.prefix(6))"
    }

    /// Splits a card's text into its printed name and value. Equations keep their
    /// "y = …" side by splitting on the colon instead. The first separator is used,
    /// so a two-part reading such as "Δx AB = 3 cm, Δy = 4 cm" keeps its whole value.
    private func hotTextSplit(_ text: String, kind: ObjectKind) -> (name: String, value: String)? {
        if case .measurement(.equation, _) = kind, let range = text.range(of: ": ") {
            return (String(text[..<range.lowerBound]), String(text[range.upperBound...]))
        }
        guard let range = text.range(of: " = ") else {
            return nil
        }
        return (String(text[..<range.lowerBound]), String(text[range.upperBound...]))
    }

    /// Returns the value half of a card's text, or the whole text when it has no
    /// printable name to split off.
    private func hotTextValue(of text: String, kind: ObjectKind) -> String {
        hotTextSplit(text, kind: kind)?.value ?? text
    }
}
