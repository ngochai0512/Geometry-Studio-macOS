// Pure clipboard helpers: copied-label naming and parent-id remapping.

import Foundation

/// Pure transformations used by copy, paste, duplicate and custom-tool replay.
enum SketchClipboardCodec {

    /// Keeps the original label when it is still unique. Points get the next free
    /// letter; other objects a numeric suffix such as "d 2" so calculation
    /// variables do not collide.
    static func uniqueLabel(for original: SketchObject, usedLabels: Set<String>,
                            nextPointLabel: () -> String) -> String {
        let label = original.label
        guard !label.isEmpty else {
            return label
        }
        guard usedLabels.contains(label) else {
            return label
        }
        switch original.kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return nextPointLabel()
        default:
            var index = 2
            while usedLabels.contains("\(label) \(index)") {
                index += 1
            }
            return "\(label) \(index)"
        }
    }


    /// Rewrites every parent id inside a kind through the copy map. Ids outside
    /// the payload are left alone, so the copy still resolves them.
    static func remappedKind(_ kind: ObjectKind, using map: [UUID: UUID]) -> ObjectKind {
        /// Maps a parent id to its copy, leaving ids outside the payload alone.
        func m(_ id: UUID) -> UUID {
            map[id] ?? id
        }
        switch kind {
        case .freePoint:
            return .freePoint
        case .pointOnPath(let path, let param):
            return .pointOnPath(path: m(path), param: param)
        case .midpoint(let a, let b):
            return .midpoint(a: m(a), b: m(b))
        case .intersection(let a, let b, let index):
            return .intersection(a: m(a), b: m(b), index: index)
        case .segment(let a, let b):
            return .segment(a: m(a), b: m(b))
        case .ray(let a, let b):
            return .ray(a: m(a), b: m(b))
        case .line(let a, let b):
            return .line(a: m(a), b: m(b))
        case .perpendicular(let line, let point):
            return .perpendicular(line: m(line), point: m(point))
        case .parallel(let line, let point):
            return .parallel(line: m(line), point: m(point))
        case .angleBisector(let a, let vertex, let c):
            return .angleBisector(a: m(a), vertex: m(vertex), c: m(c))
        case .circle(let center, let through):
            return .circle(center: m(center), through: m(through))
        case .circleRadius(let center, let radius):
            return .circleRadius(center: m(center), radius: radius)
        case .arcOnCircle(let circle, let start, let end):
            return .arcOnCircle(circle: m(circle), start: m(start), end: m(end))
        case .arcThroughPoints(let a, let b, let c):
            return .arcThroughPoints(a: m(a), b: m(b), c: m(c))
        case .polygon(let vertices):
            return .polygon(vertices: vertices.map { m($0) })
        case .angle(let a, let vertex, let c):
            return .angle(a: m(a), vertex: m(vertex), c: m(c))
        case .measurement(let measure, let refs):
            return .measurement(measure, refs: refs.map { m($0) })
        case .calculation(let expression):
            return .calculation(expression)
        case .caption(let text):
            return .caption(text)
        case .functionPlot(let expression):
            return .functionPlot(expression)
        case .transformed(let source, let spec):
            var copied = spec
            copied.reference = spec.reference.map { m($0) }
            copied.secondReference = spec.secondReference.map { m($0) }
            if let mark = spec.angleMark {
                copied.angleMark = AngleMark(a: m(mark.a), vertex: m(mark.vertex), c: m(mark.c))
            }
            if let mark = spec.ratioMark {
                copied.ratioMark = RatioMark(first: m(mark.first), second: m(mark.second))
            }
            return .transformed(source: m(source), spec: copied)
        case .locus(let driver, let target):
            return .locus(driver: m(driver), target: m(target))
        case .parameter(let value, let minimum, let maximum):
            return .parameter(value: value, minimum: minimum, maximum: maximum)
        case .construction(let construction):
            switch construction {
            case .perpendicularBisector(let a, let b):
                return .construction(.perpendicularBisector(a: m(a), b: m(b)))
            case .tangentPointToCircle(let point, let circle, let index):
                return .construction(.tangentPointToCircle(point: m(point),
                                                           circle: m(circle),
                                                           index: index))
            case .tangentCircleToCircle(let a, let b, let index):
                return .construction(.tangentCircleToCircle(a: m(a), b: m(b), index: index))
            case .radicalAxis(let a, let b):
                return .construction(.radicalAxis(a: m(a), b: m(b)))
            }
        case .vector(let vector):
            switch vector {
            case .fromPoints(let from, let to):
                return .vector(.fromPoints(from: m(from), to: m(to)))
            case .sum(let a, let b, let subtract):
                return .vector(.sum(a: m(a), b: m(b), subtract: subtract))
            }
        case .coordinateSystem(let coordinateKind, let origin, let step, let unit):
            return .coordinateSystem(kind: coordinateKind,
                                     origin: m(origin),
                                     step: step,
                                     unit: unit)
        case .graph(let feature):
            return .graph(feature)
        case .table(let driver, let measures):
            return .table(driver: m(driver), measures: measures.map { m($0) })
        }
    }

}
