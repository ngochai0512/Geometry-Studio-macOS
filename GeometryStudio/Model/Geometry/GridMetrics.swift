// Grid spacing and label density shared by the canvas and the SVG exporter.

import Foundation

/// Grid spacing shared by the canvas and the SVG exporter. The grid is
/// labelled in the chosen display unit, so step the unit candidates until one
/// cell is at least 50 screen points wide.
enum GridMetrics {
    private static let candidates: [Double] = [0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50, 100]

    /// Returns one grid cell in world units: the first candidate from 0.1 to 100
    /// display units whose screen width reaches `minimumSpacing`, else the largest.
    /// `perUnit` is floored at 1e-6 so the step never collapses to zero.
    static func step(scale: Double, perUnit: Double, minimumSpacing: Double = 50) -> Double {
        let unit = max(perUnit, 1e-6)
        for candidate in candidates where candidate * unit * scale >= minimumSpacing {
            return candidate * unit
        }
        return (candidates.last ?? 1) * unit
    }

    /// Returns how many tick marks each label covers: every fifth tick once a
    /// cell is under 55 screen points wide, otherwise every tick.
    static func labelEvery(step: Double, scale: Double) -> Int {
        step * scale < 55 ? 5 : 1
    }

    /// Formats an axis or scale-bar label: whole numbers within 1e-9 drop the
    /// decimal, everything else keeps one place.
    static func cleanNumber(_ value: Double) -> String {
        if abs(value - value.rounded()) < 1e-9 {
            return String(Int(value.rounded()))
        }
        return String(format: "%.1f", value)
    }
}
