// The script language's command vocabulary: canonical names, aliases,
// argument kinds and what each command builds.

import Foundation

/// One command in the script language, named independently of its spelling.
enum ScriptCommandID: CaseIterable, Hashable, Sendable {
    case point
    case segment
    case ray
    case line
    case midpoint
    case intersection
    case perpendicularLine
    case parallelLine
    case angleBisector
    case perpendicularBisector
    case circle
    case arc
    case arcThrough
    case polygon
    case angle
    case vector
    case tangent
    case radicalAxis
    case distance
    case length
    case perimeter
    case circumference
    case angleMeasure
    case arcAngle
    case arcLength
    case area
    case radius
    case ratio
    case coordinates
    case abscissa
    case ordinate
    case polarDistance
    case polarDirection
    case coordinateDistance
    case equation
    case slope
    case function
    case text
}

/// The kind of value one command argument expects.
enum ScriptArgument: Equatable, Sendable {
    case number
    case text
    case point
    case path
    case straight
    case circle
    case arc
    case polygon
    case object
    case solutionIndex
    case pointOrNumber
}

/// What a command builds, used to filter nested commands and object names.
enum ScriptProduct: Equatable, Sendable {
    case point
    case straight
    case circle
    case arc
    case polygon
    case measurement
    case caption
    case graph
    case object
}

/// One command in the script language: its spelling, aliases, the arguments a
/// call must pass and the object it builds.
struct ScriptCommand: Sendable {
    /// The stable identity a runner or completion list switches on.
    let id: ScriptCommandID
    /// The canonical spelling the script writer emits.
    let name: String
    /// Other spellings the parser accepts, matched without regard to case.
    let aliases: [String]
    /// The arguments a call must pass, in order. A variadic command repeats
    /// its last argument.
    let arguments: [ScriptArgument]
    /// How many trailing arguments are optional and may be omitted.
    let optionalCount: Int
    /// Whether the command accepts more arguments than `arguments` lists.
    let variadic: Bool
    /// The object the command builds.
    let produces: ScriptProduct
    /// The measurement a measurement command records, or nil when it builds
    /// something else.
    let measureKind: MeasureKind?

    /// Creates one command description.
    init(id: ScriptCommandID, name: String, aliases: [String] = [],
         arguments: [ScriptArgument], optionalCount: Int = 0,
         variadic: Bool = false, produces: ScriptProduct,
         measureKind: MeasureKind? = nil) {
        self.id = id
        self.name = name
        self.aliases = aliases
        self.arguments = arguments
        self.optionalCount = optionalCount
        self.variadic = variadic
        self.produces = produces
        self.measureKind = measureKind
    }

    /// The smallest number of arguments a valid call passes: three for a
    /// polygon, otherwise the declared argument count.
    var minimumArgumentCount: Int {
        variadic ? 3 : arguments.count
    }
}

/// The script language's command table, and the one lookup the parser and the
/// completion list share.
enum ScriptCatalog {

    /// Every command, grouped by the family it builds.
    static let commands: [ScriptCommand] = [
        ScriptCommand(id: .point, name: "Point",
                      arguments: [.number, .number], produces: .point),

        ScriptCommand(id: .segment, name: "Segment",
                      arguments: [.point, .point], produces: .straight),
        ScriptCommand(id: .ray, name: "Ray",
                      arguments: [.point, .point], produces: .straight),
        ScriptCommand(id: .line, name: "Line",
                      arguments: [.point, .point], produces: .straight),
        ScriptCommand(id: .midpoint, name: "Midpoint",
                      arguments: [.point, .point], produces: .point),
        ScriptCommand(id: .intersection, name: "Intersect",
                      aliases: ["Intersection"],
                      arguments: [.path, .path], optionalCount: 1,
                      produces: .point),
        ScriptCommand(id: .perpendicularLine, name: "PerpendicularLine",
                      aliases: ["Perpendicular"],
                      arguments: [.point, .straight], produces: .straight),
        ScriptCommand(id: .parallelLine, name: "ParallelLine",
                      aliases: ["Parallel"],
                      arguments: [.point, .straight], produces: .straight),
        ScriptCommand(id: .angleBisector, name: "AngleBisector",
                      arguments: [.point, .point, .point],
                      produces: .straight),
        ScriptCommand(id: .perpendicularBisector, name: "PerpendicularBisector",
                      arguments: [.point, .point], produces: .straight),
        ScriptCommand(id: .circle, name: "Circle",
                      arguments: [.point, .pointOrNumber], produces: .circle),
        ScriptCommand(id: .arc, name: "Arc",
                      arguments: [.circle, .point, .point], produces: .arc),
        ScriptCommand(id: .arcThrough, name: "ArcThrough",
                      aliases: ["ArcThroughPoints"],
                      arguments: [.point, .point, .point], produces: .arc),
        ScriptCommand(id: .polygon, name: "Polygon",
                      arguments: [.point], variadic: true, produces: .polygon),
        ScriptCommand(id: .angle, name: "Angle",
                      arguments: [.point, .point, .point],
                      produces: .object),
        ScriptCommand(id: .vector, name: "Vector",
                      arguments: [.point, .point], produces: .object),
        ScriptCommand(id: .tangent, name: "Tangent",
                      aliases: ["Tangents"],
                      arguments: [.object, .object], optionalCount: 1,
                      produces: .straight),
        ScriptCommand(id: .radicalAxis, name: "RadicalAxis",
                      arguments: [.circle, .circle], produces: .straight),

        ScriptCommand(id: .distance, name: "Distance",
                      arguments: [.point, .point], produces: .measurement,
                      measureKind: .distance),
        ScriptCommand(id: .length, name: "Length",
                      arguments: [.path], produces: .measurement,
                      measureKind: .length),
        ScriptCommand(id: .perimeter, name: "Perimeter",
                      arguments: [.polygon], produces: .measurement,
                      measureKind: .perimeter),
        ScriptCommand(id: .circumference, name: "Circumference",
                      arguments: [.circle], produces: .measurement,
                      measureKind: .circumference),
        ScriptCommand(id: .angleMeasure, name: "AngleMeasure",
                      arguments: [.point, .point, .point],
                      produces: .measurement, measureKind: .angle),
        ScriptCommand(id: .arcAngle, name: "ArcAngle",
                      arguments: [.arc], produces: .measurement,
                      measureKind: .arcAngle),
        ScriptCommand(id: .arcLength, name: "ArcLength",
                      arguments: [.arc], produces: .measurement,
                      measureKind: .arcLength),
        ScriptCommand(id: .area, name: "Area",
                      arguments: [.path], produces: .measurement,
                      measureKind: .area),
        ScriptCommand(id: .radius, name: "Radius",
                      arguments: [.circle], produces: .measurement,
                      measureKind: .radius),
        ScriptCommand(id: .ratio, name: "Ratio",
                      arguments: [.path, .path], produces: .measurement,
                      measureKind: .ratio),
        ScriptCommand(id: .coordinates, name: "Coordinates",
                      arguments: [.point], produces: .measurement,
                      measureKind: .coordinates),
        ScriptCommand(id: .abscissa, name: "Abscissa",
                      arguments: [.point], produces: .measurement,
                      measureKind: .abscissa),
        ScriptCommand(id: .ordinate, name: "Ordinate",
                      arguments: [.point], produces: .measurement,
                      measureKind: .ordinate),
        ScriptCommand(id: .polarDistance, name: "PolarDistance",
                      arguments: [.point], produces: .measurement,
                      measureKind: .polarDistance),
        ScriptCommand(id: .polarDirection, name: "PolarDirection",
                      arguments: [.point], produces: .measurement,
                      measureKind: .polarDirection),
        ScriptCommand(id: .coordinateDistance, name: "CoordinateDistance",
                      arguments: [.point, .point], produces: .measurement,
                      measureKind: .coordinateDistance),
        ScriptCommand(id: .equation, name: "Equation",
                      arguments: [.path], produces: .measurement,
                      measureKind: .equation),
        ScriptCommand(id: .slope, name: "Slope",
                      arguments: [.straight], produces: .measurement,
                      measureKind: .slope),

        ScriptCommand(id: .function, name: "Function",
                      aliases: ["Plot"], arguments: [.text],
                      produces: .graph),
        ScriptCommand(id: .text, name: "Text",
                      aliases: ["Caption"],
                      arguments: [.number, .number, .text],
                      produces: .caption)
    ]

    /// Looks a command up by canonical name or alias, ignoring case.
    static func command(named name: String) -> ScriptCommand? {
        lookup[name.lowercased()]
    }

    /// Looks a command up by its stable identity.
    static func command(id: ScriptCommandID) -> ScriptCommand? {
        commands.first { $0.id == id }
    }

    /// The case-insensitive table every spelling resolves through.
    private static let lookup: [String: ScriptCommand] = {
        var table: [String: ScriptCommand] = [:]
        for command in commands {
            for name in [command.name] + command.aliases {
                table[name.lowercased()] = command
            }
        }
        return table
    }()
}
