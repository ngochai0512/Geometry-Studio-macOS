// Launch path: the document app, or the headless debug runners.

import AppKit
import Foundation

// A normal launch opens the sketch window. In a debug build only, two headless
// flags exist: --screenshot draws one or more scenes without taking focus,
// saves PNGs and exits; --stress times evaluation of a synthetic sketch and
// exits. Release builds carry neither path.
#if DEBUG
let arguments = CommandLine.arguments
if let flag = arguments.firstIndex(of: "--screenshot"),
   arguments.index(after: flag) < arguments.endIndex {
    let output = arguments[arguments.index(after: flag)]
    // Each `--scene <name>` selects one or more interface surfaces to render
    // (comma-separated, or `all` for every scene); none renders the main view.
    // More than one scene treats the output path as a directory. Scenes are
    // collected from the whole command line, so their order relative to
    // `--screenshot` does not matter.
    var scenes: [String] = []
    var index = arguments.startIndex
    while index < arguments.endIndex {
        if arguments[index] == "--scene",
           arguments.index(after: index) < arguments.endIndex {
            index = arguments.index(after: index)
            scenes.append(arguments[index])
        }
        index = arguments.index(after: index)
    }
    MainActor.assumeIsolated {
        ScreenshotRunner.run(outputPath: output, sceneNames: scenes)
    }
} else if let flag = arguments.firstIndex(of: "--stress") {
    var count = 10_000
    let valueIndex = arguments.index(after: flag)
    if valueIndex < arguments.endIndex, let value = Int(arguments[valueIndex]) {
        count = value
    }
    exit(StressRunner.run(objectCount: count))
} else {
    GeometryStudioApp.main()
}
#else
GeometryStudioApp.main()
#endif
