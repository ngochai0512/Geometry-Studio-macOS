// Metal geometry layer: shared pipeline, vertex build and draw.

import AppKit
import MetalKit
import SwiftUI

/// An `MTKView` that asks for a redraw when the window moves to a display with
/// another backing scale, so geometry strokes stay at the new pixel density.
final class GeometryMTKView: MTKView {
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layer?.contentsScale = window?.backingScaleFactor ?? 1
        setNeedsDisplay(bounds)
    }
}

/// A Metal-backed geometry layer. Grid, labels, points and interaction chrome
/// stay in the SwiftUI canvases above and below this view; fills, paths and
/// traces are drawn here with one triangle pipeline.
struct MetalCanvas: NSViewRepresentable {
    let model: SketchModel
    let palette: CanvasPalette
    var onFirstFrame: () -> Void = {}

    static let isSupported: Bool = {
        // A device alone is not enough: the runtime shader/pipeline must also
        // build, or the layer stays empty while SwiftUI still draws the points.
        guard let device = MTLCreateSystemDefaultDevice() else {
            return false
        }
        return MetalSceneRenderer(device: device, pixelFormat: .bgra8Unorm) != nil
    }()

    /// Creates the coordinator that holds the renderer across view updates.
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// Builds the transparent, on-demand `MTKView` the layer draws into: paused,
    /// BGRA, cleared to nothing so the SwiftUI layers above show through. A
    /// renderer is attached once the device and pipeline build, and reports its
    /// first non-empty frame through `onFirstFrame`.
    func makeNSView(context: Context) -> MTKView {
        let view = GeometryMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.framebufferOnly = true
        view.colorPixelFormat = .bgra8Unorm
        // Blend in sRGB-encoded space, matching SwiftUI/CoreGraphics, and keep
        // the layer clear so CPU coordinate systems below remain visible.
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.autoResizeDrawable = true
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.layer?.contentsScale = view.window?.backingScaleFactor
            ?? NSScreen.main?.backingScaleFactor ?? 1
        // Four samples smooth thin geometry strokes without a second pass.
        if let device = view.device, device.supportsTextureSampleCount(4) {
            view.sampleCount = 4
        }

        if let device = view.device {
            var renderer = MetalSceneRenderer(device: device,
                                              pixelFormat: view.colorPixelFormat,
                                              sampleCount: view.sampleCount)
            if renderer == nil, view.sampleCount > 1 {
                // Multisampling is an optimisation, not a requirement.
                view.sampleCount = 1
                renderer = MetalSceneRenderer(device: device,
                                              pixelFormat: view.colorPixelFormat,
                                              sampleCount: 1)
            }
            if let renderer {
                renderer.onFirstFrame = onFirstFrame
                view.delegate = renderer
                context.coordinator.renderer = renderer
            }
        }
        return view
    }

    /// Rebuilds the vertex list for the current model and requests a redraw,
    /// doing nothing until `makeNSView` has attached a renderer.
    func updateNSView(_ view: MTKView, context: Context) {
        guard let renderer = context.coordinator.renderer else {
            return
        }
        view.layer?.contentsScale = view.window?.backingScaleFactor
            ?? NSScreen.main?.backingScaleFactor ?? 1
        renderer.update(model: model, palette: palette, size: view.bounds.size)
        view.setNeedsDisplay(view.bounds)
    }

    final class Coordinator {
        var renderer: MetalSceneRenderer?
    }
}

/// Six floats per vertex keep the Swift and Metal layouts identical.
struct MetalVertex {
    var x: Float
    var y: Float
    var r: Float
    var g: Float
    var b: Float
    var a: Float
}

@MainActor
final class MetalSceneRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var vertices: [MetalVertex] = []
    var onFirstFrame: (() -> Void)?
    private var reportedFirstFrame = false

    /// Creates the renderer if Metal supplies a queue, the runtime shader library
    /// and a source-over blended pipeline, returning `nil` otherwise. The shader is
    /// compiled from source and passes six floats through to a clip-space vertex.
    init?(device: MTLDevice, pixelFormat: MTLPixelFormat, sampleCount: Int = 1) {
        guard let queue = device.makeCommandQueue() else {
            return nil
        }
        let shader = """
        #include <metal_stdlib>
        using namespace metal;
        struct VIn {
            float x; float y; float r; float g; float b; float a;
        };
        struct VOut {
            float4 position [[position]];
            float4 color;
        };
        vertex VOut vmain(const device VIn* vertices [[buffer(0)]], uint vid [[vertex_id]]) {
            VIn v = vertices[vid];
            VOut o;
            o.position = float4(v.x, v.y, 0.0, 1.0);
            o.color = float4(v.r, v.g, v.b, v.a);
            return o;
        }
        fragment float4 fmain(VOut in [[stage_in]]) {
            return in.color;
        }
        """
        guard let library = try? device.makeLibrary(source: shader, options: nil),
              let vertexFunction = library.makeFunction(name: "vmain"),
              let fragmentFunction = library.makeFunction(name: "fmain") else {
            return nil
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.rasterSampleCount = max(1, sampleCount)
        let attachment = descriptor.colorAttachments[0]
        attachment?.pixelFormat = pixelFormat
        attachment?.isBlendingEnabled = true
        attachment?.sourceRGBBlendFactor = .sourceAlpha
        attachment?.destinationRGBBlendFactor = .oneMinusSourceAlpha
        // The drawable is composited as premultiplied alpha. RGB is already
        // premultiplied by the source-alpha factor above, so destination alpha
        // must be srcA + dstA(1 - srcA), not srcA² + …
        attachment?.sourceAlphaBlendFactor = .one
        attachment?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else {
            return nil
        }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
        super.init()
    }

    /// Rebuilds the vertex buffer from the model and palette at the given
    /// drawable size, clearing it instead when a side is one point or less.
    func update(model: SketchModel, palette: CanvasPalette, size: CGSize) {
        guard size.width > 1, size.height > 1 else {
            vertices.removeAll()
            return
        }
        var builder = MetalSceneBuilder(model: model, palette: palette, size: size)
        vertices = builder.build()
    }

    /// No work here: the drawable size is resolved by the view automatically and
    /// geometry is expressed in points, so no vertex rebuild is needed.
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    /// Encodes one frame: copies the vertex list into a shared-storage buffer and
    /// draws it as triangles, returning early without a drawable or encoder. The
    /// first non-empty frame calls `onFirstFrame` once, on the main queue.
    func draw(in view: MTKView) {
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        encoder.setRenderPipelineState(pipeline)
        // Upload the vertices once per frame and draw them as triangles.
        if !vertices.isEmpty {
            let length = vertices.count * MemoryLayout<MetalVertex>.stride
            var buffer: MTLBuffer?
            vertices.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else {
                    return
                }
                buffer = device.makeBuffer(bytes: base, length: length,
                                           options: .storageModeShared)
            }
            if let buffer {
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0,
                                       vertexCount: vertices.count)
            }
        }
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
        // Report the first drawn frame to the owner.
        if !reportedFirstFrame, !vertices.isEmpty {
            reportedFirstFrame = true
            let ready = onFirstFrame
            DispatchQueue.main.async {
                ready?()
            }
        }
    }
}

@MainActor
struct MetalSceneBuilder {
    let model: SketchModel
    let palette: CanvasPalette
    let size: CGSize
    let rect: WorldRect
    private var vertices: [MetalVertex] = []

    /// Creates a builder for one model at one drawable size. The visible world
    /// rectangle is captured up front, so every path in the frame is clipped
    /// against the same bounds.
    init(model: SketchModel, palette: CanvasPalette, size: CGSize) {
        self.model = model
        self.palette = palette
        self.size = size
        self.rect = model.visibleRect(size: size)
    }

    /// Builds the triangle list for one frame in `order`: traces flat or fading
    /// toward the head, then fills from the evaluated shape or its path, then
    /// strokes with a wide translucent glow behind a selected path.
    mutating func build() -> [MetalVertex] {
        var evaluator = model.evaluator()
        let ordered = model.objectsInDrawOrder

        // Traces first, underneath everything else.
        for (id, points) in model.tracePaths where points.count > 1 {
            guard let object = model.objectByID(id), object.visible else {
                continue
            }
            let screenPoints = points.map(screen)
            // A short trace or fading off keeps the even, single-stroke look.
            if !model.settings.traceFade || points.count < 4 {
                appendPolyline(screenPoints, color: palette.resolve(object.style.color),
                               width: SketchMetrics.traceLineWidth,
                               alpha: SketchMetrics.traceOpacity)
                continue
            }
            // Ramp the alpha toward the head, one segment at a time.
            let span = Double(screenPoints.count - 1)
            for index in 0..<(screenPoints.count - 1) {
                let progress = Double(index + 1) / span
                let alpha = SketchMetrics.traceTailOpacity
                    + (SketchMetrics.traceHeadOpacity - SketchMetrics.traceTailOpacity) * progress
                appendLine(screenPoints[index], screenPoints[index + 1],
                           color: palette.resolve(object.style.color),
                           width: SketchMetrics.traceLineWidth, alpha: alpha)
            }
        }

        // Fills under the outlines they belong to.
        for object in ordered where object.visible {
            let result = evaluator.evaluate(object.id)
            if let fill = result.fill {
                appendFill(fill, style: object.style)
            } else if let path = result.path {
                appendFill(path, style: object.style)
            }
        }

        // Outlines last, dimmed and widened on a selected object.
        for object in ordered where object.visible {
            guard let path = evaluator.evaluate(object.id).path else {
                continue
            }
            let selected = model.isSelected(object.id)
            if selected {
                appendPath(path, color: .accent, width: object.style.lineWidth + 5,
                           dash: [], alpha: 0.22, ticks: 0)
            }
            appendPath(path,
                       color: selected ? .accent : palette.resolve(object.style.color),
                       width: object.style.lineWidth + (selected ? 1.2 : 0),
                       dash: dashPattern(object.style),
                       alpha: 1,
                       ticks: object.style.tickCount)
        }
        return vertices
    }

    /// Returns the dash pattern for a stroke style, matching the SwiftUI
    /// strokes because both read `DashStyle.pattern`.
    private func dashPattern(_ style: ObjectStyle) -> [CGFloat] {
        style.dash.pattern
    }

    /// Maps a world point to the canvas with the model's zoom and pan.
    private func screen(_ p: Vec2) -> CGPoint {
        model.screenPoint(p, size: size)
    }

    /// Appends one evaluated path as triangles. Rays and lines clip to the visible
    /// rect, circles flatten to 96 chords and arcs to at least 8, and function plots
    /// hand off to `appendFunction`. Ticks are added only on the opaque pass, so a
    /// selection glow carries none.
    private mutating func appendPath(_ path: EvalPath, color: RGBA, width: Double,
                                     dash: [CGFloat], alpha: Double, ticks: Int) {
        switch path {
        case .segment(let a, let b):
            let pa = screen(a)
            let pb = screen(b)
            appendPolyline([pa, pb], color: color, width: width, alpha: alpha, dash: dash)
            if ticks > 0, alpha > 0.9 {
                appendTicks(pa, pb, count: ticks, color: color)
            }

        case .ray(let a, let b):
            let direction = (b - a).normalized()
            let end = a + direction * max(rect.width, rect.height) * 3
            if let (ca, cb) = clipLine(a, end, to: rect) {
                appendPolyline([screen(ca), screen(cb)], color: color, width: width,
                               alpha: alpha, dash: dash)
            }

        case .line(let a, let b):
            let direction = (b - a).normalized()
            let far = max(rect.width, rect.height) * 4
            if let (ca, cb) = clipLine(a - direction * far, b + direction * far, to: rect) {
                appendPolyline([screen(ca), screen(cb)], color: color, width: width,
                               alpha: alpha, dash: dash)
            }

        case .circle(let center, let radius):
            guard radius.isFinite, radius > 0 else {
                return
            }
            let points = (0...96).map { index -> CGPoint in
                let angle = Double(index) / 96 * 2 * .pi
                return screen(center + Vec2(cos(angle), sin(angle)) * radius)
            }
            appendPolyline(points, color: color, width: width, alpha: alpha,
                           dash: dash, closed: true)

        case .arc(let center, let radius, let start, let sweep):
            guard radius.isFinite, radius > 0 else {
                return
            }
            let steps = max(8, Int(abs(sweep) / (2 * .pi) * 96))
            let points = (0...steps).map { index -> CGPoint in
                let angle = start + sweep * Double(index) / Double(steps)
                return screen(center + Vec2(cos(angle), sin(angle)) * radius)
            }
            appendPolyline(points, color: color, width: width, alpha: alpha, dash: dash)

        case .polygon(let points):
            appendPolyline(points.map(screen), color: color, width: width, alpha: alpha,
                           dash: dash, closed: true)

        case .polyline(let points):
            appendPolyline(points.map(screen), color: color, width: width, alpha: alpha,
                           dash: dash)

        case .functionPlot(let expression):
            appendFunction(expression, color: color, width: width, alpha: alpha, dash: dash)
        }
    }

    /// Plots `y = f(x)` across the visible rectangle in 400 even steps, flushing
    /// the run at a non-finite or huge sample (beyond ±1e7) so asymptotes break the
    /// line. Runs of one point are dropped.
    private mutating func appendFunction(_ expression: String, color: RGBA, width: Double,
                                         alpha: Double, dash: [CGFloat]) {
        guard var parser = Expression(expression) else {
            return
        }
        parser.usePlotUnits()
        let steps = 400
        var run: [CGPoint] = []
        for index in 0...steps {
            let x = rect.minX + (rect.maxX - rect.minX) * Double(index) / Double(steps)
            guard let y = parser.evaluate(x: x), y.isFinite, abs(y) < 1e7 else {
                if run.count > 1 {
                    appendPolyline(run, color: color, width: width, alpha: alpha, dash: dash)
                }
                run.removeAll()
                continue
            }
            run.append(screen(Vec2(x, y)))
        }
        if run.count > 1 {
            appendPolyline(run, color: color, width: width, alpha: alpha, dash: dash)
        }
    }

    /// Appends a polygon or circle fill at the style's fill opacity, circles at 70%
    /// of it to match the SwiftUI fill. A circle is skipped unless its scaled radius
    /// is finite, positive and below 200,000 points; other kinds have no fill.
    private mutating func appendFill(_ path: EvalPath, style: ObjectStyle) {
        switch path {
        case .polygon(let points):
            appendPolygon(points.map(screen), color: palette.resolve(style.color),
                          alpha: style.fillOpacity)
        case .circle(let center, let radius):
            let p = screen(center)
            let r = radius * model.settings.scale
            guard r.isFinite, r > 0, r < 200_000 else {
                return
            }
            appendCircleFill(center: p, radius: r, color: palette.resolve(style.color),
                             alpha: style.fillOpacity * 0.7)
        default:
            break
        }
    }

    /// Appends a polyline as quads, optionally closing it back to its first point.
    /// Without a dash pattern every segment is one quad; with one the line is walked
    /// dash by dash, and the pattern carries across segment joints.
    private mutating func appendPolyline(_ points: [CGPoint], color: RGBA, width: Double,
                                         alpha: Double = 1, dash: [CGFloat] = [],
                                         closed: Bool = false) {
        guard points.count > 1, width > 0 else {
            return
        }
        var points = points
        // Close the outline by repeating its first point.
        if closed, let first = points.first {
            points.append(first)
        }
        // A solid stroke is one quad per segment.
        if dash.isEmpty {
            for index in 0..<(points.count - 1) {
                appendLine(points[index], points[index + 1], color: color,
                           width: width, alpha: alpha)
            }
            return
        }
        // A dashed stroke walks the pattern along each segment.
        var patternIndex = 0
        var remaining = dash[0]
        var drawing = true
        for index in 0..<(points.count - 1) {
            var start = points[index]
            let end = points[index + 1]
            var length = hypot(end.x - start.x, end.y - start.y)
            guard length > 0.0001 else {
                continue
            }
            let ux = (end.x - start.x) / length
            let uy = (end.y - start.y) / length
            while length > 0.0001 {
                let step = min(length, remaining)
                let next = CGPoint(x: start.x + ux * step, y: start.y + uy * step)
                if drawing {
                    appendLine(start, next, color: color, width: width, alpha: alpha)
                }
                length -= step
                remaining -= step
                start = next
                if remaining <= 0.0001 {
                    patternIndex = (patternIndex + 1) % dash.count
                    remaining = dash[patternIndex]
                    drawing.toggle()
                }
            }
        }
    }

    /// Appends a segment as two triangles forming a quad of `width`, each corner
    /// half the width either side along the normal. The segment is clipped to a
    /// small margin around the viewport first, so even a spoke from a far-away
    /// origin reaches the shader as bounded screen coordinates.
    private mutating func appendLine(_ a: CGPoint, _ b: CGPoint, color: RGBA,
                                     width: Double, alpha: Double) {
        guard let segment = clipToViewport(a, b) else {
            return
        }
        let a = segment.0
        let b = segment.1
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = hypot(dx, dy)
        guard length > 0.01 else {
            return
        }
        let nx = -dy / length * CGFloat(width) / 2
        let ny = dx / length * CGFloat(width) / 2
        let p1 = CGPoint(x: a.x + nx, y: a.y + ny)
        let p2 = CGPoint(x: a.x - nx, y: a.y - ny)
        let p3 = CGPoint(x: b.x + nx, y: b.y + ny)
        let p4 = CGPoint(x: b.x - nx, y: b.y - ny)
        appendTriangle(p1, p2, p3, color: color, alpha: alpha)
        appendTriangle(p2, p4, p3, color: color, alpha: alpha)
    }

    /// Clips a screen segment to the viewport plus a margin, using Liang–Barsky.
    /// Returns nil when the segment lies entirely outside. Bounding the endpoints
    /// keeps every value sent to Metal small even when the world origin is far
    /// off-screen.
    private func clipToViewport(_ a: CGPoint, _ b: CGPoint) -> (CGPoint, CGPoint)? {
        let margin: CGFloat = 64
        let minX = -margin
        let maxX = size.width + margin
        let minY = -margin
        let maxY = size.height + margin
        let dx = b.x - a.x
        let dy = b.y - a.y
        var t0: CGFloat = 0
        var t1: CGFloat = 1

        /// Narrows the parameter interval by one edge; false when it is empty.
        func clip(_ p: CGFloat, _ q: CGFloat) -> Bool {
            if abs(p) < 1e-12 {
                return q >= 0
            }
            let r = q / p
            if p < 0 {
                if r > t1 {
                    return false
                }
                if r > t0 {
                    t0 = r
                }
            } else {
                if r < t0 {
                    return false
                }
                if r < t1 {
                    t1 = r
                }
            }
            return true
        }

        guard clip(-dx, a.x - minX), clip(dx, maxX - a.x),
              clip(-dy, a.y - minY), clip(dy, maxY - a.y) else {
            return nil
        }
        return (CGPoint(x: a.x + t0 * dx, y: a.y + t0 * dy),
                CGPoint(x: a.x + t1 * dx, y: a.y + t1 * dy))
    }

    /// Appends up to three perpendicular ticks spaced along a segment, each arm
    /// 3–5 points long as the segment grows, at a fixed 1.2-point width.
    private mutating func appendTicks(_ a: CGPoint, _ b: CGPoint, count: Int, color: RGBA) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = hypot(dx, dy)
        guard length > 1 else {
            return
        }
        let ux = dx / length
        let uy = dy / length
        let half = min(5, max(3, length / 12))
        for index in 0..<max(0, min(count, 3)) {
            let t = CGFloat(index + 1) / CGFloat(count + 1)
            let center = CGPoint(x: a.x + dx * t, y: a.y + dy * t)
            appendLine(CGPoint(x: center.x - uy * half, y: center.y + ux * half),
                       CGPoint(x: center.x + uy * half, y: center.y - ux * half),
                       color: color, width: 1.2, alpha: 1)
        }
    }

    /// Appends a filled disc as 64 triangles fanned around its centre, one vertex of
    /// every triangle, so the fan needs no index buffer.
    private mutating func appendCircleFill(center: CGPoint, radius: CGFloat,
                                           color: RGBA, alpha: Double) {
        let steps = 64
        for index in 0..<steps {
            let a1 = Double(index) / Double(steps) * 2 * .pi
            let a2 = Double(index + 1) / Double(steps) * 2 * .pi
            let p1 = CGPoint(x: center.x + CGFloat(cos(a1)) * radius,
                             y: center.y + CGFloat(sin(a1)) * radius)
            let p2 = CGPoint(x: center.x + CGFloat(cos(a2)) * radius,
                             y: center.y + CGFloat(sin(a2)) * radius)
            appendTriangle(center, p1, p2, color: color, alpha: alpha)
        }
    }

    /// Appends a triangulated polygon fill; fewer than three points draw nothing.
    private mutating func appendPolygon(_ points: [CGPoint], color: RGBA, alpha: Double) {
        guard points.count >= 3 else {
            return
        }
        for triangle in triangulate(points) {
            appendTriangle(triangle.0, triangle.1, triangle.2, color: color, alpha: alpha)
        }
    }

    /// Splits a polygon into triangles with ear clipping. A counter-clockwise
    /// outline is reversed first, then each round clips the first clockwise convex
    /// ear holding no other vertex; a fan from the first point is the fallback.
    private func triangulate(_ input: [CGPoint]) -> [(CGPoint, CGPoint, CGPoint)] {
        var points = input
        // Work clockwise so convex ears keep a positive cross product.
        let area = signedArea(points)
        if area < 0 {
            points.reverse()
        }
        // Clip ears until only the final triangle is left.
        var indices = Array(points.indices)
        var triangles: [(CGPoint, CGPoint, CGPoint)] = []
        var guardCount = 0
        while indices.count > 3, guardCount < points.count * points.count {
            guardCount += 1
            var clipped = false
            for offset in indices.indices {
                let i0 = indices[(offset + indices.count - 1) % indices.count]
                let i1 = indices[offset]
                let i2 = indices[(offset + 1) % indices.count]
                let a = points[i0]
                let b = points[i1]
                let c = points[i2]
                guard cross(a, b, c) > 0 else {
                    continue
                }
                let contains = indices.contains { index in
                    index != i0 && index != i1 && index != i2
                        && pointInTriangle(points[index], a, b, c)
                }
                if contains {
                    continue
                }
                triangles.append((a, b, c))
                indices.remove(at: offset)
                clipped = true
                break
            }
            if !clipped {
                break
            }
        }
        // Finish the last triangle, or fall back to a fan.
        if indices.count == 3 {
            triangles.append((points[indices[0]], points[indices[1]], points[indices[2]]))
        } else if triangles.isEmpty {
            for index in 1..<(points.count - 1) {
                triangles.append((points[0], points[index], points[index + 1]))
            }
        }
        return triangles
    }

    /// Returns the shoelace area of a closed polygon. Screen y grows downward, so a
    /// positive area is a clockwise outline.
    private func signedArea(_ points: [CGPoint]) -> CGFloat {
        var sum: CGFloat = 0
        for index in points.indices {
            let next = points[(index + 1) % points.count]
            sum += points[index].x * next.y - next.x * points[index].y
        }
        return sum / 2
    }

    /// Returns the 2D cross product of `ab` and `ac`. Screen y grows downward, so a
    /// positive value is a clockwise turn, which ear clipping reads as convex.
    private func cross(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }

    /// Reports whether a point lies inside or on the edge of a triangle: it counts
    /// as inside when the signs against all three directed edges agree.
    private func pointInTriangle(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Bool {
        let d1 = cross(a, b, p)
        let d2 = cross(b, c, p)
        let d3 = cross(c, a, p)
        let hasNegative = d1 < 0 || d2 < 0 || d3 < 0
        let hasPositive = d1 > 0 || d2 > 0 || d3 > 0
        return !(hasNegative && hasPositive)
    }

    /// Appends three screen points as one triangle in one colour, each vertex
    /// repeating the colour to match the six-float layout.
    private mutating func appendTriangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint,
                                         color: RGBA, alpha: Double) {
        appendVertex(a, color: color, alpha: alpha)
        appendVertex(b, color: color, alpha: alpha)
        appendVertex(c, color: color, alpha: alpha)
    }

    /// Appends one vertex in clip space, with the colour scaled by `alpha`. Screen
    /// points map to -1…1 across the drawable, with y flipped because clip space
    /// grows upward.
    private mutating func appendVertex(_ p: CGPoint, color: RGBA, alpha: Double) {
        let x = Float(p.x / size.width * 2 - 1)
        let y = Float(1 - p.y / size.height * 2)
        vertices.append(MetalVertex(x: x, y: y,
                                    r: Float(color.r),
                                    g: Float(color.g),
                                    b: Float(color.b),
                                    a: Float(color.a * alpha)))
    }
}

#Preview("Metal canvas") {
    ZStack {
        Color.white
        MetalCanvas(model: SketchModel.sample(),
                    palette: CanvasSettings().palette(systemDark: false))
    }
    .frame(width: 640, height: 480)
}
