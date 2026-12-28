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
        static func angleMarked(_ first: String, _ vertex: String, _ third: String) -> String {
            String(format: String(localized: "Angle marked: %@ %@ %@"), first, vertex, third)
        }
        static func animating(_ name: String) -> String {
            String(format: String(localized: "Animating %@ — choose Animate again to pause"), name)
        }
        static var animationForward: String { String(localized: "Animation forward") }
        static var animationPaused: String { String(localized: "Animation paused") }
        static var animationReverse: String { String(localized: "Animation reverse") }
        static var arcCreated: String { String(localized: "Arc created") }
        static var calculationAdded: String { String(localized: "Calculation added") }
        static var cancelled: String { String(localized: "Cancelled") }
        static func centerMarked(_ name: String) -> String {
            String(format: String(localized: "Center marked: %@"), name)
        }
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
        static var clickMoreVertices: String { String(localized: "Click more vertices") }
        static var colorsUpdated: String { String(localized: "Colors updated") }
        static func commonTangentsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld common tangent created"),
                         String(localized: "%lld common tangents created"))
        }
        static var copyFailed: String { String(localized: "Could not copy the selection") }
        static func couldNotExport(_ format: String) -> String {
            String(format: String(localized: "Could not prepare the %@ export"), format)
        }
        static func couldNotSave(_ name: String) -> String {
            String(format: String(localized: "Could not save %@"), name)
        }
        static var derivativePlotted: String { String(localized: "Derivative plotted") }
        static var enterPositiveRadius: String { String(localized: "Enter a radius greater than zero") }
        static func exported(_ name: String) -> String {
            String(format: String(localized: "Exported %@"), name)
        }
        static var expressionUnreadable: String { String(localized: "That expression could not be read") }
        static var functionPlotted: String { String(localized: "Function plotted") }
        static var graphStyleUpdated: String { String(localized: "Graph style updated") }
        static var integralShaded: String { String(localized: "Integral shaded") }
        static func intersectionsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld intersection created"),
                         String(localized: "%lld intersections created"))
        }
        static func intersectionsFound(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld intersection found"),
                         String(localized: "%lld intersections found"))
        }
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
        static var markAnAngleFirst: String { String(localized: "Mark an angle first") }
        static var markARatioFirst: String { String(localized: "Mark a ratio first") }
        static var markAVectorFirst: String { String(localized: "Mark a vector first") }
        static var markedObjectsNeedLength: String {
            String(localized: "Both marked objects need a measurable length")
        }
        static var markMirrorOrSelectOne: String {
            String(localized: "Mark a mirror line, or select one with the other objects")
        }
        static var marksCleared: String { String(localized: "Marks cleared") }
        static func measurementsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld measurement created"),
                         String(localized: "%lld measurements created"))
        }
        static var midpointCreated: String { String(localized: "Midpoint created") }
        static func mirrorMarked(_ name: String) -> String {
            String(format: String(localized: "Mirror marked: %@"), name)
        }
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
        static func objectsCopied(_ count: Int) -> String {
            countMessage(count, String(localized: "Copied %lld object"),
                         String(localized: "Copied %lld objects"))
        }
        static func objectsDeleted(_ count: Int) -> String {
            countMessage(count, String(localized: "Deleted %lld object"),
                         String(localized: "Deleted %lld objects"))
        }
        static func objectsDuplicated(_ count: Int) -> String {
            countMessage(count, String(localized: "Duplicated %lld object"),
                         String(localized: "Duplicated %lld objects"))
        }
        static func objectsGrouped(_ count: Int) -> String {
            String(format: String(localized: "Grouped %lld objects"), count)
        }
        static var objectsHidden: String { String(localized: "Objects hidden") }
        static var objectsLocked: String { String(localized: "Objects locked") }
        static func objectsPasted(_ count: Int) -> String {
            countMessage(count, String(localized: "Pasted %lld object"),
                         String(localized: "Pasted %lld objects"))
        }
        static func objectsTracing(_ count: Int) -> String {
            countMessage(count, String(localized: "Tracing %lld object"),
                         String(localized: "Tracing %lld objects"))
        }
        static func objectsUngrouped(_ count: Int) -> String {
            countMessage(count, String(localized: "Ungrouped %lld object"),
                         String(localized: "Ungrouped %lld objects"))
        }
        static var objectsUnlocked: String { String(localized: "Objects unlocked") }
        static var parallelCreated: String { String(localized: "Parallel created") }
        static func parameterCreated(_ name: String) -> String {
            String(format: String(localized: "Parameter %@ created"), name)
        }
        static var perpendicularBisectorCreated: String {
            String(localized: "Perpendicular bisector created")
        }
        static var perpendicularCreated: String { String(localized: "Perpendicular created") }
        static var pointAttachedToThePath: String { String(localized: "Point attached to the path") }
        static var pointCreated: String { String(localized: "Point created") }
        static var pointFallback: String { String(localized: "point") }
        static var pointShapeUpdated: String { String(localized: "Point shape updated") }
        static var polygonCloseHint: String { String(localized: "Press Return to close the polygon") }
        static var polygonCreated: String { String(localized: "Polygon created") }
        static var polygonNeedsThreePoints: String {
            String(localized: "A polygon needs at least three points")
        }
        static func printed(_ title: String) -> String {
            String(format: String(localized: "Printed %@"), title)
        }
        static var printingCancelled: String { String(localized: "Printing cancelled") }
        static var printingPreparationFailed: String {
            String(localized: "Could not prepare the sketch for printing")
        }
        static var radicalAxisCreated: String { String(localized: "Radical axis created") }
        static func ratioMarked(_ first: String, _ second: String) -> String {
            String(format: String(localized: "Ratio marked: %@ / %@"), first, second)
        }
        static func redoAction(_ action: String) -> String {
            String(format: String(localized: "Redo %@"), action)
        }
        static func rootsFound(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld root found"),
                         String(localized: "%lld roots found"))
        }
        static func scriptAdded(_ count: Int) -> String {
            countMessage(count, String(localized: "Script added %lld object"),
                         String(localized: "Script added %lld objects"))
        }
        static var scriptAlreadyBuilt: String { String(localized: "Script already built") }
        static var scriptHasNoStatements: String { String(localized: "Script has no statements") }
        static var segmentCreated: String { String(localized: "Segment created") }
        static var selectACenterPointFirst: String { String(localized: "Select a center point first") }
        static var selectACircle: String { String(localized: "Select a circle") }
        static var selectAConstructionFirst: String { String(localized: "Select a construction first") }
        static var selectAGroupToUngroup: String { String(localized: "Select a group to ungroup") }
        static var selectALineOrCircle: String { String(localized: "Select a line or circle") }
        static var selectAnArc: String { String(localized: "Select an arc") }
        static var selectAnglePoints: String {
            String(localized: "Select three points: first side, vertex, second side")
        }
        static var selectAnObjectToTrace: String { String(localized: "Select an object to trace") }
        static var selectAPathFirst: String { String(localized: "Select a path first") }
        static var selectAPathWithFiniteLength: String {
            String(localized: "Select a path with a finite length")
        }
        static var selectAPoint: String { String(localized: "Select a point") }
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
        static var selectAPolygon: String { String(localized: "Select a polygon") }
        static var selectAPolygonOrCircle: String { String(localized: "Select a polygon or circle") }
        static var selectArcPointsInOrder: String {
            String(localized: "Select three points: start, through, end")
        }
        static var selectAStraightObject: String { String(localized: "Select a straight object") }
        static var selectAStraightObjectToMarkAsTheMirror: String {
            String(localized: "Select a straight object to mark as the mirror")
        }
        static var selectATailAndAHeadPoint: String { String(localized: "Select a tail and a head point") }
        static var selectAtLeastThreePoints: String { String(localized: "Select at least three points") }
        static var selectAtLeastTwoPoints: String { String(localized: "Select at least two points") }
        static var selectBisectorPoints: String {
            String(localized: "Select three points, with the vertex in the middle")
        }
        static var selectCenterAndCirclePoint: String {
            String(localized: "Select a center point and a point on the circle")
        }
        static var selectCircleAndTwoPoints: String {
            String(localized: "Select a circle and two points on it")
        }
        static func selected(_ count: Int) -> String {
            String(format: String(localized: "%lld selected"), count)
        }
        static var selectionDilated: String { String(localized: "Selection dilated") }
        static var selectionMovedToBack: String { String(localized: "Selection moved to the back") }
        static var selectionMovedToFront: String { String(localized: "Selection moved to the front") }
        static var selectionReflected: String { String(localized: "Selection reflected") }
        static var selectionRotated: String { String(localized: "Selection rotated") }
        static var selectionTranslated: String { String(localized: "Selection translated") }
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
        static func selectPointsForTool(_ count: Int, _ name: String) -> String {
            countMessage(count, String(localized: "Select %lld point for %@"),
                         String(localized: "Select %lld points for %@"), name)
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
        static var selectThreePoints: String { String(localized: "Select three points") }
        static var selectTwoCircles: String { String(localized: "Select two circles") }
        static var selectTwoFunctionPlots: String { String(localized: "Select two function plots") }
        static var selectTwoPathsFirst: String { String(localized: "Select two paths first") }
        static var selectTwoPoints: String { String(localized: "Select two points") }
        static var selectTwoPointsOrASegmentFirst: String {
            String(localized: "Select two points or a segment first")
        }
        static var selectTwoSegments: String { String(localized: "Select two segments") }
        static var selectTwoVectors: String { String(localized: "Select two vectors") }
        static var selectVectorPoints: String { String(localized: "Select two points to mark the vector") }
        static func stepped(_ name: String) -> String {
            String(format: String(localized: "Stepped %@"), name)
        }
        static var tableAdded: String { String(localized: "Table added") }
        static var tangentPlotted: String { String(localized: "Tangent plotted") }
        static func tangentsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld tangent created"),
                         String(localized: "%lld tangents created"))
        }
        static var thoseObjectsDoNotMeet: String { String(localized: "Those objects do not meet") }
        static var thosePointsAreCollinear: String { String(localized: "Those points are collinear") }
        static func toolApplied(_ name: String) -> String {
            String(format: String(localized: "Applied %@"), name)
        }
        static func toolCreated(_ name: String) -> String {
            String(format: String(localized: "Created tool %@"), name)
        }
        static var toolDeleted: String { String(localized: "Tool deleted") }
        static var toolNeedsConstructionStep: String {
            String(localized: "The tool needs a construction step")
        }
        static var toolNeedsPointInput: String { String(localized: "The tool needs a free point input") }
        static func toolNeedsPointInputs(_ name: String) -> String {
            String(format: String(localized: "%@ needs point inputs"), name)
        }
        static var tracesErased: String { String(localized: "Traces erased") }
        static var tracingOff: String { String(localized: "Tracing off") }
        static func undoAction(_ action: String) -> String {
            String(format: String(localized: "Undo %@"), action)
        }
        static var unlockThePointBeforeAnimatingIt: String {
            String(localized: "Unlock the point before animating it")
        }
        static var unlockThePointBeforeSteppingIt: String {
            String(localized: "Unlock the point before stepping it")
        }
        static var valueTableCreated: String { String(localized: "Value table created") }
        static var vectorCreated: String { String(localized: "Vector created") }
        static var vectorDifferenceCreated: String { String(localized: "Vector difference created") }
        static func vectorMarked(_ from: String, _ to: String) -> String {
            String(format: String(localized: "Vector marked: %@ → %@"), from, to)
        }
        static var vectorSumCreated: String { String(localized: "Vector sum created") }

        /// Formats a count message, choosing the singular template for one
        /// item and the plural template otherwise. The templates stay literal
        /// in the entries above so the String Catalog scan still finds them.
        private static func countMessage(_ count: Int,
                                         _ singular: String,
                                         _ plural: String) -> String {
            String(format: count == 1 ? singular : plural, count)
        }

        /// Formats a count message that names an object after the count.
        private static func countMessage(_ count: Int,
                                         _ singular: String,
                                         _ plural: String,
                                         _ name: String) -> String {
            String(format: count == 1 ? singular : plural, count, name)
        }
    }

    /// Undo action names, shown in the history panel and in Undo/Redo status messages.
    enum Undo {
        static var bringToFront: String { String(localized: "Bring to Front") }
        static var changeAngleMarker: String { String(localized: "Change Angle Marker") }
        static var changeArcFill: String { String(localized: "Change Arc Fill") }
        static var changeColor: String { String(localized: "Change Color") }
        static var changeDash: String { String(localized: "Change Dash") }
        static var changeFill: String { String(localized: "Change Fill") }
        static var changeLineWidth: String { String(localized: "Change Line Width") }
        static var changePointShape: String { String(localized: "Change Point Shape") }
        static var changePointSize: String { String(localized: "Change Point Size") }
        static var changeTickMarks: String { String(localized: "Change Tick Marks") }
        static var constructVectorDifference: String { String(localized: "Construct Vector Difference") }
        static var constructVectorSum: String { String(localized: "Construct Vector Sum") }
        static var defaultAction: String { String(localized: "Change") }
        static func delete(_ count: Int) -> String {
            count == 1
                ? deleteObject
                : String(format: String(localized: "Delete %lld Objects"), count)
        }
        static var deleteObject: String { String(localized: "Delete Object") }
        static var duplicateObjects: String { String(localized: "Duplicate Objects") }
        static func hide(_ count: Int) -> String {
            count == 1
                ? hideObject
                : String(format: String(localized: "Hide %lld Objects"), count)
        }
        static var hideObject: String { String(localized: "Hide Object") }
        static var lockObjects: String { String(localized: "Lock Objects") }
        static func move(_ name: String) -> String {
            String(format: String(localized: "Move %@"), name)
        }
        static var moveObject: String { String(localized: "Move Object") }
        static var movePoint: String { String(localized: "Move Point") }
        static var pasteInPlace: String { String(localized: "Paste in Place") }
        static var pasteObjects: String { String(localized: "Paste Objects") }
        static var rotateSelection: String { String(localized: "Rotate Selection") }
        static var scaleSelection: String { String(localized: "Scale Selection") }
        static var sendToBack: String { String(localized: "Send to Back") }
        static var unlockObjects: String { String(localized: "Unlock Objects") }
    }

    /// Script diagnostics, runtime errors and the phrases they quote.
    enum Script {
        static var aCircle: String { String(localized: "a circle") }
        static var aCoordinatePair: String { String(localized: "a coordinate pair") }
        static var aNumber: String { String(localized: "a number") }
        static var anArc: String { String(localized: "an arc") }
        static var anObject: String { String(localized: "an object") }
        static var aPath: String { String(localized: "a path") }
        static var aPoint: String { String(localized: "a point") }
        static var aPointOrANumber: String { String(localized: "a point or a number") }
        static var aPolygon: String { String(localized: "a polygon") }
        static var aSolutionNumber: String { String(localized: "a solution number") }
        static var aStraightObject: String { String(localized: "a straight object") }
        static var text: String { String(localized: "text") }
        static var xCoordinate: String { String(localized: "x coordinate") }
        static var yCoordinate: String { String(localized: "y coordinate") }
        static func alreadyExists(_ name: String) -> String {
            String(format: String(localized: "%@ already exists and will be skipped"), name)
        }
        static func cannotRead(_ name: String, _ expression: String) -> String {
            String(format: String(localized: "%@ cannot read %@"), name, expression)
        }
        static func definedTwice(_ name: String) -> String {
            String(format: String(localized: "%@ is defined twice"), name)
        }
        static func line(_ line: Int, _ message: String) -> String {
            String(format: String(localized: "Line %lld: %@"), line, message)
        }
        static func missing(_ description: String) -> String {
            String(format: String(localized: "Missing %@"), description)
        }
        static var missingExpression: String { String(localized: "Missing expression") }
        static func missingSymbol(_ symbol: String) -> String {
            String(format: String(localized: "Missing “%@”"), symbol)
        }
        static func mustNameAnObject(_ name: String) -> String {
            String(format: String(localized: "%@ must name an object"), name)
        }
        static func needsAtLeastArguments(_ name: String, _ count: Int) -> String {
            String(format: String(localized: "%@ needs at least %lld arguments"), name, count)
        }
        static func needsAtLeastThreePoints(_ name: String) -> String {
            String(format: String(localized: "%@ needs at least three points"), name)
        }
        static func needsMoreArguments(_ name: String) -> String {
            String(format: String(localized: "%@ needs more arguments"), name)
        }
        static func needsPointAndCircle(_ name: String) -> String {
            String(format: String(localized: "%@ needs a point and a circle, or two circles"), name)
        }
        static func needsPointAndStraight(_ name: String) -> String {
            String(format: String(localized: "%@ needs a point and a straight object"), name)
        }
        static func needsPolygon(_ name: String) -> String {
            String(format: String(localized: "%@ needs a polygon"), name)
        }
        static func needsRadiusAboveZero(_ name: String) -> String {
            String(format: String(localized: "%@ needs a radius above zero"), name)
        }
        static func needsSolutionNumber(_ name: String) -> String {
            String(format: String(localized: "%@ needs a solution number from 1 to 100"), name)
        }
        static func needsTangentNumber(_ name: String) -> String {
            String(format: String(localized: "%@ needs a tangent number from 1 to 100"), name)
        }
        static func notAKind(_ name: String, _ value: String, _ expected: String) -> String {
            String(format: String(localized: "%@: %@ is not %@"), name, value, expected)
        }
        static func notAMeasurement(_ name: String) -> String {
            String(format: String(localized: "%@ is not a measurement"), name)
        }
        static func notANumber(_ text: String) -> String {
            String(format: String(localized: "%@ is not a number"), text)
        }
        static func statementCount(_ count: Int) -> String {
            String(format: String(localized: "%lld statements"), count)
        }
        static var statementFailed: String { String(localized: "The statement failed") }
        static func takesArguments(_ name: String, _ count: Int) -> String {
            count == 1
                ? String(format: String(localized: "%@ takes %lld argument"), name, count)
                : String(format: String(localized: "%@ takes %lld arguments"), name, count)
        }
        static func takesArgumentsRange(_ name: String, _ minimum: Int, _ maximum: Int) -> String {
            String(format: String(localized: "%@ takes %lld to %lld arguments"),
                   name, minimum, maximum)
        }
        static func takesTwoObjectsAndSolution(_ name: String) -> String {
            String(format: String(localized: "%@ takes two objects and an optional solution number"),
                   name)
        }
        static func takesTwoObjectsAndTangent(_ name: String) -> String {
            String(format: String(localized: "%@ takes two objects and an optional tangent number"),
                   name)
        }
        static var unreadableScript: String { String(localized: "The script could not be read") }
        static func unexpected(_ token: String) -> String {
            String(format: String(localized: "Unexpected %@"), token)
        }
        static func unexpectedCharacter(_ character: String) -> String {
            String(format: String(localized: "Unexpected character “%@”"), character)
        }
        static func unknownCommand(_ name: String) -> String {
            String(format: String(localized: "Unknown command %@"), name)
        }
        static func unknownObject(_ name: String) -> String {
            String(format: String(localized: "Unknown object %@"), name)
        }
        static var unterminatedText: String { String(localized: "Unterminated text") }
    }

    /// Copy for the Help window: chrome, step-by-step tool pages, every
    /// construction and the classic recipes.
    enum Help {
        // MARK: window and navigation

        static var windowTitle: String { String(localized: "Geometry Studio Help") }
        static var tipsMenuTitle: String { String(localized: "Geometry Studio Tips") }
        static var searchPrompt: String { String(localized: "Search help") }
        static var chooseTopic: String { String(localized: "Choose a topic") }
        static var chooseTopicDetail: String {
            String(localized: "Pick a topic from the list to see how to draw it.")
        }
        static var noResults: String { String(localized: "No help topics match") }
        static var noResultsDetail: String {
            String(localized: "Try a different word, such as line, midpoint or orthocenter.")
        }
        static var stepsHeading: String { String(localized: "Steps") }
        static var shortcutHeading: String { String(localized: "Shortcut") }
        static var relatedHeading: String { String(localized: "Related") }
        static var categoryBasics: String { String(localized: "Getting Started") }
        static var categoryTools: String { String(localized: "Tools") }
        static var categoryConstructions: String { String(localized: "Constructions") }
        static var categoryScripts: String { String(localized: "Scripting") }
        static var categoryRecipes: String { String(localized: "Classic Constructions") }

        // MARK: getting started

        static var basicsPanTitle: String { String(localized: "Pan and zoom") }
        static var basicsPanSummary: String {
            String(localized: "Move around the drawing without changing the sketch.")
        }
        static var basicsPanSteps: [String] {
            [
                String(localized: "Scroll or pinch to zoom."),
                String(localized: "Hold Space, or choose the Pan tool (H), and drag to move the view."),
                String(localized: "Choose View > Fit Sketch (⇧⌘F) to frame everything.")
            ]
        }

        static var basicsSelectTitle: String { String(localized: "Select and move") }
        static var basicsSelectSummary: String {
            String(localized: "Pick objects, add to the selection and drag free points.")
        }
        static var basicsSelectSteps: [String] {
            [
                String(localized: "Choose the Select tool (V)."),
                String(localized: "Click an object to select it. Shift-click adds or removes an object."),
                String(localized: "Drag a free point to move it; dependent objects update.")
            ]
        }

        static var basicsUndoTitle: String { String(localized: "Undo and history") }
        static var basicsUndoSummary: String {
            String(localized: "Step backward and forward through your construction.")
        }
        static var basicsUndoSteps: [String] {
            [
                String(localized: "Press ⌘Z to undo and ⇧⌘Z to redo."),
                String(localized: "Choose Edit > Undo History… (⌥⌘Z) to jump to any step.")
            ]
        }

        static var basicsFilesTitle: String { String(localized: "Save, open and export") }
        static var basicsFilesSummary: String {
            String(localized: "Store a sketch, reopen it, or send a picture out.")
        }
        static var basicsFilesSteps: [String] {
            [
                String(localized: "Press ⌘S to save the document."),
                String(localized: "Choose File > Open Recent, or ⌘O, to open another sketch."),
                String(localized: "Choose File > Export to write PDF, SVG or PNG. File > Print prints the page.")
            ]
        }

        // MARK: tools

        static func toolSummary(_ tool: SketchTool) -> String {
            switch tool {
            case .select:
                return String(localized: "Pick and edit objects.")
            case .pan:
                return String(localized: "Move the canvas without editing.")
            case .point:
                return String(localized: "Place a free point, or attach one to a path.")
            case .segment:
                return String(localized: "Draw a finite segment between two points.")
            case .ray:
                return String(localized: "Draw a ray from a start point through another point.")
            case .line:
                return String(localized: "Draw an infinite line through two points.")
            case .circle:
                return String(localized: "Draw a circle from a center and a point on it.")
            case .polygon:
                return String(localized: "Draw a closed polygon.")
            case .angle:
                return String(localized: "Measure and mark an angle.")
            case .text:
                return String(localized: "Add a caption to the canvas.")
            }
        }

        static func toolSteps(_ tool: SketchTool) -> [String] {
            switch tool {
            case .select:
                return [
                    String(localized: "Click an object to select it; Shift-click adds to the selection."),
                    String(localized: "Drag a free point or a construction to move it.")
                ]
            case .pan:
                return [
                    String(localized: "Drag to move the view."),
                    String(localized: "Scroll or pinch to zoom.")
                ]
            case .point:
                return [
                    String(localized: "Click empty space for a free point."),
                    String(localized: "Click a line, segment, circle or arc to attach a point to it."),
                    String(localized: "Double-click the point and choose Rename… to change its name.")
                ]
            case .segment:
                return [
                    String(localized: "Click the first point, then the second."),
                    String(localized: "Clicking an existing point reuses it; clicking empty space creates one.")
                ]
            case .ray:
                return [
                    String(localized: "Click the start point, then a point the ray passes through.")
                ]
            case .line:
                return [
                    String(localized: "Click two points. The line extends past both."),
                    String(localized: "For a perpendicular line, select a point and a straight object, then choose Construct > Perpendicular Line.")
                ]
            case .circle:
                return [
                    String(localized: "Click the center, then a point on the circle."),
                    String(localized: "To type a radius, select a point and choose Construct > Circle by Center + Radius….")
                ]
            case .polygon:
                return [
                    String(localized: "Click each vertex in order."),
                    String(localized: "Click the first vertex again, or press Return, to close."),
                    String(localized: "A polygon needs at least three vertices.")
                ]
            case .angle:
                return [
                    String(localized: "Click three points: a point on the first side, the vertex, then a point on the second side.")
                ]
            case .text:
                return [
                    String(localized: "Click where the caption should go, then type."),
                    String(localized: "Use {{name}} to insert a live measurement.")
                ]
            }
        }

        // MARK: constructions

        static func constructionSummary(_ command: ConstructCommand) -> String {
            switch command {
            case .midpoint:
                return String(localized: "Mark the exact middle of two points or a straight object.")
            case .perpendicular:
                return String(localized: "Draw a line through a point at right angles to a straight object.")
            case .parallel:
                return String(localized: "Draw a line through a point parallel to a straight object.")
            case .bisector:
                return String(localized: "Split an angle into two equal parts.")
            case .intersection:
                return String(localized: "Mark where two paths cross.")
            case .segment:
                return String(localized: "Join selected points with a chain of segments.")
            case .circle:
                return String(localized: "Draw a circle through a selected point.")
            case .circleRadius:
                return String(localized: "Draw a circle with a typed radius.")
            case .arcOnCircle:
                return String(localized: "Draw an arc between two points on a circle.")
            case .arcThroughPoints:
                return String(localized: "Draw an arc through three points.")
            case .polygon:
                return String(localized: "Fill a polygon from its vertices.")
            case .pointOnPath:
                return String(localized: "Attach a point to a path so it can slide along it.")
            case .perpendicularBisector:
                return String(localized: "Cut a segment in half at a right angle.")
            case .tangents:
                return String(localized: "Draw tangents from a point to a circle, or between two circles.")
            case .radicalAxis:
                return String(localized: "Draw the radical axis of two circles.")
            case .vector:
                return String(localized: "Turn two points into a vector.")
            case .vectorSum:
                return String(localized: "Add two vectors.")
            case .vectorDifference:
                return String(localized: "Subtract one vector from another.")
            case .parameter:
                return String(localized: "Add a numeric slider you can drag.")
            case .coordinateSystem:
                return String(localized: "Add a Cartesian or polar coordinate system.")
            case .locus:
                return String(localized: "Trace the path of a point as another point moves.")
            case .constructionProtocol:
                return String(localized: "Review every construction step in order.")
            }
        }

        static func constructionInstruction(_ command: ConstructCommand) -> String {
            switch command {
            case .midpoint:
                return String(localized: "Select two points, or one segment or line, then choose Construct > Midpoint.")
            case .perpendicular:
                return String(localized: "Select a point and a line or segment, then choose Construct > Perpendicular Line. There is no separate perpendicular tool.")
            case .parallel:
                return String(localized: "Select a point and a line or segment, then choose Construct > Parallel Line.")
            case .bisector:
                return String(localized: "Select three points in order — first side, vertex, second side — then choose Construct > Angle Bisector.")
            case .intersection:
                return String(localized: "Select two lines, segments, circles, arcs or plots, then choose Construct > Intersection.")
            case .segment:
                return String(localized: "Select two or more points in order, then choose Construct > Segment.")
            case .circle:
                return String(localized: "Select the center and a point on the circle, then choose Construct > Circle by Center + Point.")
            case .circleRadius:
                return String(localized: "Select the center point, choose Construct > Circle by Center + Radius…, type the radius and confirm.")
            case .arcOnCircle:
                return String(localized: "Select the circle and two points on it, then choose Construct > Arc on Circle. The arc runs counter-clockwise from the first point.")
            case .arcThroughPoints:
                return String(localized: "Select the start, a point along the arc, and the end, then choose Construct > Arc Through 3 Points. The points cannot be collinear.")
            case .polygon:
                return String(localized: "Select three or more points in order, then choose Construct > Polygon Interior.")
            case .pointOnPath:
                return String(localized: "Select a path, move the pointer to the place for the point, then choose Construct > Point on Object.")
            case .perpendicularBisector:
                return String(localized: "Select two points, then choose Construct > Perpendicular Bisector.")
            case .tangents:
                return String(localized: "Select a point and a circle, or two circles, then choose Construct > Tangents. Only tangents that exist are kept.")
            case .radicalAxis:
                return String(localized: "Select two circles, then choose Construct > Radical Axis.")
            case .vector:
                return String(localized: "Select the tail point, then the head point, and choose Construct > Vector.")
            case .vectorSum:
                return String(localized: "Select two vectors, then choose Construct > Vector Sum.")
            case .vectorDifference:
                return String(localized: "Select two vectors, minuend first, then choose Construct > Vector Difference.")
            case .parameter:
                return String(localized: "Choose Construct > Parameter. A slider appears at the pointer; select it to edit its value, range and step in the inspector.")
            case .coordinateSystem:
                return String(localized: "Select a point to use as the origin, then choose Construct > Coordinate System > Cartesian or Polar. Without a selected point, the origin goes at the pointer.")
            case .locus:
                return String(localized: "Select a point on a path (the driver) and the point it drives, then choose Construct > Locus.")
            case .constructionProtocol:
                return String(localized: "Choose Construct > Construction Protocol… to list the steps from first to last.")
            }
        }

        // MARK: recipes

        static var orthocenterTitle: String { String(localized: "Orthocenter") }
        static var orthocenterSummary: String {
            String(localized: "Construct the point where a triangle's three altitudes meet.")
        }
        static var orthocenterSteps: [String] {
            [
                String(localized: "Point tool (P): place A, B and C."),
                String(localized: "Segment tool (S): draw AB, BC and CA as three separate segments."),
                String(localized: "Select tool (V): click BC, then Shift-click A."),
                String(localized: "Choose Construct > Perpendicular Line. That is the altitude from A."),
                String(localized: "Click AC, Shift-click B, and choose Construct > Perpendicular Line again."),
                String(localized: "Select both altitudes and choose Construct > Intersection. The crossing is the orthocenter; label it H in the inspector.")
            ]
        }

        static var circumcenterTitle: String { String(localized: "Circumcenter") }
        static var circumcenterSummary: String {
            String(localized: "Construct the center of the circle through a triangle's three vertices.")
        }
        static var circumcenterSteps: [String] {
            [
                String(localized: "Place A, B and C, then draw the three sides."),
                String(localized: "Select A and B, then choose Construct > Perpendicular Bisector."),
                String(localized: "Select B and C, then choose Construct > Perpendicular Bisector."),
                String(localized: "Select both perpendicular bisectors and choose Construct > Intersection. The crossing is the circumcenter.")
            ]
        }

        static var centroidTitle: String { String(localized: "Centroid") }
        static var centroidSummary: String {
            String(localized: "Construct the point where a triangle's three medians meet.")
        }
        static var centroidSteps: [String] {
            [
                String(localized: "Place A, B and C, then draw the three sides."),
                String(localized: "Select A and B, choose Construct > Midpoint. Repeat for B and C."),
                String(localized: "Select C and the midpoint of AB, then choose Construct > Segment. Repeat from A to the midpoint of BC."),
                String(localized: "Select the two medians and choose Construct > Intersection. The crossing is the centroid.")
            ]
        }

        static var incenterTitle: String { String(localized: "Incenter") }
        static var incenterSummary: String {
            String(localized: "Construct the center of a triangle's inscribed circle.")
        }
        static var incenterSteps: [String] {
            [
                String(localized: "Place A, B and C, then draw the three sides."),
                String(localized: "To bisect the angle at B, select A, B and C in that order, with B in the middle, then choose Construct > Angle Bisector."),
                String(localized: "Repeat for another vertex."),
                String(localized: "Select the two bisectors and choose Construct > Intersection. The crossing is the incenter.")
            ]
        }

        static var tangentTitle: String { String(localized: "Tangent from a point") }
        static var tangentSummary: String {
            String(localized: "Draw the two tangents from a point outside a circle.")
        }
        static var tangentSteps: [String] {
            [
                String(localized: "Draw a circle and place a free point outside it."),
                String(localized: "Select the point and the circle."),
                String(localized: "Choose Construct > Tangents. Both tangents are created at once.")
            ]
        }

        // MARK: scripts

        static var scriptTitle: String { String(localized: "Script commands") }
        static var scriptSummary: String {
            String(localized: "Type a command in Script View; completion suggests command names, arguments and sketch objects as you go.")
        }
        static var scriptSteps: [String] {
            [
                String(localized: "Choose View > Script View (⌥⌘S) to open the full editor in its own window."),
                String(localized: "Type the first letters of a command, such as “se” for Segment, then use ↑ and ↓ to browse and Return or Tab to accept."),
                String(localized: "Fill the highlighted <#…#> slots, using Tab and Shift-Tab to move between them; Esc finishes the snippet."),
                String(localized: "Press ⌃Space or ⌥Esc to open the list on demand. Commands and argument types are listed below; aliases work too."),
                String(localized: "Settings > General > Script can turn suggestions off, use inline ghost suggestions accepted with Tab or the Right Arrow, turn Script View off, or remap shortcuts."),
                String(localized: "The footer names the active argument slot. Problems are underlined and clicking the footer error jumps to its line; Run warns before skipping existing names."),
                String(localized: "Line numbers, syntax colors and matching brackets guide the editor; parentheses and quotes close automatically."),
                String(localized: "If parentheses are already typed after a name, accepting reuses them. Run refuses until every highlighted argument is filled.")
            ]
        }
        static var commandsHeading: String { String(localized: "Commands") }
        static func scriptAliases(_ aliases: [String]) -> String {
            String(format: String(localized: "Aliases: %@"),
                   aliases.joined(separator: ", "))
        }
    }
}
