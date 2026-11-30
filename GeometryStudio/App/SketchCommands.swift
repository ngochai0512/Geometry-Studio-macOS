// Menu bar commands for editing, constructing, measuring and viewing.

import AppKit
import SwiftUI

struct SketchCommands: Commands {
    @FocusedValue(\.sketchModel) private var model

    private var isEditingText: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else {
            return false
        }
        return responder is NSTextView
    }

    /// Text fields keep the native clipboard; the canvas gets the object
    /// clipboard. A menu item is built once, so this reads the live responder.
    private func forwardToText(_ selector: Selector, or action: @escaping () -> Void) {
        if isEditingText, NSApp.sendAction(selector, to: nil, from: nil) {
            return
        }
        action()
    }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Geometry Studio") { model?.showAbout = true }
        }

        CommandGroup(replacing: .pasteboard) {
            Button("Cut") {
                forwardToText(#selector(NSText.cut(_:))) { model?.cutSelection() }
            }
            .keyboardShortcut("x", modifiers: .command)
            .disabled(model?.selection.isEmpty != false && !isEditingText)

            Button("Copy") {
                forwardToText(#selector(NSText.copy(_:))) { model?.copySelection() }
            }
            .keyboardShortcut("c", modifiers: .command)
            .disabled(model?.selection.isEmpty != false && !isEditingText)

            Button("Paste") {
                forwardToText(#selector(NSText.paste(_:))) { model?.pasteObjects() }
            }
            .keyboardShortcut("v", modifiers: .command)
            .disabled(model?.canPasteObjects != true && !isEditingText)

            Button("Paste in Place") { model?.pasteObjects(inPlace: true) }
                .keyboardShortcut("v", modifiers: [.command, .shift])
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

            Button("Duplicate") { model?.duplicateSelection() }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(model?.selection.isEmpty != false)

            Button("Undo History…") {
                NotificationCenter.default.post(name: .openUndoHistory, object: nil)
            }
            .keyboardShortcut("z", modifiers: [.command, .option])
            .disabled(model == nil)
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
            Button("Midpoint") { model?.constructMidpoint() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(model == nil || model?.canConstructMidpoint != true)
            Button("Perpendicular Line") { model?.constructPerpendicular() }
                .disabled(model == nil || model?.canConstructPerpendicular != true)
            Button("Parallel Line") { model?.constructParallel() }
                .disabled(model == nil || model?.canConstructParallel != true)
            Button("Angle Bisector") { model?.constructBisector() }
                .disabled(model == nil || model?.canConstructBisector != true)
            Button("Intersection") { model?.constructIntersection() }
                .disabled(model == nil || model?.canConstructIntersection != true)
            Divider()
            Button("Segment") { model?.constructSegment() }
                .disabled(model == nil || model?.canConstructSegment != true)
            Button("Circle by Center + Point") { model?.constructCircle() }
                .disabled(model == nil || model?.canConstructCircle != true)
            Button("Circle by Center + Radius…") {
                NotificationCenter.default.post(name: .openCircleRadius, object: nil)
            }
            .disabled(model == nil || model?.canConstructCircleRadius != true)
            Button("Arc on Circle") { model?.constructArcOnCircle() }
                .disabled(model == nil || model?.canConstructArcOnCircle != true)
            Button("Arc Through 3 Points") { model?.constructArcThroughPoints() }
                .disabled(model == nil || model?.canConstructArcThroughPoints != true)
            Button("Polygon Interior") { model?.constructPolygon() }
                .disabled(model == nil || model?.canConstructPolygon != true)
            Button("Point on Object") { model?.constructPointOnPath() }
                .disabled(model == nil || model?.canConstructPointOnPath != true)
            Divider()
            Button("Perpendicular Bisector") { model?.constructPerpendicularBisector() }
                .disabled(model == nil || model?.canConstructPerpendicularBisector != true)
            Button("Tangents") { model?.constructTangents() }
                .disabled(model == nil || model?.canConstructTangents != true)
            Button("Radical Axis") { model?.constructRadicalAxis() }
                .disabled(model == nil || model?.canConstructRadicalAxis != true)
            Button("Vector") { model?.constructVector() }
                .disabled(model == nil || model?.canConstructVector != true)
            Button("Vector Sum") { model?.constructVectorSum(subtract: false) }
                .disabled(model == nil || model?.canConstructVectorSum != true)
            Button("Vector Difference") { model?.constructVectorSum(subtract: true) }
                .disabled(model == nil || model?.canConstructVectorSum != true)
            Button("Parameter") { model?.addParameter() }
                .disabled(model == nil)
            Menu("Coordinate System") {
                Button("Cartesian") { model?.constructCoordinateSystem(.cartesian) }
                Button("Polar") { model?.constructCoordinateSystem(.polar) }
            }
            .disabled(model == nil)
            Divider()
            Button("Locus from Selection") { model?.constructLocus() }
                .disabled(model == nil || model?.canConstructLocus != true)
            Button("Add Caption") {
                NotificationCenter.default.post(name: .openTextAnnotation, object: nil)
            }
            .disabled(model == nil)
            Divider()
            Button("Construction Protocol…") {
                NotificationCenter.default.post(name: .openProtocol, object: nil)
            }
            .disabled(model == nil)
        }

        CommandMenu("Measure") {
            Button("Distance") { model?.measure(.distance) }
                .disabled(model == nil || model?.canMeasure(.distance) != true)
            Button("Length") { model?.measure(.length) }
                .disabled(model == nil || model?.canMeasure(.length) != true)
            Button("Perimeter") { model?.measure(.perimeter) }
                .disabled(model == nil || model?.canMeasure(.perimeter) != true)
            Button("Circumference") { model?.measure(.circumference) }
                .disabled(model == nil || model?.canMeasure(.circumference) != true)
            Button("Angle") { model?.measure(.angle) }
                .disabled(model == nil || model?.canMeasure(.angle) != true)
            Button("Arc Angle") { model?.measure(.arcAngle) }
                .disabled(model == nil || model?.canMeasure(.arcAngle) != true)
            Button("Arc Length") { model?.measure(.arcLength) }
                .disabled(model == nil || model?.canMeasure(.arcLength) != true)
            Button("Area") { model?.measure(.area) }
                .disabled(model == nil || model?.canMeasure(.area) != true)
            Button("Radius") { model?.measure(.radius) }
                .disabled(model == nil || model?.canMeasure(.radius) != true)
            Button("Ratio") { model?.measure(.ratio) }
                .disabled(model == nil || model?.canMeasure(.ratio) != true)
            Divider()
            Button("Coordinates") { model?.measure(.coordinates) }
                .disabled(model == nil || model?.canMeasure(.coordinates) != true)
            Button("Abscissa") { model?.measure(.abscissa) }
                .disabled(model == nil || model?.canMeasure(.abscissa) != true)
            Button("Ordinate") { model?.measure(.ordinate) }
                .disabled(model == nil || model?.canMeasure(.ordinate) != true)
            Button("Polar Distance") { model?.measure(.polarDistance) }
                .disabled(model == nil || model?.canMeasure(.polarDistance) != true)
            Button("Polar Direction") { model?.measure(.polarDirection) }
                .disabled(model == nil || model?.canMeasure(.polarDirection) != true)
            Button("Coordinate Distance") { model?.measure(.coordinateDistance) }
                .disabled(model == nil || model?.canMeasure(.coordinateDistance) != true)
            Button("Equation") { model?.measure(.equation) }
                .disabled(model == nil || model?.canMeasure(.equation) != true)
            Button("Slope") { model?.measure(.slope) }
                .disabled(model == nil || model?.canMeasure(.slope) != true)
            Divider()
            Button("Measure All") { model?.measureAll() }
                .disabled(model == nil || model?.canMeasureSelection != true)
            Divider()
            Button("Calculate…") {
                NotificationCenter.default.post(name: .openCalculation, object: nil)
            }
            .disabled(model == nil)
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
        }

        CommandMenu("Graph") {
            Button(model?.settings.grid == true ? "Hide Grid" : "Show Grid") {
                model?.settings.grid.toggle()
            }
            .disabled(model == nil)
            Button(model?.settings.axes == true ? "Hide Axes" : "Show Axes") {
                model?.settings.axes.toggle()
            }
            .disabled(model == nil)
            Button(model?.settings.snapToPoints == true ? "Turn Point Snapping Off" : "Snap to Points") {
                model?.settings.snapToPoints.toggle()
            }
            .disabled(model == nil)
            Button(model?.settings.snap == true ? "Turn Snapping Off" : "Snap Points to Grid") {
                model?.settings.snap.toggle()
            }
            .disabled(model == nil)
            Divider()
            Button("Plot Function…") {
                NotificationCenter.default.post(name: .openFunction, object: nil)
            }
            .disabled(model == nil)
            Button("Plot Derivative") { model?.addDerivativePlot() }
                .disabled(model == nil || model?.canPlotFromFunction != true)
            Button("Shade Integral") { model?.addIntegralPlot() }
                .disabled(model == nil || model?.canPlotFromFunction != true)
            Button("Tangent at x") { model?.addTangentAt() }
                .disabled(model == nil || model?.canPlotFromFunction != true)
            Button("Value Table") { model?.addValueTable() }
                .disabled(model == nil || model?.canPlotFromFunction != true)
            Button("Find Roots") { model?.findFunctionRoots() }
                .disabled(model == nil || model?.canPlotFromFunction != true)
            Button("Find Intersections") { model?.findFunctionIntersections() }
                .disabled(model == nil || model?.canPlotFromFunction != true)
        }

        CommandMenu("View") {
            Button("Zoom In") { model?.zoom(by: 1.19) }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(model == nil)
            Button("Zoom Out") { model?.zoom(by: 0.84) }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(model == nil)
            Button("Actual Size") { model?.setZoom(SketchMetrics.pixelsPerCentimetre) }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(model == nil)
            Button("Fit Sketch") {
                if let model {
                    model.fitCanvas(size: model.canvasSize)
                }
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            .disabled(model == nil)
            Button("Zoom to Selection") {
                if let model {
                    model.zoomToSelection(size: model.canvasSize)
                }
            }
            .keyboardShortcut("0", modifiers: [.command, .shift])
            .disabled(model?.selection.isEmpty != false)
            Divider()
            Toggle("Show Labels", isOn: Binding(
                get: { model?.settings.showLabels ?? true },
                set: { model?.settings.showLabels = $0 }
            ))
            .disabled(model == nil)
            Divider()
            Button("Hide Selected") { model?.hideSelection() }
                .disabled(model?.selection.isEmpty != false)
            Button("Show All Hidden") { model?.showAll() }
                .disabled(model == nil)
            Divider()
            Button(model?.animationPointID == nil ? "Animate" : "Pause Animation") {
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
            Button("Trace Selection") { model?.toggleTrace() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(model == nil)
            Button("Erase Traces") { model?.eraseTraces() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(model == nil)
            Divider()
            Button(model?.inspectorVisible == true ? "Hide Inspector" : "Show Inspector") {
                model?.inspectorVisible.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(model == nil)
            Divider()
            Button(model?.presentationMode == true ? "Exit Presentation" : "Enter Presentation") {
                model?.presentationMode.toggle()
            }
            .keyboardShortcut(.return, modifiers: [.command, .option])
            .disabled(model == nil)
            Divider()
            Button("Command Palette…") {
                NotificationCenter.default.post(name: .openCommandPalette, object: nil)
            }
            .keyboardShortcut("k", modifiers: .command)
            .disabled(model == nil)
        }

        CommandGroup(replacing: .help) {
            Button("Geometry Studio Tips") {
                NotificationCenter.default.post(name: .openTips, object: nil)
            }
        }
    }
}
