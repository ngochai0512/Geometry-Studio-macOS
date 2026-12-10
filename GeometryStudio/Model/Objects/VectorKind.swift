// Vector definitions: from two points, or a sum or difference of vectors.

import Foundation

enum VectorKind: Codable, Hashable {
    case fromPoints(from: UUID, to: UUID)
    case sum(a: UUID, b: UUID, subtract: Bool)
}

extension VectorKind {
    /// Every object id this vector reads.
    var referencedIDs: [UUID] {
        switch self {
        case .fromPoints(let from, let to):
            return [from, to]
        case .sum(let a, let b, _):
            return [a, b]
        }
    }
}
