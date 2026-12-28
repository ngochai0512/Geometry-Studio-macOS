// Load-time document repair: the counters and fixes applied after decoding.

import Foundation

// MARK: - Load-time repair

/// What a load-time repair found or changed, so the window can explain it once.
struct DocumentRepair: Equatable {
    var duplicateIDs = 0
    var danglingReferences = 0
    var repairedValues = 0
    var droppedToolOutputs = 0

    var isEmpty: Bool {
        duplicateIDs == 0
            && danglingReferences == 0
            && repairedValues == 0
            && droppedToolOutputs == 0
    }

    /// One plain-language sentence listing everything the check found.
    var summary: String {
        var parts: [String] = []
        if duplicateIDs == 1 {
            parts.append(String(localized: "1 duplicate object ID was replaced"))
        } else if duplicateIDs > 1 {
            parts.append(String(format: String(localized: "%lld duplicate object IDs were replaced"),
                                duplicateIDs))
        }
        if danglingReferences == 1 {
            parts.append(String(localized: "1 reference points at a missing object"))
        } else if danglingReferences > 1 {
            parts.append(String(format: String(localized: "%lld references point at missing objects"),
                                danglingReferences))
        }
        if repairedValues == 1 {
            parts.append(String(localized: "1 invalid value was reset"))
        } else if repairedValues > 1 {
            parts.append(String(format: String(localized: "%lld invalid values were reset"),
                                repairedValues))
        }
        if droppedToolOutputs == 1 {
            parts.append(String(localized: "1 stale custom-tool output was removed"))
        } else if droppedToolOutputs > 1 {
            parts.append(String(format: String(localized: "%lld stale custom-tool outputs were removed"),
                                droppedToolOutputs))
        }
        return String(format: String(localized: "Geometry Studio checked this sketch: %@."),
                      parts.joined(separator: "; "))
    }
}

extension SketchDocument {
    /// Repairs problems a hand-edited or partly damaged document can contain:
    /// duplicate IDs, non-finite numbers, stale marks and tool outputs. Dangling
    /// parent references are counted but kept, because deleting a user's object
    /// is worse than drawing nothing for it.
    mutating func repair() -> DocumentRepair {
        var report = DocumentRepair()

        // Replace duplicate IDs, keeping the first object that claimed each id.
        var seen: Set<UUID> = []
        for index in objects.indices {
            if !seen.insert(objects[index].id).inserted {
                objects[index].id = UUID()
                report.duplicateIDs += 1
            }
        }

        // Repair values and count references that still point nowhere.
        let ids = Set(objects.map(\.id))
        for index in objects.indices {
            report.danglingReferences += objects[index].kind.referencedIDs
                .filter { !ids.contains($0) }
                .count
            report.repairedValues += objects[index].repairValues()
        }

        // A mark that names a missing object would make the next transform fail.
        report.repairedValues += marks.repair(against: ids)

        // Tool outputs must name objects inside their own template.
        for index in customTools.indices {
            let templateIDs = Set(customTools[index].template.map(\.id))
            let before = customTools[index].outputs.count
            customTools[index].outputs.removeAll { !templateIDs.contains($0) }
            report.droppedToolOutputs += before - customTools[index].outputs.count
        }
        return report
    }
}

private extension SketchObject {
    /// Resets values the geometry cannot evaluate, returning how many changed.
    mutating func repairValues() -> Int {
        var fixes = 0

        // Positions and drag offsets must be finite.
        if let current = position,
           !current.x.isFinite || !current.y.isFinite {
            position = .zero
            fixes += 1
        }
        if !offset.x.isFinite || !offset.y.isFinite {
            offset = .zero
            fixes += 1
        }

        // Style values must stay inside the inspector's range.
        if !style.lineWidth.isFinite || style.lineWidth <= 0 {
            style.lineWidth = LineWeight.regular.width
            fixes += 1
        }
        if !style.pointSize.isFinite || style.pointSize <= 0 {
            style.pointSize = 5.5
            fixes += 1
        }
        if !style.fillOpacity.isFinite {
            style.fillOpacity = 0.12
            fixes += 1
        } else {
            let clamped = min(max(style.fillOpacity, 0), 1)
            if clamped != style.fillOpacity {
                style.fillOpacity = clamped
                fixes += 1
            }
        }
        if style.tickCount < 0 || style.tickCount > 3 {
            style.tickCount = min(max(style.tickCount, 0), 3)
            fixes += 1
        }

        // Kind-specific numbers.
        switch kind {
        case .freePoint, .midpoint, .segment, .ray, .line, .perpendicular,
             .parallel, .angleBisector, .circle, .arcOnCircle, .arcThroughPoints,
             .polygon, .angle, .measurement, .calculation, .caption, .functionPlot,
             .locus, .vector, .table:
            break

        case .pointOnPath(let path, let param):
            if !param.isFinite {
                kind = .pointOnPath(path: path, param: 0)
                fixes += 1
            }

        case .intersection(let a, let b, let index):
            if index < 0 {
                kind = .intersection(a: a, b: b, index: 0)
                fixes += 1
            }

        case .circleRadius(let center, let radius):
            if !radius.isFinite || radius <= 0 {
                kind = .circleRadius(center: center, radius: 0.01)
                fixes += 1
            }

        case .parameter(let value, let minimum, let maximum):
            var newValue = value
            var low = minimum
            var high = maximum
            if !newValue.isFinite {
                newValue = 0
                fixes += 1
            }
            if !low.isFinite {
                low = 0
                fixes += 1
            }
            if !high.isFinite {
                high = 1
                fixes += 1
            }
            if low > high {
                swap(&low, &high)
                fixes += 1
            }
            let clamped = min(max(newValue, low), high)
            if clamped != newValue {
                newValue = clamped
                fixes += 1
            }
            if newValue != value || low != minimum || high != maximum {
                kind = .parameter(value: newValue, minimum: low, maximum: high)
            }

        case .transformed(let source, let storedSpec):
            var spec = storedSpec
            var changed = false
            if !spec.angle.isFinite {
                spec.angle = 90
                fixes += 1
                changed = true
            }
            if !spec.factor.isFinite {
                spec.factor = 2
                fixes += 1
                changed = true
            }
            if !spec.dx.isFinite {
                spec.dx = 1
                fixes += 1
                changed = true
            }
            if !spec.dy.isFinite {
                spec.dy = 0
                fixes += 1
                changed = true
            }
            if changed {
                kind = .transformed(source: source, spec: spec)
            }

        case .construction(let construction):
            switch construction {
            case .perpendicularBisector, .radicalAxis:
                break
            case .tangentPointToCircle(let point, let circle, let index):
                if index < 0 {
                    kind = .construction(.tangentPointToCircle(point: point,
                                                               circle: circle,
                                                               index: 0))
                    fixes += 1
                }
            case .tangentCircleToCircle(let a, let b, let index):
                if index < 0 {
                    kind = .construction(.tangentCircleToCircle(a: a, b: b, index: 0))
                    fixes += 1
                }
            }

        case .coordinateSystem(let kindValue, let origin, let step, let unit):
            if !step.isFinite || step <= 0 {
                kind = .coordinateSystem(kind: kindValue, origin: origin, step: 1, unit: unit)
                fixes += 1
            }

        case .graph(let feature):
            switch feature {
            case .derivative:
                break
            case .integral(let expression, let from, let to):
                let newFrom = from.isFinite ? from : 0
                let newTo = to.isFinite ? to : 0
                if newFrom != from || newTo != to {
                    kind = .graph(.integral(expression, from: newFrom, to: newTo))
                    fixes += 1
                }
            case .tangent(let expression, let x):
                if !x.isFinite {
                    kind = .graph(.tangent(expression, x: 0))
                    fixes += 1
                }
            case .table(let expression, let from, let to, let step):
                let newFrom = from.isFinite ? from : 0
                let newTo = to.isFinite ? to : 0
                let newStep = (step.isFinite && step != 0) ? step : 1
                if newFrom != from || newTo != to || newStep != step {
                    kind = .graph(.table(expression, from: newFrom, to: newTo, step: newStep))
                    fixes += 1
                }
            }
        }
        return fixes
    }
}
