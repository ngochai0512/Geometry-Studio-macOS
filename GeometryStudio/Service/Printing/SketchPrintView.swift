// One-page print view that centres the fitted image without stretching.

import AppKit

/// A one-page print view. The sketch is rendered once as an image; Page Setup
/// can change paper afterwards, so the view asks the running operation for the
/// actual page and centres the image instead of stretching it.
final class SketchPrintView: NSView {
    private let image: NSImage
    private var pageRect: NSRect

    /// Creates the print view around a rendered sketch image.
    /// The frame spans twice the longest of the paper, image and 612-point sides,
    /// so a paper or orientation change in the panel still fits inside.
    init(image: NSImage, paperSize: CGSize) {
        self.image = image
        // The frame has to cover any page the panel may settle on; the longest
        // paper edge doubled keeps A4/Letter flips and one size up in bounds.
        let longest = max(paperSize.width, paperSize.height,
                          image.size.width, image.size.height)
        let side = max(longest * 2, 612)
        pageRect = NSRect(x: 0, y: 0, width: side, height: side)
        super.init(frame: pageRect)
    }

    /// Refuses archive or storyboard decoding: the view is created in code.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SketchPrintView is created in code")
    }

    override var isFlipped: Bool {
        true
    }

    /// Reports a single page, so the sketch never splits across a page break.
    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: 1)
        return true
    }

    /// Returns the page rectangle for the page being printed.
    /// Re-reads the running operation's imageable bounds so a page setup change is
    /// honoured, and keeps the stored rect when no real size is reported.
    override func rectForPage(_ page: Int) -> NSRect {
        let info = NSPrintOperation.current?.printInfo ?? NSPrintInfo.shared
        let size = info.imageablePageBounds.size
        if size.width > 1, size.height > 1 {
            pageRect = NSRect(origin: .zero, size: size)
        }
        return pageRect
    }

    /// Draws the sketch image centred on the page without stretching it.
    /// Scales by the smaller of the width and height ratios to keep the aspect and
    /// centres it; an empty image draws nothing, and the page rect wins over bounds.
    override func draw(_ dirtyRect: NSRect) {
        guard image.size.width > 0, image.size.height > 0 else {
            return
        }
        // Pick the page rectangle and the uniform scale that fits inside it.
        let target = pageRect.width > 1 && pageRect.height > 1 ? pageRect : bounds
        let ratio = min(target.width / image.size.width,
                        target.height / image.size.height)
        let drawn = NSSize(width: image.size.width * ratio,
                           height: image.size.height * ratio)
        let rect = NSRect(x: target.midX - drawn.width / 2,
                          y: target.midY - drawn.height / 2,
                          width: drawn.width,
                          height: drawn.height)
        image.draw(in: rect,
                   from: NSRect(origin: .zero, size: image.size),
                   operation: .sourceOver,
                   fraction: 1,
                   respectFlipped: true,
                   hints: nil)
    }
}
