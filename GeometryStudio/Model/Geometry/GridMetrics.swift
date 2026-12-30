// Adaptive grid spacing and axis-label text shared by the canvas, snapping
// and the SVG exporter. Pure Foundation: no SwiftUI or AppKit.

import Foundation

/// Grid spacing, visible line ranges and axis-label text. Everything here is
/// pure value math so the canvas, snapping, the label overlay and the SVG
/// exporter can agree on one set of lines and numbers.
enum GridMetrics {
    /// Major lines aim for this many screen points between neighbours. Minor
    /// lines are 1/5 (or 1/4, see `spacing`) of that, about 50 points.
    static let targetSpacing: Double = 250

    /// The dense orthogonal grid halves the target spacing so its minor cells
    /// stay finer than the standard orthogonal grid.
    static let denseTargetSpacing: Double = targetSpacing / 2

    /// Magnitudes at or beyond these use scientific notation. Both thresholds
    /// are deliberately one constant pair so labels never disagree with tests.
    static let scientificUpperThreshold: Double = 10_000
    static let scientificLowerThreshold: Double = 0.001

    /// The largest number of minor lines a plan will generate on one axis, a
    /// guard against a caller passing a rectangle inconsistent with its scale.
    static let maximumAxisLines = 20_000

    /// The zoom range the canvas permits, in points per world unit. Tested
    /// through `spacing` far beyond this range.
    static let minimumScale: Double = 1e-3
    static let maximumScale: Double = 1e6

    /// Pan is limited so the world origin's screen coordinate stays within this
    /// many points. That keeps `world − centre` in Double's exact range while
    /// still allowing panning a billion points away from the origin.
    static let maximumPanPoints: Double = 1e9

    /// Vertical stretches offered by the View menu when the axes are unlinked.
    static let verticalScaleChoices: [Double] = [0.5, 1, 1.5, 2]

    // MARK: - grid colour strength

    /// Opaque colour strengths after pre-blending against the canvas. Tuned so
    /// the grid reads clearly on paper and light backgrounds and the axes stay
    /// visibly heavier than every grid tier.
    static let minorGridOpacity: Double = 0.26
    static let majorGridOpacity: Double = 0.46
    static let boldMinorGridOpacity: Double = 0.34
    static let boldMajorGridOpacity: Double = 0.60
    static let axisGridOpacity: Double = 0.82
    /// Axis ticks use full-strength ink so they read clearly against the grid.
    static let axisTickOpacity: Double = 0.95
    static let coordinateGridOpacity: Double = 0.16
    static let coordinateAxisOpacity: Double = 0.55

    /// Screen dimensions of the optional arrowheads at both ends of the axes:
    /// length along the axis, half-width across it, the gap from the viewport
    /// edge and the extra room ticks leave around them, in points.
    static let axisArrowLength: Double = 9
    static let axisArrowHalfWidth: Double = 4
    static let axisArrowTipInset: Double = 1
    static let axisArrowTickClearance: Double = 2

    /// Half-lengths of the ticks across the axes, in points: minor ticks are
    /// shorter, major ticks longer. Both are generous enough to stand out from
    /// the grid at normal zoom.
    static let minorTickHalfLength: Double = 5
    static let majorTickHalfLength: Double = 8
    /// Device-pixel widths of the axis ticks, so both tiers stay clearly heavier
    /// than a one-pixel minor grid line.
    static let minorTickWidthPixels: Double = 2
    static let majorTickWidthPixels: Double = 3

    // MARK: - device pixels

    /// Snapping for axis-aligned rules. Positions and widths are in device
    /// pixels; rounding the width and placing the centre on a pixel centre (odd
    /// widths) or pixel boundary (even widths) gives full-strength coverage
    /// instead of an anti-aliased two-pixel smear.
    enum PixelAlignment {
        /// Rounds a requested line width to a whole device-pixel width.
        static func deviceWidth(_ pixels: Double) -> Double {
            guard pixels.isFinite else {
                return 1
            }
            return max(1, pixels.rounded())
        }

        /// Returns the snapped device-pixel centre for a rule of `width` pixels.
        /// Odd widths centre on `n + 0.5`; even widths centre on the boundary
        /// between two pixels so the rule covers whole pixels only.
        static func center(_ coordinate: Double, width: Double) -> Double {
            guard coordinate.isFinite else {
                return 0.5
            }
            let pixels = deviceWidth(width)
            return Int(pixels) % 2 == 1 ? floor(coordinate) + 0.5 : coordinate.rounded()
        }
    }

    /// One axis's grid step: the major line spacing, the minor spacing and how
    /// many minor cells make one major cell. All values are world units.
    struct Spacing: Equatable {
        var major: Double
        var minor: Double
        var subdivisions: Int
    }

    /// One axis's visible integer line indices. Lines are at `index * step`;
    /// indices are used instead of repeated addition so spacing never drifts.
    struct AxisPlan: Equatable {
        var spacing: Spacing
        var majorRange: Range<Int>
        var minorRange: Range<Int>

        var majorCount: Int {
            majorRange.count
        }
        var minorCount: Int {
            minorRange.count
        }
    }

    /// The visible line ranges for both axes. `x` and `y` can use different
    /// scales, which is what an unlinked (non-equalised) plot view needs.
    struct Plan: Equatable {
        var x: AxisPlan
        var y: AxisPlan
    }

    /// One tick on an axis: its world value and whether it marks a major line.
    struct AxisTick: Equatable {
        var value: Double
        var major: Bool
    }

    // MARK: - spacing

    /// Returns the major and minor step for one axis. `pointsPerWorldUnit` is
    /// the axis's zoom, and `worldUnitsPerDisplayUnit` converts displayed units
    /// (cm, inches, pixels) to world units. The returned step is in world units.
    ///
    /// The major step is the 1-2-5 value closest to `targetSpacing` in log
    /// space; a step starting with 2 is split into 4 minor cells, all others
    /// into 5. A non-finite or non-positive scale falls back to one world unit
    /// so callers never divide by zero.
    static func spacing(pointsPerWorldUnit: Double,
                        worldUnitsPerDisplayUnit: Double = 1,
                        targetSpacing: Double = GridMetrics.targetSpacing) -> Spacing {
        let unit = worldUnitsPerDisplayUnit.isFinite && worldUnitsPerDisplayUnit > 0
            ? worldUnitsPerDisplayUnit : 1
        let pointsPerDisplayUnit = pointsPerWorldUnit * unit
        guard pointsPerDisplayUnit.isFinite, pointsPerDisplayUnit > 0 else {
            let subdivisions = 5
            return Spacing(major: unit, minor: unit / Double(subdivisions),
                           subdivisions: subdivisions)
        }
        let needed = targetSpacing / pointsPerDisplayUnit
        let selected = niceStep(nearest: needed)
        return Spacing(major: selected.value * unit,
                       minor: selected.value * unit / Double(selected.subdivisions),
                       subdivisions: selected.subdivisions)
    }

    /// Returns the 1-2-5 value (1·10ⁿ, 2·10ⁿ or 5·10ⁿ) closest in log space to
    /// `target`, with 5 subdivisions for a 1/5 leading digit and 4 for a 2.
    /// Closeness keeps major lines near the requested pixel spacing instead of
    /// always rounding up to the next step.
    static func niceStep(nearest target: Double) -> (value: Double, subdivisions: Int) {
        guard target.isFinite, target > 0 else {
            return (1, 5)
        }
        // Clamp the exponent before pow so extreme inputs cannot overflow.
        let rawExponent = floor(log10(target))
        let exponent = min(300, max(-300, rawExponent))
        let decade = pow(10, exponent)
        var best: (value: Double, subdivisions: Int)?
        for multiplier in [1.0, 2.0, 5.0, 10.0] {
            let candidate = multiplier * decade
            let distance = abs(log(candidate / target))
            if let current = best,
               distance >= abs(log(current.value / target)) {
                continue
            }
            best = (candidate, multiplier == 2 ? 4 : 5)
        }
        return best ?? (10 * decade, 5)
    }

    // MARK: - visible range

    /// Builds the visible plan for a world rectangle. Each axis chooses its own
    /// spacing from its own scale, then converts the rectangle edges to integer
    /// index ranges. `maximumAxisLines` caps a pathological rectangle so the
    /// renderer can never be asked for an unbounded list.
    static func plan(rect: WorldRect,
                     scaleX: Double,
                     scaleY: Double,
                     worldUnitsPerDisplayUnit: Double = 1,
                     targetSpacing: Double = GridMetrics.targetSpacing) -> Plan {
        Plan(x: axisPlan(min: rect.minX, max: rect.maxX,
                         spacing: spacing(pointsPerWorldUnit: scaleX,
                                          worldUnitsPerDisplayUnit: worldUnitsPerDisplayUnit,
                                          targetSpacing: targetSpacing)),
             y: axisPlan(min: rect.minY, max: rect.maxY,
                         spacing: spacing(pointsPerWorldUnit: scaleY,
                                          worldUnitsPerDisplayUnit: worldUnitsPerDisplayUnit,
                                          targetSpacing: targetSpacing)))
    }

    /// Returns the integer index ranges at or just outside the given world
    /// interval for both the major and minor spacing.
    static func axisPlan(min: Double, max: Double, spacing: Spacing) -> AxisPlan {
        AxisPlan(spacing: spacing,
                 majorRange: indexRange(min: min, max: max, step: spacing.major),
                 minorRange: indexRange(min: min, max: max, step: spacing.minor))
    }

    /// Returns the ticks for one axis plan: every minor line, marked major
    /// when it coincides with a major line. The origin (index 0) is skipped
    /// because the axes and their "0" label mark it already.
    static func ticks(for axis: AxisPlan) -> [AxisTick] {
        axis.minorRange.compactMap { index in
            guard index != 0 else {
                return nil
            }
            let value = Double(index) * axis.spacing.minor
            let major = index % axis.spacing.subdivisions == 0
            return AxisTick(value: value, major: major)
        }
    }

    /// Converts a world interval to a half-open integer range, rounded out so
    /// the first and last lines sit on or just beyond the edges. Invalid input
    /// or a range wider than `maximumAxisLines` returns an empty range.
    static func indexRange(min: Double, max: Double, step: Double) -> Range<Int> {
        guard min.isFinite, max.isFinite, step.isFinite, step > 0 else {
            return 0..<0
        }
        let lower = (min / step).rounded(.down)
        let upper = (max / step).rounded(.up)
        guard lower.isFinite, upper.isFinite,
              lower >= -9e15, upper <= 9e15 else {
            return 0..<0
        }
        let first = Int(lower)
        let last = Int(upper)
        guard first <= last, last - first + 1 <= maximumAxisLines else {
            return 0..<0
        }
        return first..<(last + 1)
    }

    // MARK: - grid geometry

    /// One grid rule in world space; `major` marks the heavier tier.
    struct Line: Equatable {
        var from: Vec2
        var to: Vec2
        var major: Bool
    }

    /// One concentric ring of the polar grid, in world units.
    struct Ring: Equatable {
        var radius: Double
        var major: Bool
    }

    /// One radial spoke of the polar grid, as an angle from the positive x axis.
    struct Spoke: Equatable {
        var angle: Double
        var major: Bool
    }

    /// The polar grid around the origin. `maxRadius` is the farthest visible
    /// corner in world units, used to extend the spokes.
    struct PolarGrid: Equatable {
        var rings: [Ring]
        var spokes: [Spoke]
        var maxRadius: Double
    }

    /// Returns the four corners of a world rectangle, in the order the sloped
    /// grid families use.
    private static func corners(_ rect: WorldRect) -> [Vec2] {
        [
            Vec2(rect.minX, rect.minY),
            Vec2(rect.minX, rect.maxY),
            Vec2(rect.maxX, rect.minY),
            Vec2(rect.maxX, rect.maxY)
        ]
    }

    /// Builds the triangular grid's horizontal and ±√3 rules, split into the
    /// minor and major tiers. Horizontal rows step by the y minor spacing; the
    /// sloped families step by twice the row height.
    static func triangularLines(rect: WorldRect, plan: Plan) -> [Line] {
        let side = plan.x.spacing.minor
        let rowHeight = max(plan.y.spacing.minor, side * sqrt(3) / 2 * 0.5)
        guard side > 0, rowHeight > 0, side.isFinite, rowHeight.isFinite else {
            return []
        }
        let subdivisions = max(1, plan.x.spacing.subdivisions)
        var lines: [Line] = []
        let firstRow = Int(floor(rect.minY / rowHeight)) - 1
        let lastRow = Int(ceil(rect.maxY / rowHeight)) + 1
        guard firstRow <= lastRow else {
            return []
        }
        for row in firstRow...lastRow {
            let y = Double(row) * rowHeight
            lines.append(Line(from: Vec2(rect.minX, y), to: Vec2(rect.maxX, y),
                              major: row % subdivisions == 0))
        }
        let slope = sqrt(3.0)
        let rectCorners = corners(rect)
        let rootStep = 2 * rowHeight
        for family in [slope, -slope] {
            let offsets = rectCorners.map { $0.y - family * $0.x }
            guard let minOffset = offsets.min(), let maxOffset = offsets.max() else {
                continue
            }
            let first = Int(floor(minOffset / rootStep)) - 1
            let last = Int(ceil(maxOffset / rootStep)) + 1
            guard first <= last else {
                continue
            }
            for index in first...last {
                let offset = Double(index) * rootStep
                lines.append(Line(from: Vec2(rect.minX, family * rect.minX + offset),
                                  to: Vec2(rect.maxX, family * rect.maxX + offset),
                                  major: index % subdivisions == 0))
            }
        }
        return lines
    }

    /// Builds the isometric grid's vertical columns and ±1/√3 rules, split into
    /// the minor and major tiers. Columns step by the x minor spacing × √3/2.
    static func isometricLines(rect: WorldRect, plan: Plan) -> [Line] {
        let columnSpacing = plan.x.spacing.minor * sqrt(3) / 2
        let offsetStep = plan.y.spacing.minor
        guard columnSpacing > 0, offsetStep > 0,
              columnSpacing.isFinite, offsetStep.isFinite else {
            return []
        }
        let subdivisions = max(1, plan.x.spacing.subdivisions)
        var lines: [Line] = []
        let firstColumn = Int(floor(rect.minX / columnSpacing)) - 1
        let lastColumn = Int(ceil(rect.maxX / columnSpacing)) + 1
        guard firstColumn <= lastColumn else {
            return []
        }
        for column in firstColumn...lastColumn {
            let x = Double(column) * columnSpacing
            lines.append(Line(from: Vec2(x, rect.minY), to: Vec2(x, rect.maxY),
                              major: column % subdivisions == 0))
        }
        let slope = 1 / sqrt(3.0)
        let rectCorners = corners(rect)
        for family in [slope, -slope] {
            let offsets = rectCorners.map { $0.y - family * $0.x }
            guard let minOffset = offsets.min(), let maxOffset = offsets.max() else {
                continue
            }
            let first = Int(floor(minOffset / offsetStep)) - 1
            let last = Int(ceil(maxOffset / offsetStep)) + 1
            guard first <= last else {
                continue
            }
            for index in first...last {
                let offset = Double(index) * offsetStep
                lines.append(Line(from: Vec2(rect.minX, family * rect.minX + offset),
                                  to: Vec2(rect.maxX, family * rect.maxX + offset),
                                  major: index % subdivisions == 0))
            }
        }
        return lines
    }

    /// Builds the polar grid's rings and spokes around the world origin. Rings
    /// cover only the radii the viewport crosses, so a viewport far from the
    /// origin never enumerates empty space; spokes are 24 angles at π/12.
    static func polarGrid(rect: WorldRect, plan: Plan) -> PolarGrid? {
        let step = plan.x.spacing.minor
        guard step > 0, step.isFinite else {
            return nil
        }
        let radii = corners(rect).map(\.length)
        guard let minRadius = radii.min(), let maxRadius = radii.max(),
              maxRadius.isFinite, maxRadius > 0 else {
            return nil
        }
        let subdivisions = max(1, plan.x.spacing.subdivisions)
        let firstRing = max(0, Int(floor(minRadius / step)))
        let lastRing = max(firstRing, Int(ceil(maxRadius / step)))
        let rings = (firstRing...lastRing).map { ring in
            Ring(radius: Double(ring) * step, major: ring % subdivisions == 0)
        }
        let spokes = (0..<24).map { index in
            Spoke(angle: Double(index) * .pi / 12, major: index % 6 == 0)
        }
        return PolarGrid(rings: rings, spokes: spokes, maxRadius: maxRadius)
    }

    // MARK: - labels

    /// Formats one axis value in display units. Plain decimals are used for
    /// ordinary magnitudes; values at or beyond `scientificUpperThreshold` or
    /// below `scientificLowerThreshold` use scientific notation such as
    /// `5·10⁴` or `1.5·10⁵`, with Unicode superscripts.
    static func formatLabel(_ value: Double) -> String {
        guard value.isFinite else {
            return "0"
        }
        let magnitude = abs(value)
        if magnitude == 0 {
            return "0"
        }
        if magnitude >= scientificUpperThreshold || magnitude < scientificLowerThreshold {
            return scientific(value)
        }
        return plain(value)
    }

    /// Converts a world value to the number shown beside the axis, dividing by
    /// the display unit's world size first.
    static func formatLabel(worldValue: Double, worldUnitsPerDisplayUnit: Double) -> String {
        let unit = worldUnitsPerDisplayUnit.isFinite && worldUnitsPerDisplayUnit > 0
            ? worldUnitsPerDisplayUnit : 1
        return formatLabel(worldValue / unit)
    }

    /// Returns a plain decimal with trailing zeros removed, never `-0`.
    private static func plain(_ value: Double) -> String {
        var text = String(format: "%.10f", value)
        if text.contains(".") {
            while text.hasSuffix("0") {
                text.removeLast()
            }
            if text.hasSuffix(".") {
                text.removeLast()
            }
        }
        return text == "-0" ? "0" : text
    }

    /// Returns a mantissa and a superscript power of ten, e.g. `1.5·10⁵`.
    private static func scientific(_ value: Double) -> String {
        let negative = value < 0
        let magnitude = abs(value)
        var exponent = Int(floor(log10(magnitude)))
        var mantissa = magnitude / pow(10, Double(exponent))
        // Rounding a mantissa of 9.99… to 10 rolls into the next power.
        if abs(mantissa.rounded()) >= 10 {
            exponent += 1
            mantissa = 1
        }
        var text = String(format: "%.2f", mantissa)
        if text.contains(".") {
            while text.hasSuffix("0") {
                text.removeLast()
            }
            if text.hasSuffix(".") {
                text.removeLast()
            }
        }
        let sign = negative ? "-" : ""
        return "\(sign)\(text)·10\(superscript(exponent))"
    }

    /// Maps an integer exponent to Unicode superscript characters.
    private static func superscript(_ exponent: Int) -> String {
        let digits: [Character: Character] = [
            "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
            "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
            "-": "⁻"
        ]
        return String(String(exponent).compactMap { digits[$0] })
    }

    // MARK: - legacy text helpers

    /// Formats an axis or scale-bar label for ordinary magnitudes: whole numbers
    /// drop the decimal, everything else keeps up to two places. Values outside
    /// the scientific thresholds route through `formatLabel`.
    static func cleanNumber(_ value: Double) -> String {
        guard value.isFinite else {
            return "0"
        }
        if abs(value) >= scientificUpperThreshold || (value != 0 && abs(value) < scientificLowerThreshold) {
            return formatLabel(value)
        }
        let rounded = (value * 100).rounded() / 100
        if abs(rounded - rounded.rounded()) < 1e-9 {
            return String(Int(rounded.rounded()))
        }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text == "-0" ? "0" : text
    }
}
