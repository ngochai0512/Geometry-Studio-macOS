// Metal geometry layer: the MTK view, representable and scene renderer.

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
