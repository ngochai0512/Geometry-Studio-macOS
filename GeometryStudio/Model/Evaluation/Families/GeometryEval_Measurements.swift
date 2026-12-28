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
}
