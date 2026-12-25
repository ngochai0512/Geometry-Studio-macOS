// Headless render path used by --screenshot.

#if DEBUG
import AppKit
import SwiftUI

/// The interface scenes the debug screenshot runner can render. Each one
/// exercises a different surface of the app, so a visual regression in the
/// inspector, dark mode, help window or settings is caught by the same check.
enum ScreenshotScene: String, CaseIterable {
    case main
    case dark
    case selected
    case help
    case settings

    /// The rendered size of the scene: the document scenes use the standard
    /// check size, while the standalone windows use their own proportions.
    var size: CGSize {
        switch self {
        case .main, .dark, .selected:
            return CGSize(width: 1280, height: 820)
        case .help:
            return CGSize(width: 1100, height: 760)
        case .settings:
            // The compact Settings pane (500 pt wide) plus room for its tab bar.
            return CGSize(width: 500, height: 540)
        }
    }

    /// The color scheme the scene renders in.
    var colorScheme: ColorScheme {
        switch self {
        case .dark:
            return .dark
        default:
            return .light
        }
    }
}

enum ScreenshotRunner {
    /// Renders one interface scene headlessly and writes it to `outputPath`.
    /// Runs a borderless, non-activating window sized to the scene for 120
    /// frames at 60 Hz, captures it, quits, and reports a failed write on
    /// stderr. An unknown `sceneName` lists the valid scenes and exits with 2.
    @MainActor
    static func run(outputPath: String, sceneName: String = ScreenshotScene.main.rawValue) {
        guard let scene = ScreenshotScene(rawValue: sceneName) else {
            let names = ScreenshotScene.allCases.map(\.rawValue).joined(separator: ", ")
            fputs("Unknown screenshot scene '\(sceneName)'. Available scenes: \(names).\n", stderr)
            exit(2)
        }
        // Run as an accessory so the check never steals focus.
        NSApplication.shared.setActivationPolicy(.accessory)

        // Build and settle everything in one main-actor task. A Timer block is a
        // non-isolated @Sendable closure, so under Swift 6's region checks it
        // cannot touch the window, the hosted view or the SwiftUI content; a
        // main-actor task keeps all three in the main-actor region.
        Task { @MainActor in
            let size = scene.size
            let width = size.width
            let height = size.height
            let rootView = makeContent(for: scene, size: size)

            // Host the view in a borderless window that takes no input.
            let hosting = NSHostingView(rootView: rootView)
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

            let saved = capture(window: window, hosting: hosting, fallbackContent: rootView,
                                width: width, height: height, path: outputPath)
            if !saved {
                fputs("Could not save the screenshot to \(outputPath)\n", stderr)
            }
            NSApplication.shared.terminate(nil)
        }

        NSApplication.shared.run()
    }

    /// Builds the root view for one scene at the given size: the sample sketch
    /// in light, dark or with a segment selected, or the Help and Settings
    /// windows.
    @MainActor
    private static func makeContent(for scene: ScreenshotScene, size: CGSize) -> AnyView {
        let scheme = scene.colorScheme
        switch scene {
        case .main, .dark:
            return AnyView(
                ContentView(model: SketchModel.sample(), presentsOnboarding: false)
                    .frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, scheme)
            )
        case .selected:
            let model = SketchModel.sample()
            if let segment = model.objects.first(where: { object in
                if case .segment = object.kind {
                    return true
                }
                return false
            }) {
                model.select(segment.id)
            }
            return AnyView(
                ContentView(model: model, presentsOnboarding: false)
                    .frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, scheme)
            )
        case .help:
            return AnyView(
                HelpView()
                    .frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, scheme)
            )
        case .settings:
            return AnyView(
                SettingsView()
                    .frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, scheme)
            )
        }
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
