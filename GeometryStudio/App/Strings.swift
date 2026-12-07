// Localized programmatic copy: status messages and other strings used outside
// SwiftUI's literal lookup.

import Foundation

/// User-facing copy used by the model, controller and services rather than by a
/// view. Each value resolves through `String(localized:)`, so the String
/// Catalog can translate it; literal copy written in views stays in place as
/// catalog keys.
enum Strings {
    /// Status-bar messages set by model commands.
    enum Status {
        static var allHiddenObjectsVisible: String {
            String(localized: "All hidden objects are visible again")
        }
        static var angleBisectorCreated: String { String(localized: "Angle bisector created") }
        static var angleMarked: String { String(localized: "Angle marked") }
        static var animationPaused: String { String(localized: "Animation paused") }
        static var arcCreated: String { String(localized: "Arc created") }
        static var calculationAdded: String { String(localized: "Calculation added") }
        static var cancelled: String { String(localized: "Cancelled") }
        static var chooseADifferentSecondPoint: String {
            String(localized: "Choose a different second point")
        }
        static var chooseAValidInterval: String { String(localized: "Choose a valid interval") }
        static var chooseAValidStep: String { String(localized: "Choose a valid step") }
        static var chooseAValidX: String { String(localized: "Choose a valid x") }
        static var chooseDifferentPointsOnCircle: String {
            String(localized: "Choose two different points on the circle")
        }
        static var circleCreated: String { String(localized: "Circle created") }
        static var copyFailed: String { String(localized: "Could not copy the selection") }
        static var derivativePlotted: String { String(localized: "Derivative plotted") }
        static var enterPositiveRadius: String { String(localized: "Enter a radius greater than zero") }
        static var expressionUnreadable: String { String(localized: "That expression could not be read") }
        static var functionPlotted: String { String(localized: "Function plotted") }
        static var graphStyleUpdated: String { String(localized: "Graph style updated") }
        static var integralShaded: String { String(localized: "Integral shaded") }
        static var lockedObjectsCannotBeDeleted: String {
            String(localized: "Locked objects cannot be deleted")
        }
        static var lockedObjectsCannotBeHidden: String {
            String(localized: "Locked objects cannot be hidden")
        }
        static var locusConstructed: String { String(localized: "Locus constructed") }
        static var locusNeedsDriverAndTarget: String {
            String(localized: "A locus needs a point on a path plus the point it drives")
        }
        static var markACenterPointFirst: String { String(localized: "Mark a center point first") }
        static var markARatioFirst: String { String(localized: "Mark a ratio first") }
        static var markAVectorFirst: String { String(localized: "Mark a vector first") }
        static var markAnAngleFirst: String { String(localized: "Mark an angle first") }
        static var markMirrorOrSelectOne: String {
            String(localized: "Mark a mirror line, or select one with the other objects")
        }
        static var markedObjectsNeedLength: String {
            String(localized: "Both marked objects need a measurable length")
        }
        static var marksCleared: String { String(localized: "Marks cleared") }
        static var midpointCreated: String { String(localized: "Midpoint created") }
        static var nameTheToolFirst: String { String(localized: "Name the tool first") }
        static var noIntersectionInView: String { String(localized: "No intersection in view") }
        static var noIntersectionsFoundInTheVisibleRange: String {
            String(localized: "No intersections found in the visible range")
        }
        static var noMarksToClear: String { String(localized: "No marks to clear") }
        static var noMeasurableObjectsAreSelected: String {
            String(localized: "No measurable objects are selected")
        }
        static var noRootsFoundInTheVisibleRange: String {
            String(localized: "No roots found in the visible range")
        }
        static var nothingToPaste: String { String(localized: "There are no copied objects") }
        static var objectsHidden: String { String(localized: "Objects hidden") }
        static var parallelCreated: String { String(localized: "Parallel created") }
        static var perpendicularBisectorCreated: String {
            String(localized: "Perpendicular bisector created")
        }
        static var perpendicularCreated: String { String(localized: "Perpendicular created") }
        static var pointAttachedToThePath: String { String(localized: "Point attached to the path") }
        static var pointCreated: String { String(localized: "Point created") }
        static var polygonCreated: String { String(localized: "Polygon created") }
        static var polygonNeedsThreePoints: String {
            String(localized: "A polygon needs at least three points")
        }
        static var printingPreparationFailed: String {
            String(localized: "Could not prepare the sketch for printing")
        }
        static var radicalAxisCreated: String { String(localized: "Radical axis created") }
        static var segmentCreated: String { String(localized: "Segment created") }
        static var selectACenterPointFirst: String { String(localized: "Select a center point first") }
        static var selectAConstructionFirst: String { String(localized: "Select a construction first") }
        static var selectAGroupToUngroup: String { String(localized: "Select a group to ungroup") }
        static var selectAPathFirst: String { String(localized: "Select a path first") }
        static var selectAPointAndAStraightObject: String {
            String(localized: "Select a point and a straight object")
        }
        static var selectAPointOnAnObjectToAnimate: String {
            String(localized: "Select a point on an object to animate")
        }
        static var selectAPointOnAnObjectToStep: String {
            String(localized: "Select a point on an object to step")
        }
        static var selectAPointToMarkAsTheCenter: String {
            String(localized: "Select a point to mark as the center")
        }
        static var selectAStraightObjectToMarkAsTheMirror: String {
            String(localized: "Select a straight object to mark as the mirror")
        }
        static var selectATailAndAHeadPoint: String { String(localized: "Select a tail and a head point") }
        static var selectAnObjectToTrace: String { String(localized: "Select an object to trace") }
        static var selectBisectorPoints: String {
            String(localized: "Select three points, with the vertex in the middle")
        }
        static var selectAnglePoints: String {
            String(localized: "Select three points: first side, vertex, second side")
        }
        static var selectArcPointsInOrder: String {
            String(localized: "Select three points: start, through, end")
        }
        static var selectAtLeastThreePoints: String { String(localized: "Select at least three points") }
        static var selectAtLeastTwoPoints: String { String(localized: "Select at least two points") }
        static var selectCenterAndCirclePoint: String {
            String(localized: "Select a center point and a point on the circle")
        }
        static var selectCircleAndTwoPoints: String {
            String(localized: "Select a circle and two points on it")
        }
        static var selectObjectsToCopy: String { String(localized: "Select objects to copy") }
        static var selectObjectsToDilate: String {
            String(localized: "Select objects to dilate after marking the center and ratio")
        }
        static var selectObjectsToDuplicate: String { String(localized: "Select objects to duplicate") }
        static var selectObjectsToGroup: String { String(localized: "Select at least two objects to group") }
        static var selectObjectsToMeasure: String { String(localized: "Select objects to measure") }
        static var selectObjectsToReflect: String {
            String(localized: "Select objects to reflect as well as the mirror")
        }
        static var selectObjectsToRotate: String {
            String(localized: "Select objects to rotate after marking the center and angle")
        }
        static var selectObjectsToTranslate: String {
            String(localized: "Select objects to translate after marking the vector")
        }
        static var selectOrPlotAFunctionFirst: String { String(localized: "Select or plot a function first") }
        static var selectPathPointAndMeasurement: String {
            String(localized: "Select a point on a path and a measurement")
        }
        static var selectRatioLengths: String {
            String(localized: "Select the two objects whose lengths define the ratio")
        }
        static var selectTangentInputs: String {
            String(localized: "Select a point and a circle, or two circles")
        }
        static var selectTargetAfterDriver: String {
            String(localized: "Select the driven point after its driver")
        }
        static var selectTwoCircles: String { String(localized: "Select two circles") }
        static var selectTwoFunctionPlots: String { String(localized: "Select two function plots") }
        static var selectTwoPathsFirst: String { String(localized: "Select two paths first") }
        static var selectTwoPoints: String { String(localized: "Select two points") }
        static var selectTwoPointsOrASegmentFirst: String {
            String(localized: "Select two points or a segment first")
        }
        static var selectTwoVectors: String { String(localized: "Select two vectors") }
        static var selectVectorPoints: String { String(localized: "Select two points to mark the vector") }
        static var tableAdded: String { String(localized: "Table added") }
        static var tangentPlotted: String { String(localized: "Tangent plotted") }
        static var thoseObjectsDoNotMeet: String { String(localized: "Those objects do not meet") }
        static var thosePointsAreCollinear: String { String(localized: "Those points are collinear") }
        static var toolDeleted: String { String(localized: "Tool deleted") }
        static var toolNeedsConstructionStep: String {
            String(localized: "The tool needs a construction step")
        }
        static var toolNeedsPointInput: String { String(localized: "The tool needs a free point input") }
        static var tracesErased: String { String(localized: "Traces erased") }
        static var tracingOff: String { String(localized: "Tracing off") }
        static var unlockThePointBeforeAnimatingIt: String {
            String(localized: "Unlock the point before animating it")
        }
        static var unlockThePointBeforeSteppingIt: String {
            String(localized: "Unlock the point before stepping it")
        }
        static var valueTableCreated: String { String(localized: "Value table created") }
        static var vectorCreated: String { String(localized: "Vector created") }
    }
}
