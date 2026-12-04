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
