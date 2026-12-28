// Selection metrics and measurement tables for the status bar and inspector.

import SwiftUI

extension SketchModel {

    // MARK: measurement tables

    /// The driver and columns a measurement table would use from the selection,
    /// or nil when it is missing a point on a path or a measurement.
    private func measurementTableSelection() -> (driver: UUID, measures: [UUID])? {
        var driver: UUID?
        var measures: [UUID] = []
        for object in selectedObjects {
            switch object.kind {
            case .pointOnPath:
                if driver == nil {
                    driver = object.id
                }
            case .measurement, .calculation:
                measures.append(object.id)
            default:
                break
            }
        }
        // A measurement that already reads a point on a path can supply the
        // driver on its own, so selecting the card is enough to tabulate it.
        if driver == nil {
            for id in measures {
                guard let measure = objectByID(id) else {
                    continue
                }
                let found = parents(of: measure).first { parentID in
                    guard let parent = objectByID(parentID) else {
                        return false
                    }
                    if case .pointOnPath = parent.kind {
                        return true
                    }
                    return false
                }
                if let found {
                    driver = found
                    break
                }
            }
        }
        guard let driver, !measures.isEmpty else {
            return nil
        }
        return (driver, measures)
    }

    /// True when the selection can become a table: a point on a path to drive it
    /// and at least one measurement or calculation to tabulate.
    var canAddMeasurementTable: Bool {
        measurementTableSelection() != nil
    }

    /// Adds a table that samples the selected measurements as the selected driver
    /// point moves along its path, in one undo step.
    func addMeasurementTable() {
        guard let plan = measurementTableSelection() else {
            statusMessage = Strings.Status.selectPathPointAndMeasurement
            return
        }
        checkpoint(String(localized: "Add Table"))
        var object = makeObject(kind: .table(driver: plan.driver, measures: plan.measures))
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.offset = Vec2(0.7, 0.7)
        object.showLabel = true
        objects.append(object)
        selection = [object.id]
        statusMessage = Strings.Status.tableAdded
    }

    struct SelectionMetrics {
        var area: Double
        var perimeter: Double
    }

    /// The readout beside the pointer while a point is dragged: its position in the sketch's
    /// length unit and precision, then up to three measurements that reference it.
    func dragReadout(for id: UUID) -> [(String, String)] {
        guard let object = objectByID(id), let point = evaluated(id).point else {
            return []
        }
        // Format the position in the sketch's length unit and precision.
        let unit = settings.lengthUnit
        let formatter = evaluator()
        let x = formatter.formatNumber(point.x / unit.perUnit, precision: settings.precision)
        let y = formatter.formatNumber(point.y / unit.perUnit, precision: settings.precision)
        var rows: [(String, String)] = [
            (object.label.isEmpty ? String(localized: "Point") : object.label, "(\(x),\(y))")
        ]
        // Append the measurements that reference this point, at most three.
        for measurement in objects {
            guard case .measurement(let kind, let refs) = measurement.kind,
                  refs.contains(id),
                  let text = evaluated(measurement.id).text else {
                continue
            }
            rows.append((measurement.label.isEmpty ? kind.title : measurement.label, text))
            if rows.count >= 4 {
                break
            }
        }
        return rows
    }

    /// Combined area and perimeter of the selected regions and paths, for the status bar.
    /// Polygon sides that are also selected segments count once, and rays and lines are
    /// skipped because they have no finite perimeter.
    func selectionMetrics() -> SelectionMetrics? {
        guard !selection.isEmpty else {
            return nil
        }
        var area = 0.0
        var perimeter = 0.0
        var e = evaluator()
        // Collect the polygon edges so their sides are not counted twice.
        var polygonEdges: Set<String> = []
        for id in selection {
            guard let object = objectByID(id), object.visible,
                  case .polygon(let vertices) = object.kind else {
                continue
            }
            for index in vertices.indices {
                polygonEdges.insert(edgeKey(vertices[index], vertices[(index + 1) % vertices.count]))
            }
        }
        // Accumulate area and perimeter from each visible selection member.
        for id in selection {
            guard let object = objectByID(id), object.visible else {
                continue
            }
            if case .segment(let a, let b) = object.kind,
               polygonEdges.contains(edgeKey(a, b)) {
                // A polygon already contributes this side's length.
                continue
            }
            let result = e.evaluate(id)
            if let fill = result.fill {
                area += polygonArea(of: fill)
            }
            if let path = result.path {
                switch path {
                case .polygon:
                    perimeter += path.length(settings: settings) ?? 0
                    area += polygonArea(of: path)
                case .circle(_, let radius):
                    area += Double.pi * radius * radius
                    perimeter += 2 * Double.pi * radius
                case .arc(_, let radius, _, let sweep):
                    perimeter += radius * abs(sweep)
                case .segment:
                    perimeter += path.length(settings: settings) ?? 0
                case .polyline:
                    perimeter += path.length(settings: settings) ?? 0
                case .ray, .line, .functionPlot:
                    break
                }
            }
        }
        guard area > 0 || perimeter > 0 else {
            return nil
        }
        return SelectionMetrics(area: area, perimeter: perimeter)
    }

    /// A key for an edge that ignores endpoint order, so A–B and B–A match.
    private func edgeKey(_ a: UUID, _ b: UUID) -> String {
        let first = a.uuidString
        let second = b.uuidString
        return first < second ? "\(first)|\(second)" : "\(second)|\(first)"
    }

    /// The area inside a polygon path by the shoelace formula; fewer than three points give 0.
    private func polygonArea(of path: EvalPath) -> Double {
        guard case .polygon(let points) = path, points.count >= 3 else {
            return 0
        }
        var sum = 0.0
        for index in points.indices {
            let a = points[index]
            let b = points[(index + 1) % points.count]
            sum += a.cross(b)
        }
        return abs(sum) / 2
    }

    /// The names a caption can embed through `{{name}}`, taken from the printed
    /// text of the sketch's measurements, calculations, parameters and angles.
    func hotTextNames() -> [String] {
        var eval = evaluator()
        return eval.hotTextNames()
    }

}
