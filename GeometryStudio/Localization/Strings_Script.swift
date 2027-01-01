// Localized programmatic copy: script view diagnostics and runner messages..

import Foundation

extension Strings {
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
        static var scriptGenerated: String { String(localized: "Script generated from the sketch") }
        static var scriptCopied: String { String(localized: "Copied the script") }
        static var scriptPrinted: String { String(localized: "Printed the script") }
        static var alreadyBuilt: String { String(localized: "Already built") }
        static var nothingToAdd: String { String(localized: "Nothing to add") }
        static func skippedCount(_ count: Int) -> String {
            String(format: String(localized: "%lld skipped"), count)
        }
        static var copyEmptyHelp: String { String(localized: "Nothing to copy") }
        static var copyHelp: String { String(localized: "Copy the script to the clipboard") }
        static var printEmptyHelp: String { String(localized: "Nothing to print") }
        static var printHelp: String { String(localized: "Print the script") }
        static func suggestionsHint(_ trigger: String, _ accept: String) -> String {
            String(format: String(localized: "Press %@ or %@ for suggestions on demand."), trigger, accept)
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
}
