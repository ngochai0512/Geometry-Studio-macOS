// Headless render path used by --screenshot.

#if DEBUG
import AppKit
import SwiftUI

enum ScreenshotRunner {
    /// Renders the sample sketch headlessly and writes it to `outputPath`.
    /// Runs a borderless, non-activating 1280×820 window for 120 frames at 60 Hz,
    /// captures it, quits, and reports a failed write on stderr.
    @MainActor
    static func run(outputPath: String) {
        // Run as an accessory so the check never steals focus.
        NSApplication.shared.setActivationPolicy(.accessory)

        // Build and settle everything in one main-actor task. A Timer block is a
        // non-isolated @Sendable closure, so under Swift 6's region checks it
        // cannot touch the window, the hosted view or the SwiftUI content; a
        // main-actor task keeps all three in the main-actor region.
        Task { @MainActor in
            // Build the sample content at the fixed check size, in light mode.
            let width: CGFloat = 1280
            let height: CGFloat = 820
            let model = SketchModel.sample()
            let content = ContentView(model: model, presentsOnboarding: false)
                .frame(width: width, height: height)
                .environment(\.colorScheme, .light)

            // Host the view in a borderless window that takes no input.
            let hosting = NSHostingView(rootView: content)
            hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
            hosting.wantsLayer = true

            let window = NSWindow(contentRect: hosting.frame,
                                  styleMask: [.borderless],
                                  backing: .buffered,
                                  defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.level = .normal
            window.ignoresMouseEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.orderFrontRegardless()

            // Let the view settle for 120 frames, then capture and quit.
            for _ in 0..<120 {
                hosting.layoutSubtreeIfNeeded()
                hosting.displayIfNeeded()
                // The task is only cancelled as the app exits, so skipping the
                // sleep's cancellation error is harmless.
                try? await Task.sleep(for: .seconds(1.0 / 60.0))
            }

            let saved = capture(window: window, hosting: hosting, fallbackContent: content,
                                width: width, height: height, path: outputPath)
            if !saved {
                fputs("Could not save the screenshot to \(outputPath)\n", stderr)
            }
            NSApplication.shared.terminate(nil)
        }

        NSApplication.shared.run()
    }

    /// Captures the hosted view as PNG and writes it to `path`.
    /// Prefers the window's cached display and falls back to `ImageRenderer` at 1×
    /// when a borderless window declines to draw. Returns whether the write worked.
    @MainActor
    private static func capture(window: NSWindow, hosting: NSView,
                                fallbackContent: some View, width: CGFloat, height: CGFloat,
                                path: String) -> Bool {
        // Force layout before either capture path reads the view.
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        // Take the drawn window when it produced real pixels.
        if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
            rep.size = hosting.bounds.size
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if !isBlank(rep), let data = rep.representation(using: .png, properties: [:]) {
                return write(data, to: path)
            }
        }

        // A borderless, unfocused window can decline to draw on some systems.
        // Rendering the same SwiftUI content offscreen keeps the check reliable.
        let renderer = ImageRenderer(content: fallbackContent)
        renderer.proposedSize = ProposedViewSize(width: width, height: height)
        renderer.scale = 1
        if let image = renderer.nsImage,
           let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let data = rep.representation(using: .png, properties: [:]) {
            return write(data, to: path)
        }
        return false
    }

    /// Writes PNG data to `path`, creating any missing parent directory first.
    /// Uses an atomic write; a failure is logged on stderr and returns false.
    private static func write(_ data: Data, to path: String) -> Bool {
        let url = URL(filePath: path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            fputs("Screenshot write failed: \(error.localizedDescription)\n", stderr)
            return false
        }
    }

    /// Reports whether a captured image is effectively blank.
    /// Samples a 40×30 grid, skipping the outer 2-pixel border, and calls it blank
    /// when under 0.4% of samples are opaque and darker than 244 on any channel;
    /// images 10 pixels or smaller on either side are blank too.
    private static func isBlank(_ rep: NSBitmapImageRep) -> Bool {
        guard let data = rep.bitmapData else {
            return false
        }
        let width = rep.pixelsWide
        let height = rep.pixelsHigh
        guard width > 10, height > 10 else {
            return true
        }
        // Walk an evenly spaced sample grid, skipping the outer 2-pixel border.
        let samplesX = 40
        let samplesY = 30
        var nonWhite = 0
        var total = 0
        for y in stride(from: 2, to: height - 2, by: max(1, height / samplesY)) {
            for x in stride(from: 2, to: width - 2, by: max(1, width / samplesX)) {
                let offset = y * rep.bytesPerRow + x * 4
                guard offset + 3 < rep.bytesPerRow * height else {
                    continue
                }
                let r = data[offset]
                let g = data[offset + 1]
                let b = data[offset + 2]
                let a = data[offset + 3]
                total += 1
                if a > 8 && (r < 244 || g < 244 || b < 244) {
                    nonWhite += 1
                }
            }
        }
        // A page is blank unless a little of that sample grid is actually ink.
        return total == 0 || Double(nonWhite) / Double(total) < 0.004
    }
}
#endif
