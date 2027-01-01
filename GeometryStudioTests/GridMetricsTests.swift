// Tests for adaptive grid spacing, visible ranges and axis-label text.

import Foundation
import Testing
@testable import GeometryStudio

@Suite("Grid metrics")
struct GridMetricsTests {
    /// Verifies that the chosen major step is a 1-2-5 value whose screen width
    /// lands in the 250–500 point window at ordinary and extreme zooms.
    @Test("1-2-5 spacing stays near the target at every zoom")
    func spacingAtExtremeZooms() {
        for scale in [1e-300, 1e-12, 1e-9, 1e-3, 1.0, 28.35, 1e3, 1e9] {
            let spacing = GridMetrics.spacing(pointsPerWorldUnit: scale)
            let majorPixels = spacing.major * scale
            #expect(majorPixels >= GridMetrics.targetSpacing / 1.6)
            #expect(majorPixels <= GridMetrics.targetSpacing * 1.6)
            #expect(spacing.minor * Double(spacing.subdivisions) == spacing.major)
            #expect(spacing.subdivisions == 4 || spacing.subdivisions == 5)
            // The leading digit must be 1, 2 or 5.
            let exponent = floor(log10(spacing.major))
            let leading = spacing.major / pow(10, exponent)
            #expect(abs(leading - 1) < 1e-9
                    || abs(leading - 2) < 1e-9
                    || abs(leading - 5) < 1e-9)
        }
    }

    /// Verifies that a leading 2 splits into four minor cells and a leading 1
    /// or 5 splits into five.
    @Test("minor subdivisions follow the leading digit")
    func subdivisions() {
        let two = GridMetrics.spacing(pointsPerWorldUnit: 125) // 2 world units
        #expect(abs(two.major - 2) < 1e-9)
        #expect(two.subdivisions == 4)
        #expect(abs(two.minor - 0.5) < 1e-9)

        let one = GridMetrics.spacing(pointsPerWorldUnit: 300) // 1 world unit
        #expect(abs(one.major - 1) < 1e-9)
        #expect(one.subdivisions == 5)

        let five = GridMetrics.spacing(pointsPerWorldUnit: 60) // 5 world units
        #expect(abs(five.major - 5) < 1e-9)
        #expect(five.subdivisions == 5)
    }

    /// Verifies the tick plan marks every minor line, flags major lines, and
    /// leaves the origin to the axes and their zero label.
    @Test("axis ticks mark minor lines and flag major ones")
    func axisTicks() {
        let spacing = GridMetrics.Spacing(major: 5, minor: 1, subdivisions: 5)
        let axis = GridMetrics.AxisPlan(spacing: spacing, majorRange: -1..<2,
                                        minorRange: -5..<6)
        let ticks = GridMetrics.ticks(for: axis)
        #expect(ticks.count == 10)
        #expect(!ticks.contains { $0.value == 0 })
        #expect(ticks.filter(\.major).map(\.value) == [-5, 5])
        #expect(ticks.map(\.value) == [-5, -4, -3, -2, -1, 1, 2, 3, 4, 5])
    }

    /// Verifies the dense orthogonal grid uses a finer spacing target and
    /// therefore draws smaller cells than the standard orthogonal grid.
    @Test("orthogonal dense uses finer spacing than orthogonal")
    func denseOrthogonal() {
        let standard = CanvasSettings()
        var dense = CanvasSettings()
        dense.gridType = .orthogonalDense
        #expect(standard.gridTargetSpacing == GridMetrics.targetSpacing)
        #expect(dense.gridTargetSpacing == GridMetrics.denseTargetSpacing)
        #expect(dense.gridTargetSpacing < standard.gridTargetSpacing)

        let rect = WorldRect(minX: -10, minY: -10, maxX: 10, maxY: 10)
        let scale = SketchMetrics.pixelsPerCentimetre
        let standardPlan = GridMetrics.plan(rect: rect, scaleX: scale, scaleY: scale,
                                            targetSpacing: standard.gridTargetSpacing)
        let densePlan = GridMetrics.plan(rect: rect, scaleX: scale, scaleY: scale,
                                         targetSpacing: dense.gridTargetSpacing)
        #expect(densePlan.x.spacing.major < standardPlan.x.spacing.major)
        #expect(densePlan.x.spacing.minor < standardPlan.x.spacing.minor)
        #expect(densePlan.y.spacing.minor < standardPlan.y.spacing.minor)
    }

    /// Verifies that display units scale the world step without changing the
    /// 250–500 point window, so inches and centimetres both stay readable.
    @Test("display units keep the same pixel window")
    func displayUnits() {
        let centimetres = GridMetrics.spacing(pointsPerWorldUnit: 28.35,
                                              worldUnitsPerDisplayUnit: 1)
        let inches = GridMetrics.spacing(pointsPerWorldUnit: 28.35,
                                         worldUnitsPerDisplayUnit: 2.54)
        let centimetrePixels = centimetres.major * 28.35
        let inchPixels = inches.major * 28.35
        #expect(centimetrePixels >= GridMetrics.targetSpacing / 1.6)
        #expect(inchPixels >= GridMetrics.targetSpacing / 1.6)
        #expect(centimetrePixels <= GridMetrics.targetSpacing * 1.6)
        #expect(inchPixels <= GridMetrics.targetSpacing * 1.6)
    }

    /// Verifies that each axis computes its own visible index ranges when the
    /// scales differ, and that the ranges stay small at extreme zoom.
    @Test("independent axes pick independent visible ranges")
    func independentAxes() {
        // A 1000-point-wide canvas: 1000 world units on x, 1e-6 on y.
        let rect = WorldRect(minX: -500, minY: -5e-7, maxX: 500, maxY: 5e-7)
        let plan = GridMetrics.plan(rect: rect, scaleX: 1, scaleY: 1e9)
        #expect(plan.x.spacing.major > plan.y.spacing.major)
        #expect(plan.x.majorCount <= 12)
        #expect(plan.y.majorCount <= 12)
        #expect(plan.x.minorCount <= 40)
        #expect(plan.y.minorCount <= 40)
    }

    /// Verifies the visible range at a far-out and far-in zoom remains bounded
    /// and contains the lines that cross the viewport.
    @Test("visible ranges stay bounded at 1e-9 and 1e9")
    func boundedExtremeRanges() {
        let farOut = GridMetrics.plan(rect: WorldRect(minX: -5e11, minY: -5e11,
                                                      maxX: 5e11, maxY: 5e11),
                                      scaleX: 1e-9, scaleY: 1e-9)
        #expect(farOut.x.majorCount <= 12)
        #expect(farOut.y.majorCount <= 12)
        #expect(farOut.x.minorCount <= 40)

        let extremeOut = GridMetrics.plan(rect: WorldRect(minX: -5e302, minY: -5e302,
                                                          maxX: 5e302, maxY: 5e302),
                                          scaleX: 1e-300, scaleY: 1e-300)
        #expect(extremeOut.x.majorCount <= 12)
        #expect(extremeOut.y.majorCount <= 12)
        #expect(extremeOut.x.minorCount <= 40)

        let farIn = GridMetrics.plan(rect: WorldRect(minX: -5e-7, minY: -5e-7,
                                                     maxX: 5e-7, maxY: 5e-7),
                                     scaleX: 1e9, scaleY: 1e9)
        #expect(farIn.x.majorCount <= 12)
        #expect(farIn.y.majorCount <= 12)
        #expect(farIn.x.minorCount <= 40)
    }

    /// Verifies that a line range stays usable when the viewport is far from
    /// the origin, where the absolute index is large but the visible count is
    /// small.
    @Test("far pan keeps a small visible range")
    func farPanRange() {
        let range = GridMetrics.indexRange(min: 499.9995, max: 500.0005, step: 0.0005)
        #expect(range.count <= 4)
        #expect(range.lowerBound > 100_000)
    }

    /// Verifies that axis-aligned rules snap to whole device pixels: odd widths
    /// centre on a pixel centre and even widths on a pixel boundary.
    @Test("device-pixel snapping gives whole-pixel coverage")
    func pixelSnapping() {
        #expect(GridMetrics.PixelAlignment.deviceWidth(1.4) == 1)
        #expect(GridMetrics.PixelAlignment.deviceWidth(1.6) == 2)
        #expect(GridMetrics.PixelAlignment.deviceWidth(0.2) == 1)

        #expect(GridMetrics.PixelAlignment.center(100.2, width: 1) == 100.5)
        #expect(GridMetrics.PixelAlignment.center(100.8, width: 1) == 100.5)
        #expect(GridMetrics.PixelAlignment.center(101.2, width: 1) == 101.5)
        #expect(GridMetrics.PixelAlignment.center(100.2, width: 2) == 100)
        #expect(GridMetrics.PixelAlignment.center(100.6, width: 2) == 101)
        #expect(GridMetrics.PixelAlignment.center(100.5, width: 3) == 100.5)
    }

    /// Verifies plain decimals for ordinary values and Unicode scientific
    /// notation for large, small and negative values.
    @Test("label formatting covers plain, large, small and negative values")
    func labels() {
        #expect(GridMetrics.formatLabel(0) == "0")
        #expect(GridMetrics.formatLabel(1.5) == "1.5")
        #expect(GridMetrics.formatLabel(-2.25) == "-2.25")
        #expect(GridMetrics.formatLabel(9_999) == "9999")
        #expect(GridMetrics.formatLabel(50_000) == "5·10⁴")
        #expect(GridMetrics.formatLabel(150_000) == "1.5·10⁵")
        #expect(GridMetrics.formatLabel(1_000_000_000) == "1·10⁹")
        #expect(GridMetrics.formatLabel(-1_000_000_000) == "-1·10⁹")
        #expect(GridMetrics.formatLabel(0.001) == "0.001")
        #expect(GridMetrics.formatLabel(0.000_05) == "5·10⁻⁵")
        #expect(GridMetrics.formatLabel(-0.000_05) == "-5·10⁻⁵")
        #expect(GridMetrics.formatLabel(1e-9) == "1·10⁻⁹")
    }

    /// Verifies that label text divides world values by the display unit before
    /// formatting, so an inch grid reads 100 where the world is 254 cm.
    @Test("labels convert world values to display units")
    func labelUnits() {
        #expect(GridMetrics.formatLabel(worldValue: 254,
                                        worldUnitsPerDisplayUnit: 2.54) == "100")
        #expect(GridMetrics.formatLabel(worldValue: -50_800,
                                        worldUnitsPerDisplayUnit: 2.54) == "-2·10⁴")
    }

    /// Verifies each toolbar zoom preset applies the percentage its label
    /// promises, relative to actual-size zoom, so a preset can never show a
    /// different zoom from the one it sets.
    @Test("zoom presets apply their labelled percentage")
    func zoomPresets() {
        #expect(SketchMetrics.zoomPresetFactors == [0.5, 0.75, 1, 1.5, 2])
        for factor in SketchMetrics.zoomPresetFactors {
            let shown = SketchMetrics.zoomScale(forFactor: factor)
                / SketchMetrics.pixelsPerCentimetre * 100
            #expect(abs(shown - factor * 100) < 1e-9)
        }
        #expect(SketchMetrics.zoomScale(forFactor: 1) == SketchMetrics.pixelsPerCentimetre)
    }
}
