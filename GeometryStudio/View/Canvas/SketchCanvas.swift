// Canvas state, body and pointer hover.

import SwiftUI
import AppKit

struct SketchCanvas: View {
    let model: SketchModel
    var onTextAt: (Vec2) -> Void
    /// Printing renders a clean white page instead of the screen tint.
    var printing: Bool = false
    /// Offscreen renderers and tests turn off the AppKit right-click overlay.
    var tracksPointer: Bool = true

    @State var interaction = CanvasInteractionState()

    @Environment(\.displayScale) var displayScale
    @State var editingLabelID: UUID?
    @State var labelDraft = ""
    @State var editingCoordinateID: UUID?
    @State var coordinateDraftX = ""
    @State var coordinateDraftY = ""
    @FocusState var coordinateFieldFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    /// A press on an unselected object waits this long before it drags, so the
    /// click can select instead. Already-selected geometry drags immediately.
    let holdToDragDelay: TimeInterval = 0.16

    /// Printing always uses the paper palette, so a dark-canvas sketch does
    /// not print light ink on a white page.
    var palette: CanvasPalette {
        printing ? model.settings.paperPalette
            : model.settings.palette(systemDark: colorScheme == .dark)
    }
    var ink: Color {
        palette.ink.color
    }
    var secondaryInk: Color {
        palette.secondaryInk.color
    }
    var accent: Color {
        Color.accentColor
    }

    /// The Canvas closure draws outside the body's observation scope, so read its
    /// inputs here and capture them in the renderer to tie redraws to model
    /// changes. SwiftUI otherwise re-evaluates this body but keeps the cached
    /// Canvas renderer when the captured inputs are unchanged. Hover is a drawing
    /// input only while a draft is being placed or the point tool previews its
    /// snap. The viewport revision ties redraws to pan and zoom, which live outside
    /// the document so the rest of the window does not observe them.
    private var observedDrawingState: (
        SketchDocument,
        [UUID],
        [UUID],
        Vec2?,
        Set<UUID>,
        [UUID: [Vec2]],
        SketchTool,
        [SmartGuide],
        UUID?,
        Double,
        Int
    ) {
        let hover = (model.draft.isEmpty && model.tool != .point) ? nil : model.hoverWorld
        return (model.document, model.selection, model.draft, hover,
                model.tracedIDs, model.tracePaths, model.tool, model.smartGuides,
                hoveredObjectID, model.verticalScale, model.viewportRevision)
    }

    var body: some View {
        let drawingInputs = observedDrawingState
        GeometryReader { geo in
            Canvas { context, size in
                _ = drawingInputs
                draw(context: &context, size: size)
            }
            .background {
                if printing {
                    Color.white
                } else {
                    model.settings.displayBackground(systemDark: colorScheme == .dark).color
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(size: geo.size))
            .overlay {
                if !printing, tracksPointer {
                    CanvasRightClickTracker(model: model,
                                            onRightClick: { id in
                                                showObjectMenu(for: id)
                                            })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topLeading) {
                canvasOverlay(size: geo.size)
            }
            .simultaneousGesture(magnification(size: geo.size))
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    let entered = !model.isPointerOverCanvas
                    if entered {
                        model.isPointerOverCanvas = true
                    }
                    model.lastPointerScreen = point
                    let world = model.worldPoint(point, size: geo.size)
                    if model.hoverWorld != world {
                        model.hoverWorld = world
                    }
                    model.lastPointerWorld = world
                    // A click-built draft and the point tool preview their snap
                    // from the hover world, so that is where it is felt. Drag-built
                    // drafts play the same haptic from the drag handler.
                    if model.tool == .point || !model.draft.isEmpty, dragPreviewStart == nil {
                        let preview = draftSnap(at: world, anchor: model.draftAnchor)
                        if preview.point.distance(to: world) > 1e-6,
                           lastSnapWorld != preview.point {
                            lastSnapWorld = preview.point
                            playSnapHaptic(preview.guides)
                        }
                    }
                    if dragStartScreen == nil {
                        let previousHover = hoveredObjectID
                        // The pan tool never highlights or grabs objects on
                        // hover, so skip hit testing while it is armed: moving
                        // around the canvas then costs no hit-test work.
                        if model.tool == .pan || model.spacePanning {
                            if hoveredObjectID != nil {
                                hoveredObjectID = nil
                            }
                        } else {
                            let tolerance = 9 / model.settings.scale
                            let hit = model.hitTestLabel(world, tolerance: tolerance)
                                ?? model.hitTest(world, tolerance: tolerance)
                            if hoveredObjectID != hit {
                                hoveredObjectID = hit
                            }
                        }
                        if entered || previousHover != hoveredObjectID {
                            updateCursor(for: hoveredObjectID)
                        }
                    }
                case .ended:
                    lastSnapWorld = nil
                    model.lastPointerScreen = nil
                    if model.isPointerOverCanvas {
                        model.isPointerOverCanvas = false
                    }
                    if model.hoverWorld != nil {
                        model.hoverWorld = nil
                    }
                    if hoveredObjectID != nil {
                        hoveredObjectID = nil
                    }
                    if !isPanning {
                        NSCursor.arrow.set()
                    }
                }
            }
            .onChange(of: model.tool) { _, _ in
                if !isPanning {
                    updateCursor(for: hoveredObjectID)
                }
            }
            .onChange(of: model.spacePanning) { _, _ in
                if !isPanning {
                    updateCursor(for: hoveredObjectID)
                }
            }
            .onDisappear {
                NSCursor.arrow.set()
            }
            .onAppear {
                model.canvasSize = geo.size
            }
            .onChange(of: geo.size) { _, newSize in
                if model.canvasSize != newSize {
                    model.canvasSize = newSize
                }
            }
            .accessibilityLabel("Geometry canvas")
            .accessibilityChildren {
                CanvasAccessibilityChildren(model: model)
            }
        }
    }
}

/// The canvas's VoiceOver children: one element per visible object. A separate
/// view, so pointer hover, which redraws the canvas, does not rebuild every
/// accessibility value. All text for the children is built in one pass with one
/// evaluator, instead of constructing an evaluator for each object's value.
private struct CanvasAccessibilityChildren: View {
    let model: SketchModel

    /// Everything VoiceOver needs for one object, prepared up front.
    private struct Item: Identifiable {
        let id: UUID
        let name: String
        let spokenName: String
        let value: String
    }

    var body: some View {
        ForEach(items) { item in
            Text(verbatim: item.name)
                .accessibilityLabel(item.spokenName)
                .accessibilityValue(item.value)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    model.select(item.id)
                }
        }
    }

    /// Builds one item per visible object in a single pass: the display name and
    /// spoken name (plus the position for an unnamed free point, so several stay
    /// distinguishable), and the measurement text or construction definition.
    private var items: [Item] {
        var evaluator = model.evaluator()
        let unit = model.settings.lengthUnit
        return model.objects.filter(\.visible).map { object in
            let rawName = model.displayName(for: object)
            var spoken = rawName
            if case .freePoint = object.kind, object.label.isEmpty,
               let position = object.position {
                let x = GridMetrics.cleanNumber(position.x / unit.perUnit)
                let y = GridMetrics.cleanNumber(position.y / unit.perUnit)
                spoken = "\(rawName) at (\(x), \(y)) \(unit.short)"
            }
            let resultText = evaluator.evaluate(object.id).text
            let value: String
            if case .caption(let text) = object.kind {
                value = resultText ?? text
            } else if let resultText, !resultText.isEmpty {
                value = resultText
            } else {
                value = evaluator.definition(of: object.id)
            }
            return Item(id: object.id,
                        name: MathLabel.plainText(rawName),
                        spokenName: MathLabel.plainText(spoken),
                        value: MathLabel.plainText(value))
        }
    }
}

#Preview("Canvas") {
    SketchCanvas(model: SketchModel.sample(), onTextAt: { _ in })
        .frame(width: 860, height: 620)
}
