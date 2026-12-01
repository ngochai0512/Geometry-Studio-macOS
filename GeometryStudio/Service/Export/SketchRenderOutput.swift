// Fitted snapshot rendering for print, PDF and PNG.

import AppKit
import SwiftUI

/// Renders a sketch for paper and export from a fitted snapshot, so the
/// screen, the printed page and every file match. A snapshot drops editing
/// state: no selection, draft, hover or traces.
@MainActor
enum SketchRenderOutput {

    /// Builds a renderable copy of a document fitted to `size`.
    /// Drops editing state (selection, draft, hover, traces, inspector) and calls
    /// `fitCanvas`, so paper, PDF and PNG share one framing.
    static func snapshot(of document: SketchDocument, fitting size: CGSize) -> SketchModel {
        let snapshot = SketchModel(document: document)
        snapshot.selection = []
        snapshot.draft = []
        snapshot.hoverWorld = nil
        snapshot.tracedIDs = []
        snapshot.tracePaths = [:]
        snapshot.inspectorVisible = false
        snapshot.fitCanvas(size: size)
        return snapshot
    }

    /// The white-page rendering shared by print, PDF and PNG. The canvas tint
    /// and editing chrome are deliberately absent.
    static func canvas(for document: SketchDocument, fitting size: CGSize) -> some View {
        let snapshot = snapshot(of: document, fitting: size)
        return SketchCanvas(model: snapshot, onTextAt: { _ in }, printing: true)
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
    }

    /// Rasterises the white-page canvas into a `CGImage` at `scale`×.
    /// The default `SketchExportMetrics.rasterScale` turns 1200×800 into 2400×1600 pixels.
    static func cgImage(for document: SketchDocument, fitting size: CGSize,
                        scale: CGFloat = SketchExportMetrics.rasterScale) -> CGImage? {
        let renderer = ImageRenderer(content: canvas(for: document, fitting: size))
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = scale
        return renderer.cgImage
    }

    /// Wraps the rasterised canvas in an `NSImage` for AppKit printing.
    /// The image reports `size` in points regardless of the pixel scale used.
    static func image(for document: SketchDocument, fitting size: CGSize,
                      scale: CGFloat = SketchExportMetrics.rasterScale) -> NSImage? {
        guard let cgImage = cgImage(for: document, fitting: size, scale: scale) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: size)
    }

    /// Renders a true vector PDF of the fitted page.
    /// `ImageRenderer.render` replays the SwiftUI drawing straight into the PDF
    /// context instead of rasterising it first; the media box matches `size`.
    static func pdf(for document: SketchDocument, fitting size: CGSize) -> Data? {
        let renderer = ImageRenderer(content: canvas(for: document, fitting: size))
        renderer.proposedSize = ProposedViewSize(size)
        var data: Data?
        renderer.render { _, draw in
            let output = NSMutableData()
            guard let consumer = CGDataConsumer(data: output as CFMutableData) else {
                return
            }
            var mediaBox = CGRect(origin: .zero, size: size)
            guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
                return
            }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
            data = output as Data
        }
        return data
    }

    /// Encodes the fitted page as PNG data at `scale`×.
    /// Uses the same canvas path as the other formats, so the file matches the page.
    static func png(for document: SketchDocument, fitting size: CGSize,
                    scale: CGFloat = SketchExportMetrics.rasterScale) -> Data? {
        guard let cgImage = cgImage(for: document, fitting: size, scale: scale) else {
            return nil
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
    }
}
