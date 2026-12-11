// The Quick Look preview extension for .gso sketches: Finder hands it the
// file URL, it extracts the stored preview.png entry from the ZIP archive
// and returns it as an image preview.

import CoreGraphics
import ImageIO
import QuickLookUI
import UniformTypeIdentifiers

/// Data-based preview provider registered for `com.geometrystudio.gso`.
/// Compiled into the SketchPreviewExtension appex with `ZipArchive.swift`
/// from the app target; the document itself is never decoded here.
final class SketchPreviewProvider: QLPreviewProvider, QLPreviewingController {
    /// The archive entry holding the stored preview, mirroring
    /// `SketchArchive.previewEntryName` in the app target.
    private static let previewEntryName = "preview.png"
    /// The pixel scale the app renders the entry at, mirroring
    /// `SketchExportMetrics.previewScale`. The reply's content size is in
    /// points, so the pixel size is divided by this to lay the image out at
    /// its intended size instead of twice as large.
    private static let storedPreviewScale: CGFloat = 2

    /// Extracts the preview entry and replies with it as PNG data. Archives
    /// without one, written before previews were stored, fail with the
    /// archive error so Quick Look shows its generic preview instead.
    func providePreview(for request: QLFilePreviewRequest,
                        completionHandler: @escaping (QLPreviewReply?, Error?) -> Void) {
        do {
            let reply = try previewReply(for: request.fileURL)
            completionHandler(reply, nil)
        } catch {
            completionHandler(nil, error)
        }
    }

    /// Builds the PNG reply for one archive, sizing it from the image's pixel
    /// dimensions so Quick Look can lay out before the data loads.
    private func previewReply(for url: URL) throws -> QLPreviewReply {
        // Hold access only while reading; a sandboxed host hands over a
        // security-scoped URL, an unsandboxed one a plain file URL.
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        // Inflate only the preview entry; the document entry stays packed.
        let archive = try Data(contentsOf: url)
        let png = try ZipArchive.entry(named: Self.previewEntryName, in: archive).data
        return QLPreviewReply(dataOfContentType: .png,
                              contentSize: Self.pixelSize(of: png)) { _ in
            png
        }
    }

    /// The point size the stored image should occupy, derived from its pixel
    /// size and the render scale, or zero when the header cannot be read, in
    /// which case Quick Look falls back to the image's intrinsic size.
    private static func pixelSize(of png: Data) -> CGSize {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber else {
            return .zero
        }
        let scale = storedPreviewScale
        return CGSize(width: CGFloat(width.doubleValue) / scale,
                      height: CGFloat(height.doubleValue) / scale)
    }
}
