// Vec2 and WorldRect, the 2D value types used across the app.

import Foundation
import CoreGraphics

// MARK: - Small vector type

struct Vec2: Codable, Hashable {
    var x: Double
    var y: Double

    /// Creates a vector from `x` and `y`, both defaulting to 0.
    init(_ x: Double = 0, _ y: Double = 0) {
        self.x = x
        self.y = y
    }

    static let zero = Vec2(0, 0)

    var cg: CGPoint {
        CGPoint(x: x, y: y)
    }
    var length: Double {
        (x * x + y * y).squareRoot()
    }
    var angle: Double {
        atan2(y, x)
    }

    /// Returns the straight-line distance to `other`.
    func distance(to other: Vec2) -> Double {
        (self - other).length
    }
    /// Returns the dot product with `other`: zero when perpendicular, negative
    /// beyond a quarter turn.
    func dot(_ other: Vec2) -> Double {
        x * other.x + y * other.y
    }
    /// Returns the 2D cross product; its sign gives the turn from this vector to
    /// `other`.
    func cross(_ other: Vec2) -> Double {
        x * other.y - y * other.x
    }
    /// Returns a unit vector in the same direction, or zero below the 1e-12
    /// degeneracy guard.
    func normalized() -> Vec2 {
        let l = length
        return l < 1e-12 ? Vec2(0, 0) : Vec2(x / l, y / l)
    }
    /// Returns the vector turned a quarter turn anticlockwise.
    func perpendicular() -> Vec2 {
        Vec2(-y, x)
    }
    /// Returns the vector turned anticlockwise by `radians`.
    func rotated(by radians: Double) -> Vec2 {
        let c = cos(radians)
        let s = sin(radians)
        return Vec2(x * c - y * s, x * s + y * c)
    }
    /// Returns the vector multiplied by `k`.
    func scaled(_ k: Double) -> Vec2 {
        Vec2(x * k, y * k)
    }
    /// Returns the point `t` of the way to `other`; `t` outside 0–1 extrapolates.
    func lerp(to other: Vec2, _ t: Double) -> Vec2 {
        Vec2(x + (other.x - x) * t, y + (other.y - y) * t)
    }

    /// Returns the sum of two vectors.
    static func + (l: Vec2, r: Vec2) -> Vec2 {
        Vec2(l.x + r.x, l.y + r.y)
    }
    /// Returns `l` minus `r`, coordinate by coordinate.
    static func - (l: Vec2, r: Vec2) -> Vec2 {
        Vec2(l.x - r.x, l.y - r.y)
    }
    /// Returns `l` scaled by `r`.
    static func * (l: Vec2, r: Double) -> Vec2 {
        Vec2(l.x * r, l.y * r)
    }
    /// Returns `l` divided by `r`, coordinate by coordinate.
    static func / (l: Vec2, r: Double) -> Vec2 {
        Vec2(l.x / r, l.y / r)
    }
    /// Returns the vector pointing the opposite way.
    static prefix func - (v: Vec2) -> Vec2 {
        Vec2(-v.x, -v.y)
    }
}

struct WorldRect: Equatable {
    var minX: Double
    var minY: Double
    var maxX: Double
    var maxY: Double

    var width: Double {
        maxX - minX
    }
    var height: Double {
        maxY - minY
    }
    var center: Vec2 {
        Vec2((minX + maxX) / 2, (minY + maxY) / 2)
    }
    /// True when `p` lies inside the rectangle, edges included.
    func contains(_ p: Vec2) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }
    /// Shrinks the rectangle by `d` on every side; a negative `d` grows it.
    func inset(_ d: Double) -> WorldRect {
        WorldRect(minX: minX + d, minY: minY + d, maxX: maxX - d, maxY: maxY - d)
    }

    /// The smallest rectangle containing every point, or nil for an empty list.
    static func enclosing(_ points: [Vec2]) -> WorldRect? {
        guard let first = points.first else {
            return nil
        }
        var rect = WorldRect(minX: first.x, minY: first.y, maxX: first.x, maxY: first.y)
        for p in points.dropFirst() {
            rect.minX = min(rect.minX, p.x)
            rect.minY = min(rect.minY, p.y)
            rect.maxX = max(rect.maxX, p.x)
            rect.maxY = max(rect.maxY, p.y)
        }
        return rect
    }

    /// The smallest rectangle containing both rectangles.
    func union(_ other: WorldRect) -> WorldRect {
        WorldRect(minX: min(minX, other.minX),
                  minY: min(minY, other.minY),
                  maxX: max(maxX, other.maxX),
                  maxY: max(maxY, other.maxY))
    }
}
