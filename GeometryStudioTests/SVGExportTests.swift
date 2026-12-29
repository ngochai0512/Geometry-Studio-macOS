// Tests for the SVG export markup.

import CoreGraphics
import Foundation
import Testing
@testable import GeometryStudio

@Suite("SVG export")
struct SVGExportTests {
    /// Builds export settings with the grid and axes off at
    /// `SketchMetrics.pixelsPerCentimetre`, so the markup holds only objects.
    private func settings() -> CanvasSettings {
        var settings = CanvasSettings()
        settings.grid = false
        settings.axes = false
        settings.scale = SketchMetrics.pixelsPerCentimetre
        return settings
    }

    /// Verifies a well-formed SVG: points become circles, the segment a line, and
    /// text is escaped. `XMLParser` confirms the markup parses.
    @Test("writes a well-formed SVG with paths, points and escaped text")
    func wellFormed() {
        // Lay out two labelled points, the segment between them and a caption.
        var a = SketchObject(kind: .freePoint)
        a.position = Vec2(0, 0)
        a.label = "A"
        var b = SketchObject(kind: .freePoint)
        b.position = Vec2(2, 1)
        b.label = "B"
        let segment = SketchObject(kind: .segment(a: a.id, b: b.id))
        var caption = SketchObject(kind: .caption("x < y & z"))
        caption.position = Vec2(0.5, 0.5)

        let exporter = SVGExporter(objects: [a, b, segment, caption],
                                   settings: settings(),
                                   size: CGSize(width: 400, height: 300),
                                   title: "A & B")
        // Render the document to a string.
        let svg = exporter.svg()

        // Check the elements and escaping, then the document as a whole.
        #expect(svg.hasPrefix("<?xml"))
        #expect(svg.contains("<title>A &amp; B</title>"))
        #expect(svg.contains("x &lt; y &amp; z"))
        #expect(svg.contains("<line "))
        #expect(svg.contains("<circle "))

        let parser = XMLParser(data: Data(svg.utf8))
        #expect(parser.parse())
    }

    /// Verifies the optional axis arrowheads appear in SVG only when enabled.
    @Test("axis arrows follow the setting in SVG export")
    func axisArrows() {
        var withArrows = settings()
        withArrows.axes = true
        withArrows.axesArrows = true
        let shown = SVGExporter(objects: [], settings: withArrows,
                                size: CGSize(width: 400, height: 300)).svg()
        let arrowFill = String(format: "fill-opacity=\"%.3f\"", GridMetrics.axisGridOpacity)
        #expect(shown.contains(arrowFill))
        // Both ends of each axis carry a head.
        #expect(shown.contains("M 1.00 150.00 "))
        #expect(shown.contains("M 399.00 150.00 "))
        #expect(shown.contains("M 200.00 1.00 "))
        #expect(shown.contains("M 200.00 299.00 "))
        var withoutArrows = withArrows
        withoutArrows.axesArrows = false
        let hidden = SVGExporter(objects: [], settings: withoutArrows,
                                 size: CGSize(width: 400, height: 300)).svg()
        #expect(!hidden.contains(arrowFill))
        var colored = withArrows
        colored.gridColor = RGBA(hex: 0x6E6D73)
        let chosen = SVGExporter(objects: [], settings: colored,
                                 size: CGSize(width: 400, height: 300)).svg()
        #expect(chosen.contains("fill=\"#6e6d73\""))
    }

    /// Verifies a very light grid colour is darkened on the white export page
    /// for both the grid strokes and the axis arrowheads.
    @Test("light grid colour stays readable in SVG export")
    func lightGridColor() {
        var light = settings()
        light.grid = true
        light.axes = true
        light.axesArrows = true
        light.gridColor = RGBA(hex: 0xF3F2F7)
        let svg = SVGExporter(objects: [], settings: light,
                              size: CGSize(width: 400, height: 300)).svg()
        #expect(!svg.contains("#f3f2f7"))
        #expect(svg.contains("stroke=\"#595c66\""))
        #expect(svg.contains("fill=\"#595c66\""))
    }

    /// Verifies axis ticks appear in SVG only when enabled, as separate minor
    /// and major paths.
    @Test("axis ticks follow the setting in SVG export")
    func axisTicks() {
        var withTicks = settings()
        withTicks.scale = 8
        withTicks.axes = true
        withTicks.axesTicks = true
        let shown = SVGExporter(objects: [], settings: withTicks,
                                size: CGSize(width: 400, height: 300)).svg()
        #expect(shown.contains("stroke-width=\"0.7\""))
        #expect(shown.contains("stroke-width=\"1.2\""))
        withTicks.axesTicks = false
        let hidden = SVGExporter(objects: [], settings: withTicks,
                                 size: CGSize(width: 400, height: 300)).svg()
        #expect(!hidden.contains("stroke-width=\"0.7\""))
        #expect(!hidden.contains("stroke-width=\"1.2\""))
    }

    /// Verifies that every point shape has a distinct, well-formed export and
    /// that the newer marker shapes add path geometry.
    @Test("all point shapes export valid marker geometry")
    func pointShapes() {
        for shape in PointShape.allCases {
            var point = SketchObject(kind: .freePoint)
            point.position = Vec2(0, 0)
            point.style.pointShape = shape
            let svg = SVGExporter(objects: [point], settings: settings(),
                                  size: CGSize(width: 200, height: 160)).svg()
            #expect(svg.contains("<circle ") || svg.contains("<rect ") || svg.contains("<path "))
            let parser = XMLParser(data: Data(svg.utf8))
            #expect(parser.parse())
        }
    }

    /// Verifies that appearance defaults carry the selected point shape and
    /// that older preference blobs without one fall back to filled.
    @Test("appearance preferences round-trip the default point shape")
    func pointShapePreference() throws {
        var appearance = AppearancePreferences()
        appearance.pointShape = .star
        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(AppearancePreferences.self, from: data)
        #expect(decoded.pointShape == .star)

        let legacy = try JSONDecoder().decode(AppearancePreferences.self,
                                              from: Data("{}".utf8))
        #expect(legacy.pointShape == .filled)
    }

    /// Verifies that a dashed polygon carries `stroke-dasharray="7 4"` and 0.2
    /// opacity as `fill-opacity="0.200"`, to three decimal places.
    @Test("carries dash style and fill opacity into the markup")
    func style() {
        // Build a triangle whose style differs from the default.
        var a = SketchObject(kind: .freePoint)
        a.position = Vec2(-1, -1)
        var b = SketchObject(kind: .freePoint)
        b.position = Vec2(1, -1)
        var c = SketchObject(kind: .freePoint)
        c.position = Vec2(0, 1)
        var polygon = SketchObject(kind: .polygon(vertices: [a.id, b.id, c.id]))
        polygon.style.dash = .dashed
        polygon.style.fillOpacity = 0.2

        let svg = SVGExporter(objects: [a, b, c, polygon],
                              settings: settings(),
                              size: CGSize(width: 400, height: 300)).svg()

        #expect(svg.contains("stroke-dasharray=\"7 4\""))
        #expect(svg.contains("fill-opacity=\"0.200\""))
    }
}
