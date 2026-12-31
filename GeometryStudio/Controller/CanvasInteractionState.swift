// Canvas interaction state shared by the canvas view and its gestures.

import Foundation
import Observation

/// Which transform handle a canvas drag is acting on.
enum SelectionHandleKind: Hashable {
    case rotate
    case scale(corner: Int)
}

/// Pointer, drag, marquee, hover and transform-handle state for one canvas.
/// The view owns one instance; gesture code mutates it without storing dozens
/// of separate `@State` values.
@Observable
final class CanvasInteractionState {
    var dragStartScreen: CGPoint?
    var panStartCenter: Vec2 = .zero
    var isPanning: Bool = false
    var dragPointID: UUID?
    var dragObjectID: UUID?
    var dragObjectBasePositions: [UUID: Vec2] = [:]
    var dragObjectStartWorld: Vec2 = .zero
    var lastMoveSnap: Vec2?
    var dragLabelID: UUID?
    var dragLabelBaseOffset: Vec2 = .zero
    var dragLabelBasePosition: Vec2 = .zero
    var dragLabelIsCaption: Bool = false
    var dragCheckpointed: Bool = false
    var didMove: Bool = false
    var pressHitID: UUID?
    var pressStartedAt: Date = .distantPast
    var holdReached: Bool = false
    var holdSelectionDone: Bool = false
    var lastSnapWorld: Vec2?
    var lastRotationDetent: Int?
    var marqueeStart: CGPoint?
    var marqueeCurrent: CGPoint?
    var magnifyBase: Double?
    var lastClickAt: Date = .distantPast
    var dragPreviewStart: Vec2?
    var dragPreviewCurrent: Vec2?
    var hoveredObjectID: UUID?
    var dragNeedsHold: Bool = false
    var hudScreen: CGPoint?
    var selectionHandle: SelectionHandleKind?
    var handleBasePositions: [UUID: Vec2] = [:]
    var handleCenter: Vec2 = .zero
    var handleStartVector: Vec2 = .zero

    /// Creates empty interaction state for a canvas.
    init() {}
}
