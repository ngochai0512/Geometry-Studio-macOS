// Menu bar commands for editing, constructing, measuring and viewing.

import AppKit
import SwiftUI

struct SketchCommands: Commands {
    @FocusedValue(\.sketchModel) private var model
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppPreferences.Keys.scriptingEnabled) private var scriptingEnabled = true
    @AppStorage(AppPreferences.Keys.scriptSuggestionsEnabled) private var suggestionsEnabled = true

    private var isEditingText: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else {
            return false
        }
        return responder is NSTextView
    }

    /// Routes a clipboard or selection command to the focused text field when one is
    /// editing, otherwise to the canvas model. Menu items are built once, so this reads the
    /// live first responder at click time.
    private func forwardToText(_ selector: Selector, or action: @escaping () -> Void) {
        // Text keeps the native clipboard behaviour when a field is focused.
        if isEditingText, NSApp.sendAction(selector, to: nil, from: nil) {
            return
        }
        action()
    }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            // The About window is its own scene, so it opens from any window,
            // including when no sketch is key.
            Button("About Geometry Studio") {
                openWindow(id: "about")
            }
        }

        CommandGroup(replacing: .pasteboard) {
            Button(SketchCommand.cut.title) {
                forwardToText(#selector(NSText.cut(_:))) { model?.cutSelection() }
            }
            .commandShortcut(.cut)
            .disabled(model?.selection.isEmpty != false && !isEditingText)

            Button(SketchCommand.copy.title) {
                forwardToText(#selector(NSText.copy(_:))) { model?.copySelection() }
            }
            .commandShortcut(.copy)
            .disabled(model?.selection.isEmpty != false && !isEditingText)

            Button(SketchCommand.paste.title) {
                forwardToText(#selector(NSText.paste(_:))) { model?.pasteObjects() }
            }
            .commandShortcut(.paste)
            .disabled(model?.canPasteObjects != true && !isEditingText)

            Button(SketchCommand.pasteInPlace.title) {
                model?.pasteObjects(inPlace: true)
            }
            .commandShortcut(.pasteInPlace)
            .disabled(model?.canPasteObjects != true)

            Divider()

            Button("Delete") {
                if isEditingText {
                    NSApp.sendAction(#selector(NSResponder.deleteBackward(_:)), to: nil, from: nil)
                } else {
                    model?.deleteSelection()
                }
            }
            .keyboardShortcut(.delete, modifiers: [])
            .disabled(model?.selection.isEmpty != false && !isEditingText)

            Button("Select All") {
                if isEditingText {
                    NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: nil)
                } else {
                    model?.selectAll()
                }
            }
            .keyboardShortcut("a", modifiers: .command)
            .disabled(model == nil)

            Divider()

            menuButton(.duplicate)
            menuButton(.group)
            menuButton(.ungroup)
            menuButton(.undoHistory)
        }

        CommandGroup(after: .saveItem) {
            Divider()
            Menu("Export") {
                ForEach(SketchExportFormat.allCases) { format in
                    Button("\(format.title)…") {
                        if let model {
                            SketchExporter.export(format, model: model)
                        }
                    }
                }
                Divider()
                Button("Export Again…") {
                    if let model {
                        SketchExporter.exportAgain(model: model)
                    }
                }
                .keyboardShortcut("e", modifiers: [.command, .option])
                .disabled(model == nil)
            }
            .disabled(model == nil)

            Button("Export GeoGebra…") {
                if let model {
                    SketchExporter.exportGeoGebra(model: model)
                }
            }
            .disabled(model == nil)
        }

        CommandGroup(replacing: .printItem) {
            Button("Print…") {
                if let model {
                    SketchPrinter.printSketch(model)
                }
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(model == nil)

            Button("Page Setup…") {
                SketchPrinter.runPageSetup()
            }
        }

        CommandMenu("Construct") {
            constructCommandMenu(for: model)
            Divider()
            Menu("Measure") {
                measureCommandMenu(for: model)
            }
            Menu("Graph") {
                graphCommands
            }
            Divider()
            menuButton(.addCaption)
        }

        CommandMenu("Tools") {
            menuButton(.customTools)
            if let tools = model?.customTools, !tools.isEmpty {
                Divider()
                ForEach(tools) { tool in
                    Button(tool.name) {
                        _ = model?.applyCustomTool(tool.id)
                    }
                    .disabled(model.map { !$0.canApplyCustomTool(tool) } ?? true)
                }
            }
        }

        CommandMenu("Transform") {
            Button("Mark Mirror") { model?.markMirror() }
                .disabled(model == nil)
            Button("Mark Center") { model?.markCenter() }
                .disabled(model == nil)
            Button("Mark Angle") { model?.markAngle() }
                .disabled(model == nil)
            Button("Mark Ratio") { model?.markRatio() }
                .disabled(model == nil)
            Button("Mark Vector") { model?.markVector() }
                .disabled(model == nil)
            Divider()
            Button("Reflect") { model?.reflectSelection() }
                .disabled(model == nil)
            Button("Rotate") { model?.rotateSelection() }
                .disabled(model == nil)
            Button("Dilate") { model?.dilateSelection() }
                .disabled(model == nil)
            Button("Translate") { model?.translateSelection() }
                .disabled(model == nil)
            Divider()
            Button("Clear Marks") { model?.clearMarks() }
                .disabled(model == nil)
            Divider()
            Menu("Animate") {
                animationCommands
            }
        }

        CommandGroup(after: .toolbar) {
            viewCommands
        }

        CommandGroup(replacing: .help) {
            Button(Strings.Help.windowTitle) {
                openWindow(id: "help")
            }
            .keyboardShortcut("?", modifiers: .command)
            Divider()
            Button(Strings.Help.tipsMenuTitle) {
                NotificationCenter.default.post(name: .openTips, object: model)
            }
        }
    }

    /// Graph commands: plot a function and its derivative, integral, tangent,
    /// value table, roots and intersections, grouped under Construct. Rows come
    /// from the shared command table so the palette and menu stay in step.
    @ViewBuilder
    private var graphCommands: some View {
        ForEach(SketchCommand.commands(in: .graph)) { command in
            menuButton(command)
        }
    }

    /// Animation and trace commands, grouped under Transform.
    @ViewBuilder
    private var animationCommands: some View {
        Button(model?.animationPointID == nil ? String(localized: "Animate") : String(localized: "Pause Animation")) {
            model?.toggleAnimation()
        }
        .keyboardShortcut("p", modifiers: [.command, .option])
        .disabled(model == nil)
        Button("Reverse Animation") { model?.reverseAnimation() }
            .disabled(model == nil)
        Menu("Animation Speed") {
            ForEach(AnimationMetrics.speedChoices, id: \.self) { speed in
                Button(AnimationMetrics.speedTitle(speed)) {
                    model?.animationSpeed = speed
                }
            }
        }
        .disabled(model == nil)
        Button("Step Animation") { model?.stepAnimation() }
            .disabled(model == nil || model?.animationPointID != nil
                      || model?.animatablePoint == nil)
        Divider()
        Button("Trace Selection") { model?.toggleTrace() }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .disabled(model == nil)
        Button("Erase Traces") { model?.eraseTraces() }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(model == nil)
    }

    /// Canvas, editing and window commands for the standard View menu. Zoom
    /// actions and Script View come from the shared command table; axes scale,
    /// snapping and presentation rows are menu-only controls.
    @ViewBuilder
    private var viewCommands: some View {
        menuButton(.zoomIn)
        menuButton(.zoomOut)
        menuButton(.actualSize)
        menuButton(.centerOrigin)
        menuButton(.fitSketch)
        menuButton(.zoomToSelection)
        Menu("Axes Scale") {
            ForEach(GridMetrics.verticalScaleChoices, id: \.self) { choice in
                Button {
                    model?.setVerticalScale(choice)
                } label: {
                    let title = choice == 1
                        ? String(localized: "Equalised (1×)")
                        : String(format: String(localized: "Vertical %@×"), choice.formatted())
                    if model?.verticalScale == choice {
                        Label {
                            Text(verbatim: title)
                        } icon: {
                            Image(systemName: "checkmark")
                        }
                    } else {
                        Text(verbatim: title)
                    }
                }
            }
        }
        .disabled(model == nil)
        Divider()
        Toggle("Show Grid", isOn: Binding(
            get: { model?.settings.grid ?? true },
            set: { model?.settings.grid = $0 }
        ))
        .disabled(model == nil)
        Toggle("Show Axes", isOn: Binding(
            get: { model?.settings.axes ?? true },
            set: { model?.settings.axes = $0 }
        ))
        .disabled(model == nil)
        Toggle("Show Labels", isOn: Binding(
            get: { model?.settings.showLabels ?? true },
            set: { model?.settings.showLabels = $0 }
        ))
        .disabled(model == nil)
        Menu("Snapping") {
            Toggle("Snap to Points", isOn: Binding(
                get: { model?.settings.snapToPoints ?? true },
                set: { model?.settings.snapToPoints = $0 }
            ))
            .disabled(model == nil)
            Toggle("Snap to Intersections", isOn: Binding(
                get: { model?.settings.snapToIntersections ?? true },
                set: { model?.settings.snapToIntersections = $0 }
            ))
            .disabled(model == nil)
            Toggle("Snap to Grid", isOn: Binding(
                get: { model?.settings.snap ?? false },
                set: { model?.settings.snap = $0 }
            ))
            .disabled(model == nil)
            Toggle("Smart Guides", isOn: Binding(
                get: { model?.settings.smartGuides ?? true },
                set: { model?.settings.smartGuides = $0 }
            ))
            .disabled(model == nil)
            Divider()
            Menu("Angle Snap") {
                ForEach(CanvasSettings.angleSnapChoices, id: \.self) { angle in
                    Button(angle == 0 ? String(localized: "Off") : "\(Int(angle))°") {
                        model?.settings.angleSnap = angle
                    }
                }
            }
            .disabled(model == nil)
        }
        .disabled(model == nil)
        Divider()
        Button("Hide Selected") { model?.hideSelection() }
            .disabled(model?.selection.isEmpty != false)
        Button("Show All Hidden") { model?.showAll() }
            .disabled(model == nil)
        Divider()
        Button(model?.inspectorVisible == true ? String(localized: "Hide Inspector") : String(localized: "Show Inspector")) {
            model?.inspectorVisible.toggle()
        }
        .commandShortcut(.toggleInspector)
        .disabled(model == nil)
        Divider()
        Button(model?.presentationMode == true ? String(localized: "Exit Presentation") : String(localized: "Enter Presentation")) {
            model?.presentationMode.toggle()
        }
        .keyboardShortcut(.return, modifiers: [.command, .option])
        .disabled(model == nil)
        Divider()
        Button("Command Palette…") {
            NotificationCenter.default.post(name: .openCommandPalette, object: model)
        }
        .keyboardShortcut("k", modifiers: .command)
        .disabled(model == nil)
        if scriptingEnabled {
            menuButton(.scriptView)
            if suggestionsEnabled {
                Button("Complete Script") {
                    _ = NSApp.sendAction(#selector(NSTextView.complete(_:)), to: nil, from: nil)
                }
                .keyboardShortcut(.escape, modifiers: .option)
            }
        }
        Divider()
        Button("Customize Toolbar…") {
            (NSApp.keyWindow ?? NSApp.mainWindow)?.runToolbarCustomizationPalette(nil)
        }
    }

    /// One menu item built from the shared table: title, shortcut, availability
    /// and action all come from the command, so the menu and palette agree.
    @MainActor
    private func menuButton(_ command: SketchCommand) -> some View {
        Button(command.title) {
            command.perform(on: model)
        }
        .commandShortcut(command)
        .disabled(!command.isAvailable(in: model))
    }
}

/// Applies a table command's shortcut to a menu item, or leaves it unmodified
/// when the command has no shortcut.
private extension View {
    @ViewBuilder
    func commandShortcut(_ command: SketchCommand) -> some View {
        if let shortcut = command.shortcut {
            keyboardShortcut(KeyEquivalent(shortcut.key), modifiers: shortcut.modifiers)
        } else {
            self
        }
    }
}
