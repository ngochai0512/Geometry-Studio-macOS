// AppKit support views behind the script editor: scroll sizing, Control-Space
// triggering and window tracking.

import AppKit

/// A scroll view that keeps the text view filling the visible width and at
/// least the visible height.
final class ScriptEditorScrollView: NSScrollView {
    override func tile() {
        super.tile()
        guard let textView = documentView as? NSTextView else {
            return
        }
        let content = contentSize
        guard content.width > 0 else {
            return
        }
        let height = max(content.height, textView.frame.height)
        if abs(textView.frame.width - content.width) > 0.5
            || abs(textView.frame.height - height) > 0.5 {
            textView.frame = NSRect(x: 0, y: 0, width: content.width, height: height)
        }
    }
}

/// The text view that reports Control-Space and window changes to the editor
/// coordinator.
@MainActor
final class ScriptCompletionTextView: NSTextView {
    var onTriggerCompletion: (() -> Void)?
    var onWindowChange: (() -> Void)?
    var onResignKey: (() -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(
            self,
            name: NSWindow.didResignKeyNotification,
            object: nil
        )
        if let window {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidResignKey),
                name: NSWindow.didResignKeyNotification,
                object: window
            )
        }
        onWindowChange?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49, event.modifierFlags.contains(.control) {
            onTriggerCompletion?()
            return
        }
        super.keyDown(with: event)
    }

    @objc private func windowDidResignKey() {
        onResignKey?()
    }
}
