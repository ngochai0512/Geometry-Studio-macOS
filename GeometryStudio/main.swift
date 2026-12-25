// Launch path: the document app, or the headless debug runners.

import AppKit
import Foundation

// A normal launch opens the sketch window. In a debug build only, two headless
// flags exist: --screenshot draws the window without taking focus, saves a PNG
// and exits; --stress times evaluation of a synthetic sketch and exits.
// Release builds carry neither path.
#if DEBUG
let arguments = CommandLine.arguments
if let flag = arguments.firstIndex(of: "--screenshot"),
   arguments.index(after: flag) < arguments.endIndex {
    let output = arguments[arguments.index(after: flag)]
    // An optional `--scene <name>` selects which interface surface to render;
    // the default is the main sketch view.
    var scene = ScreenshotScene.main.rawValue
    if let sceneFlag = arguments.firstIndex(of: "--scene"),
       arguments.index(after: sceneFlag) < arguments.endIndex {
        scene = arguments[arguments.index(after: sceneFlag)]
    }
    MainActor.assumeIsolated {
        ScreenshotRunner.run(outputPath: output, sceneName: scene)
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
