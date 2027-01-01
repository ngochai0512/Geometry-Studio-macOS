// Event monitors, keyboard handling and the command palette contents.

import SwiftUI
import AppKit
import Combine

extension ContentView {

    /// Installs the local scroll-wheel monitor: Command zooms 1.06 or 0.94 per
    /// notch, Shift pans horizontally and plain scrolling pans both axes. Events
    /// pass through when the pointer is off the canvas.
    func installScrollMonitor() {
        guard scrollMonitor == nil else {
            return
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard model.isPointerOverCanvas else {
                return event
            }
            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY
            if event.modifierFlags.contains(.command) {
                model.zoom(by: dy > 0 ? 1.06 : 0.94)
            } else if event.modifierFlags.contains(.shift) {
                model.pan(dx: dy, dy: 0)
            } else {
                model.pan(dx: dx, dy: -dy)
            }
            return nil
        }
    }

    /// Installs the local key monitor for the canvas shortcuts: tool letters switch
    /// tools, Return closes a polygon draft, arrows nudge or pan, and Space pans
    /// while held. Text fields, sheets and command shortcuts keep their behaviour.
    func installKeyMonitor() {
        guard keyMonitor == nil else {
            return
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            // Ignore keys aimed at another window.
            guard let window = NSApp.keyWindow, event.window === window else {
                return event
            }
            // Releasing Space ends canvas panning.
            if event.type == .keyUp {
                if event.keyCode == 49 {
                    model.spacePanning = false
                }
                return event
            }
            // Leave keys alone in panels, Settings, text fields, sheets and shortcuts.
            if window is NSPanel {
                return event
            }
            if window.identifier?.rawValue.contains("Settings") == true {
                return event
            }
            if window.firstResponder is NSTextView {
                return event
            }
            if window.sheetParent != nil {
                return event
            }
            // In presentation, Escape exits and the arrows page between sketches.
            if model.presentationMode {
                switch event.keyCode {
                case 53:
                    model.presentationMode = false
                case 123:
                    cycleSketchWindow(by: -1)
                case 124:
                    cycleSketchWindow(by: 1)
                default:
                    return event
                }
                return nil
            }
            // A configured tool shortcut switches tools; exact modifiers must
            // match so ordinary typing and command shortcuts stay untouched.
            let toolBindings = AppPreferences.toolKeyBindings()
            if let tool = SketchTool.allCases.first(where: { tool in
                toolBindings[tool]?.matches(event) == true
            }) {
                model.tool = tool
                return nil
            }
            if !event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
                return event
            }
            // Hold Space to pan.
            if event.keyCode == 49 {
                model.spacePanning = true
                return nil
            }
            // Pan with the Pan tool or while Space is held; otherwise nudge
            // the selection by 1 point on screen, or 10 with Shift.
            if [123, 124, 125, 126].contains(event.keyCode) {
                if model.tool == .pan || model.spacePanning {
                    let step = event.modifierFlags.contains(.shift) ? 40.0 : 10.0
                    switch event.keyCode {
                    case 123:
                        model.pan(dx: -step, dy: 0)
                    case 124:
                        model.pan(dx: step, dy: 0)
                    case 125:
                        model.pan(dx: 0, dy: step)
                    default:
                        model.pan(dx: 0, dy: -step)
                    }
                    return nil
                }
                guard !model.selection.isEmpty else {
                    return event
                }
                let step = (event.modifierFlags.contains(.shift) ? 10.0 : 1.0)
                    / model.settings.scale
                let dx: Double
                let dy: Double
                switch event.keyCode {
                case 123:
                    dx = -step
                    dy = 0
                case 124:
                    dx = step
                    dy = 0
                case 125:
                    dx = 0
                    dy = -step
                default:
                    dx = 0
                    dy = step
                }
                model.nudgeSelection(by: Vec2(dx, dy))
                return nil
            }
            // Return closes the polygon draft early.
            if event.keyCode == 36 || event.keyCode == 76 {
                guard model.tool == .polygon, !model.draft.isEmpty else {
                    return event
                }
                model.finishPolygon()
                return nil
            }
            return event
        }
    }

    /// Palette rows built from the shared command tables, grouped in the
    /// palette's category order. Recents are tracked by the stable command id.
    var paletteCommands: [PaletteCommand] {
        var commands: [PaletteCommand] = []
        for category in CommandCategory.allCases {
            let shared = SketchCommand.commands(in: category).filter { command in
                command != .scriptView || scriptingEnabled
            }
            commands.append(contentsOf: shared.map { $0.paletteCommand(for: model) })
            if category == .construct {
                commands.append(contentsOf: ConstructCommand.allCases.map {
                    $0.paletteCommand(for: model)
                })
            }
            if category == .measure {
                commands.append(contentsOf: MeasureKind.allCases.map { kind in
                    PaletteCommand(id: "measure.\(kind.rawValue)",
                                   title: kind.title,
                                   category: category.title,
                                   symbol: kind.symbol,
                                   isEnabled: model.canMeasure(kind)) {
                        model.measure(kind)
                    }
                })
            }
        }
        return commands
    }

    /// Moves to the previous or next sketch window for presentation paging,
    /// skipping panels, sheets and Settings and wrapping at either end.
    func cycleSketchWindow(by offset: Int) {
        let windows = NSApp.orderedWindows.filter { window in
            window.isVisible
                && !(window is NSPanel)
                && window.sheetParent == nil
                && window.parent == nil
                && window.identifier?.rawValue.contains("Settings") != true
        }
        guard windows.count > 1, let current = NSApp.keyWindow,
              let index = windows.firstIndex(of: current) else {
            return
        }
        let next = (index + offset + windows.count) % windows.count
        windows[next].makeKeyAndOrderFront(nil)
    }
}

#Preview("Input") {
    ContentView(model: SketchModel.sample())
        .frame(width: 1100, height: 760)
}
