// App scenes: document windows, new-document defaults and Settings.

import AppKit
import SwiftUI

/// Configures app-wide window and document launch behavior.
private final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Enables native window tabs before the first document window exists and
    /// stamps the launch time for the one-time file-picker prompt. Window
    /// restoration was already cleared in `main.swift` before scenes start.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        MainActor.assumeIsolated {
            LaunchReopen.beginLaunch()
        }
    }

    /// Keeps macOS from restoring the previous file window at launch, so the
    /// app starts with the Open picker instead of reopening an old sketch.
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        false
    }

    /// Clears recovery checkpoints on a normal exit. A checkpoint that survives
    /// into the next launch therefore means the previous run ended abnormally,
    /// and DocumentWorkspace offers it.
    func applicationWillTerminate(_ notification: Notification) {
        RecoveryStore.discardAll()
    }
}

struct GeometryStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        DocumentGroup { document in
            DocumentWorkspace(document: document)
        } makeDocument: { _, _ in
            let settings = AppPreferences.canvasSettings()
            let sketch: SketchDocument
            if let template = TemplateLibrary.pending {
                TemplateLibrary.pending = nil
                sketch = template.document(settings: settings)
            } else {
                sketch = SketchModel.blankDocument(settings: settings)
            }
            return SketchFileDocument(sketch: sketch)
        }
        .defaultSize(width: 1320, height: 860)
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .restorationBehavior(.disabled)
        .commands {
            SketchCommands()
        }

        Settings {
            SettingsView()
        }

        Window(Strings.Help.windowTitle, id: "help") {
            HelpView()
        }
        .defaultSize(width: 980, height: 680)
        .windowResizability(.contentMinSize)

        Window("About Geometry Studio", id: "about") {
            AboutView()
        }
        // Like the standard About panel: no title bar text, just the window
        // controls over the identity layout, sized to its content.
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}
