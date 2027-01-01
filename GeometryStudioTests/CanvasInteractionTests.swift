// Integration tests that draw with the tools and render the real canvas.

import AppKit
import SwiftUI
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Canvas interactions")
struct CanvasInteractionTests {
    /// Draws an angle with the angle tool and checks the stored point order,
    /// the cleaned-up angle name and the inspector-facing definition.
    @Test("the angle tool stores first point, vertex, second point in order")
    func angleToolOrderAndName() throws {
        let model = SketchModel()
        model.settings.scale = 28.35
        model.settings.center = .zero
        model.settings.autoNamePoints = true
        model.canvasSize = CGSize(width: 320, height: 240)
        model.tool = .angle

        model.clickCanvas(at: Vec2(-3, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 2), tolerance: 0.2, additive: false)

        let object = try #require(model.objects.first { object in
            if case .angle = object.kind {
                return true
            }
            return false
        })
        guard case .angle(let a, let vertex, let c) = object.kind else {
            Issue.record("expected an angle")
            return
        }
        let pa = try #require(model.evaluated(a).point)
        let pv = try #require(model.evaluated(vertex).point)
        let pc = try #require(model.evaluated(c).point)
        #expect(pa.distance(to: Vec2(-3, 0)) < 1e-9)
        #expect(pv.distance(to: Vec2(0, 0)) < 1e-9)
        #expect(pc.distance(to: Vec2(0, 2)) < 1e-9)

        #expect(object.label == "ABC")
        #expect(model.shortName(for: object) == "ABC")
        #expect(model.displayName(for: object) == "Angle ABC")
        #expect(model.definition(for: object) == "Angle")
        #expect(model.headerDefinition(for: object) == "Angle")
        #expect(!InspectorView(model: model).isMeasurement(object))

        let result = model.evaluated(object.id)
        let points = try #require(result.anglePoints)
        #expect(points.0.distance(to: pa) < 1e-9)
        #expect(points.1.distance(to: pv) < 1e-9)
        #expect(points.2.distance(to: pc) < 1e-9)
        #expect(result.text?.contains("m∠") == false)
    }

    /// Verifies that legacy "m∠" angle labels are cleaned up wherever the app
    /// shows or edits them.
    @Test("legacy angle labels lose the measurement prefix")
    func legacyAngleLabel() throws {
        let model = SketchModel()
        model.settings.scale = 28.35
        model.tool = .angle
        model.clickCanvas(at: Vec2(-2, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 2), tolerance: 0.2, additive: false)
        let index = try #require(model.objects.firstIndex { object in
            if case .angle = object.kind {
                return true
            }
            return false
        })
        model.objects[index].label = "m∠ABC"
        let object = model.objects[index]
        #expect(model.shortName(for: object) == "ABC")
        #expect(model.displayName(for: object) == "Angle ABC")
        #expect(model.angleLabelText("m∠ABC") == "ABC")
        #expect(model.angleLabelText("ABC") == "ABC")
    }

    /// Verifies that an angle's drag target covers its full value card rather
    /// than only the short "ABC" name.
    @Test("the angle card is draggable across its value text")
    func angleCardDragTarget() throws {
        let model = SketchModel()
        model.settings.scale = 28.35
        model.settings.center = .zero
        model.canvasSize = CGSize(width: 320, height: 240)
        model.tool = .angle
        model.clickCanvas(at: Vec2(-2, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 2), tolerance: 0.2, additive: false)
        let angle = try #require(model.objects.first { object in
            if case .angle = object.kind {
                return true
            }
            return false
        })
        let bounds = try #require(model.labelBounds(for: angle))
        let anchor = try #require(model.evaluated(angle.id).anchor)
        let nameBounds = model.textBounds(text: angle.label, anchor: anchor)
        #expect(bounds.width > nameBounds.width)
        let farSide = Vec2(bounds.maxX - 0.05, bounds.center.y)
        #expect(model.hitTestLabel(farSide, tolerance: 0) == angle.id)
    }

    /// Verifies the Center Origin action resets pan while leaving zoom alone.
    @Test("center origin returns the view to the world origin")
    func centerOrigin() {
        let model = SketchModel()
        model.setZoom(100)
        model.settings.center = Vec2(42, -17)
        model.centerOrigin()
        #expect(model.settings.center == .zero)
        #expect(model.settings.scale == 100)
    }

    /// Verifies panning and zooming change only the live viewport: the document
    /// stays untouched while moving, so document observers and the file document
    /// never see a pan tick, and committing writes the viewport into the
    /// document's settings once.
    @Test("panning updates the viewport without publishing a document change")
    func viewportIsSeparateFromDocument() {
        let model = SketchModel()
        model.setZoom(40)
        model.commitViewportToDocument()
        let before = model.document

        model.pan(dx: 30, dy: -20)
        #expect(model.viewport.center != before.settings.center)
        #expect(model.settings.center == model.viewport.center)
        #expect(model.document == before)
        #expect(model.documentWithViewport.settings.center == model.viewport.center)

        model.commitViewportToDocument()
        #expect(model.document.settings.center == model.viewport.center)
        #expect(model.document.settings.scale == 40)
    }

    /// Verifies adopting a document (revert or external change) takes its saved
    /// centre and zoom as the live viewport.
    @Test("adopting a document adopts its saved viewport")
    func adoptAdoptsViewport() {
        let model = SketchModel()
        var document = SketchDocument()
        document.settings.center = Vec2(12, -8)
        document.settings.scale = 55
        model.adopt(document)
        #expect(model.viewport.center == Vec2(12, -8))
        #expect(model.viewport.scale == 55)
        #expect(model.settings.center == Vec2(12, -8))
    }

    /// Verifies changing a non-viewport setting still reaches the document
    /// straight away, while changing the centre or zoom stays view-only.
    @Test("settings writes split viewport fields from document fields")
    func settingsSplitViewportWrites() {
        let model = SketchModel()
        let before = model.document
        model.settings.scale = 60
        #expect(model.document == before)
        #expect(model.viewport.scale == 60)

        model.settings.showLabels = false
        #expect(model.document.settings.showLabels == false)
        #expect(model.document.settings.scale == before.settings.scale)
        #expect(model.viewport.scale == 60)
    }

    /// Verifies panning leaves the zoom revision alone (the toolbar zoom control
    /// ignores pan ticks), while changing the zoom bumps it.
    @Test("panning keeps the zoom revision; zooming bumps it")
    func zoomRevisionOnlyForZoom() {
        let model = SketchModel()
        let zoomBefore = model.zoomRevision
        model.pan(dx: 20, dy: 0)
        #expect(model.zoomRevision == zoomBefore)
        model.setZoom(60)
        #expect(model.zoomRevision == zoomBefore + 1)
    }

    /// Verifies zooming out keeps lowering the live scale well past the old
    /// 1e-3 floor and that the grid still computes a finite visible plan.
    @Test("zooming out recomputes the grid without a practical lower floor")
    func zoomOutHasNoPracticalFloor() {
        let model = SketchModel()
        model.setZoom(1e-12)
        #expect(abs(model.viewport.scale - 1e-12) < 1e-24)
        let rect = model.visibleRect(size: model.canvasSize)
        #expect(rect.minX.isFinite && rect.maxX.isFinite)
        #expect(rect.maxX > 1e14)
        let plan = GridMetrics.plan(rect: rect,
                                    scaleX: model.scaleX, scaleY: model.scaleY)
        #expect(plan.x.majorCount > 0)
        #expect(plan.y.majorCount > 0)
        #expect(plan.x.minorCount <= 40)

        model.setZoom(1e-200)
        #expect(model.viewport.scale == 1e-200)
        let far = model.visibleRect(size: model.canvasSize)
        #expect(far.minX.isFinite && far.maxX.isFinite)
        #expect(far.maxX > 1e200)
    }

    /// Renders the actual canvas after drawing an angle and checks that both
    /// legs are visible at their midpoints. This exercises the tool, the
    /// evaluator and the SwiftUI drawing path together.
    @MainActor
    @Test("the rendered angle draws both legs in order")
    func renderedAngleLegs() throws {
        let model = SketchModel()
        model.settings.scale = 28.35
        model.settings.center = .zero
        model.settings.grid = false
        model.settings.axes = false
        model.settings.showLabels = false
        model.settings.theme = .light
        model.canvasSize = CGSize(width: 320, height: 240)
        model.tool = .angle
        model.clickCanvas(at: Vec2(-3, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 0), tolerance: 0.2, additive: false)
        model.clickCanvas(at: Vec2(0, 2), tolerance: 0.2, additive: false)

        let view = SketchCanvas(model: model, onTextAt: { _ in }, tracksPointer: false)
            .frame(width: 320, height: 240)
            .environment(\.displayScale, 2)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: 320, height: 240)
        let image = try #require(renderer.cgImage)
        let pixels = try PixelBuffer(image)
        let background = pixels.color(x: 8, y: 8)
        // The horizontal leg A–B has its midpoint at world (-1.5, 0).
        let horizontal = model.screenPoint(Vec2(-1.5, 0), size: model.canvasSize)
        #expect(pixels.hasInk(nearX: Int(horizontal.x * 2),
                              y: Int(horizontal.y * 2),
                              background: background))
        // The vertical leg B–C has its midpoint at world (0, 1). Sample both
        // row orientations because CGImage storage can be bottom-up.
        let vertical = model.screenPoint(Vec2(0, 1), size: model.canvasSize)
        let x = Int(vertical.x * 2)
        let yTop = Int(vertical.y * 2)
        let yBottom = pixels.height - yTop
        #expect(pixels.hasInk(nearX: x, y: yTop, background: background)
                || pixels.hasInk(nearX: x, y: yBottom, background: background))
    }
}

/// A decoded RGBA bitmap with small neighbourhood queries used by the render
/// test. The image is drawn into an sRGB context so channel values compare
/// directly with the canvas colours.
private struct PixelBuffer {
    let width: Int
    let height: Int
    let data: [UInt8]

    init(_ image: CGImage) throws {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &bytes, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        data = bytes
    }

    func color(x: Int, y: Int) -> (Int, Int, Int) {
        let px = min(max(x, 0), width - 1)
        let py = min(max(y, 0), height - 1)
        let i = (py * width + px) * 4
        return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]))
    }

    /// True when a small square around the point contains a pixel differing
    /// from the background by more than a visible threshold.
    func hasInk(nearX x: Int, y: Int, background: (Int, Int, Int)) -> Bool {
        for dy in -4...4 {
            for dx in -4...4 {
                let c = color(x: x + dx, y: y + dy)
                let difference = max(abs(c.0 - background.0),
                                     abs(c.1 - background.1),
                                     abs(c.2 - background.2))
                if difference > 12 {
                    return true
                }
            }
        }
        return false
    }
}
