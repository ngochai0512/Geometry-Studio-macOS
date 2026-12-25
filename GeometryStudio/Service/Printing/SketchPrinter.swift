// Print page fit, NSPrintOperation and page setup.

import AppKit

/// Renders the canvas for printing and drives the standard print panel.
@MainActor
enum SketchPrinter {
    /// Renders the sketch for the current page and runs the standard print panel.
    /// Fits the image to the imageable area first; `SketchPrintView` refits it if
    /// paper or orientation changes. Cancelling reports through `statusMessage`.
    static func printSketch(_ model: SketchModel) {
        // Render for the page the panel opens with; SketchPrintView refits the
        // image if the panel changes paper or orientation.
        let page = imageableSize()
        guard let image = SketchRenderOutput.image(for: model.document, fitting: page) else {
            model.statusMessage = Strings.Status.printingPreparationFailed
            return
        }

        let printInfo = NSPrintInfo.shared
        let view = SketchPrintView(image: image, paperSize: printInfo.paperSize)
        let operation = NSPrintOperation(view: view, printInfo: printInfo)
        operation.jobTitle = model.document.title
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true

        let printed = operation.run()
        model.statusMessage = printed
            ? Strings.Status.printed(model.document.title)
            : Strings.Status.printingCancelled
    }

    /// Opens AppKit's page setup panel against the shared print info.
    /// Changes apply to the next print job; the result is not inspected.
    static func runPageSetup() {
        _ = NSPageLayout().runModal(with: NSPrintInfo.shared)
    }

    /// Prints a script as monospaced text on the standard page, wrapping at the
    /// printable width. Returns whether the job ran, so the caller can report a
    /// cancellation instead of claiming a print.
    static func printScript(_ text: String) -> Bool {
        let printInfo = NSPrintInfo.shared
        let width = max(printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin,
                        200)
        let storage = NSTextStorage(string: text, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        ])
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(containerSize: NSSize(width: width,
                                                              height: .greatestFiniteMagnitude))
        container.widthTracksTextView = false
        layout.addTextContainer(container)
        // Size the view to the laid-out text so the page holds every line.
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
        let height = max(used.height + 24, 120)
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: height),
                              textContainer: container)
        view.isEditable = false
        view.isSelectable = false
        view.drawsBackground = false
        let operation = NSPrintOperation(view: view, printInfo: printInfo)
        operation.jobTitle = "Geometry Studio Script"
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        return operation.run()
    }

    /// The page area inside the margins, so one page holds the whole sketch.
    private static func imageableSize() -> CGSize {
        // Prefer the reported imageable bounds: margins already excluded.
        let info = NSPrintInfo.shared
        let imageable = info.imageablePageBounds.size
        if imageable.width >= 100, imageable.height >= 100 {
            return imageable
        }
        // Some print backends report an empty imageable area until a printer is
        // chosen; fall back to the paper size minus the configured margins.
        let paper = info.paperSize
        let width = paper.width - info.leftMargin - info.rightMargin
        let height = paper.height - info.topMargin - info.bottomMargin
        return CGSize(width: max(width, 200), height: max(height, 200))
    }
}
