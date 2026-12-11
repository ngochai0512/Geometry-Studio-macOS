// Constructed straight objects: perpendicular bisector, tangents and radical axis.

import Foundation

/// The constructed straight objects that are not a single segment between two
/// selected points: perpendicular bisectors, tangents and radical axes.
enum ConstructionKind: Codable, Hashable {
    case perpendicularBisector(a: UUID, b: UUID)
    case tangentPointToCircle(point: UUID, circle: UUID, index: Int)
    case tangentCircleToCircle(a: UUID, b: UUID, index: Int)
    case radicalAxis(a: UUID, b: UUID)
}

extension ConstructionKind {
    /// Every object id this construction reads.
    var referencedIDs: [UUID] {
        switch self {
        case .perpendicularBisector(let a, let b),
             .radicalAxis(let a, let b):
            return [a, b]
        case .tangentPointToCircle(let point, let circle, _):
            return [point, circle]
        case .tangentCircleToCircle(let a, let b, _):
            return [a, b]
        }
    }
}
