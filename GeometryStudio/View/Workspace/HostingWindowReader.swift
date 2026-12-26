// Reports the NSWindow that hosts a SwiftUI view, for event monitors.

import AppKit
import SwiftUI

/// A zero-size view whose callback receives the window hosting it. Event
/// monitors use it to ignore keys aimed at other windows of the app.
struct HostingWindowReader: NSViewRepresentable {
    /// Called with the hosting window when the view moves into one (or with nil
    /// when it leaves).
    var onWindowChange: @MainActor (NSWindow?) -> Void

    /// Builds the reporting view and hands it the callback.
    func makeNSView(context: Context) -> WindowReportingView {
        let view = WindowReportingView()
        view.onWindowChange = onWindowChange
        return view
    }

    /// Keeps the callback current across view updates.
    func updateNSView(_ view: WindowReportingView, context: Context) {
        view.onWindowChange = onWindowChange
    }
}

/// The AppKit view behind `HostingWindowReader`.
final class WindowReportingView: NSView {
    /// Receives the window whenever the view is attached to or detached from one.
    var onWindowChange: (@MainActor (NSWindow?) -> Void)?

    /// Reports the window the view now belongs to.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}

#Preview("Hosting window reader") {
    Text("Window reader")
        .padding()
        .background {
            HostingWindowReader { _ in }
        }
}
