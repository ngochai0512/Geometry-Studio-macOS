// Tests for the debug screenshot runner's scene-name and output-path rules.

#if DEBUG
import Foundation
import Testing
@testable import GeometryStudio

@Suite("Screenshot runner")
struct ScreenshotTests {
    /// Verifies scene names resolve in request order with duplicates removed,
    /// `all` expands to every scene, no names selects the main scene, and an
    /// unknown name returns nil.
    @Test("scene names resolve to ordered unique scenes")
    func resolvesSceneNames() {
        #expect(ScreenshotRunner.resolvedScenes(for: []) == [.main])
        #expect(ScreenshotRunner.resolvedScenes(for: ["main"]) == [.main])
        #expect(ScreenshotRunner.resolvedScenes(for: ["main,dark"]) == [.main, .dark])
        #expect(ScreenshotRunner.resolvedScenes(for: ["dark", "dark,main"]) == [.dark, .main])
        #expect(ScreenshotRunner.resolvedScenes(for: ["all"]) == ScreenshotScene.allCases)
        #expect(ScreenshotRunner.resolvedScenes(for: ["selected,all"]) ==
            [.selected, .main, .dark, .help, .settings, .graph, .script])
        #expect(ScreenshotRunner.resolvedScenes(for: ["bogus"]) == nil)
        #expect(ScreenshotRunner.resolvedScenes(for: ["main, unknown"]) == nil)
    }

    /// Verifies one scene accepts any output path, while several scenes accept
    /// a directory path and reject a `.png` file path.
    @Test("multi-scene output requires a directory")
    func outputPathRules() {
        #expect(ScreenshotRunner.canWrite(1, to: "/tmp/geometry-studio.png"))
        #expect(ScreenshotRunner.canWrite(5, to: "/tmp/shots"))
        #expect(ScreenshotRunner.canWrite(5, to: "/tmp/shots/"))
        #expect(!ScreenshotRunner.canWrite(2, to: "/tmp/shots.png"))
        #expect(!ScreenshotRunner.canWrite(2, to: "/tmp/shots.PNG"))
    }
}
#endif
