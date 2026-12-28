// Script parsing, writing and running.

import Foundation
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Scripts")
struct ScriptTests {

    /// Verifies that a script builds points, named paths and a nested command,
    /// and that coordinates are stored in the canvas unit.
    @Test("a script builds points, paths and nested commands")
    func buildsCommands() throws {
        let model = SketchModel()
        let result = model.runScript("""
        # A right angle at A
        A = (1, 2)
        B = (4, 2)
        s = Segment(A, B)
        Line(A, B)
        PerpendicularLine(A, Line(A, B))
        """)
        #expect(result.error == nil)
        // A, B, the segment, the line, and the perpendicular; the nested
        // `Line(A, B)` reuses the line the previous statement made.
        #expect(result.created.count == 5)

        let a = try #require(model.objects.first { $0.label == "A" })
        let position = try #require(a.position)
        #expect(abs(position.x - 1) < 1e-9)
        #expect(abs(position.y - 2) < 1e-9)

        let segment = try #require(model.objects.first { $0.label == "s" })
        #expect(model.evaluated(segment.id).path != nil)
    }

    /// Verifies the alternative coordinate forms A(x|y), A:(x, y) and (x|y)
    /// define points in the canvas unit, and diagnostics accept them.
    @Test("alternative coordinate forms define points")
    func alternativeCoordinateForms() throws {
        let model = SketchModel()
        let source = """
        A(1|2)
        B:(3, 4)
        C = (5|6)
        Segment(A, (7, 8))
        """
        let result = model.runScript(source)
        #expect(result.error == nil)
        let a = try #require(model.objects.first { $0.label == "A" })
        #expect(a.position == Vec2(1, 2))
        let b = try #require(model.objects.first { $0.label == "B" })
        #expect(b.position == Vec2(3, 4))
        let c = try #require(model.objects.first { $0.label == "C" })
        #expect(c.position == Vec2(5, 6))
        let inline = try #require(model.objects.first { object in
            if case .freePoint = object.kind {
                return object.position == Vec2(7, 8)
            }
            return false
        })
        #expect(inline.position == Vec2(7, 8))
        #expect(SketchScript.diagnostics(in: source).isEmpty)
    }

    /// Verifies that running the same named script twice adds nothing the
    /// second time, and reports the skipped lines.
    @Test("a repeated run skips the names it already built")
    func repeatedRunSkips() {
        let model = SketchModel()
        let source = """
        A = (1, 2)
        B = (3, 4)
        s = Segment(A, B)
        """
        let first = model.runScript(source)
        #expect(first.error == nil)
        #expect(first.created.count == 3)

        let second = model.runScript(source)
        #expect(second.error == nil)
        #expect(second.created.isEmpty)
        #expect(second.skipped == 3)
        #expect(model.objects.count == 3)
    }

    /// Verifies that unnamed lines are not duplicated by a repeated run: the
    /// segment, and the line inlined into a perpendicular, are reused.
    @Test("a repeated run does not duplicate unnamed objects")
    func repeatedRunDeduplicates() {
        let model = SketchModel()
        let source = """
        A = (1, 2)
        B = (4, 2)
        Segment(A, B)
        PerpendicularLine(A, Line(A, B))
        """
        let first = model.runScript(source)
        #expect(first.error == nil)
        #expect(first.created.count == 5)

        let second = model.runScript(source)
        #expect(second.error == nil)
        #expect(second.created.isEmpty)
        #expect(second.skipped == 5)
        #expect(model.objects.count == 5)
    }

    /// Verifies that a syntax error names its line and creates nothing, because
    /// the whole script is parsed before any object is built.
    @Test("a syntax error reports its line before building anything")
    func syntaxErrorLine() {
        let model = SketchModel()
        let result = model.runScript("A = (1, 2)\nB = (")
        #expect(result.error?.line == 2)
        #expect(result.created.isEmpty)
        #expect(model.objects.isEmpty)
    }

    /// Verifies that an unknown name reports the command line instead of
    /// silently creating a point.
    @Test("an unknown name is reported")
    func unknownName() {
        let model = SketchModel()
        let result = model.runScript("Segment(A, B)")
        #expect(result.error?.line == 1)
        #expect(result.error?.message.contains("Unknown object") == true)
    }

    /// Verifies that live diagnostics catch unknown names, wrong counts and
    /// kinds, duplicate names, existing-name warnings and placeholder slots.
    @Test("diagnostics find script problems before running")
    func diagnosticsCoverScriptProblems() {
        let existing: [String: ScriptProduct] = ["A": .point, "B": .point, "l": .straight]
        let missing = SketchScript.diagnostics(in: "Segment(A, C)", existing: existing)
        #expect(missing.contains { $0.severity == .error && $0.message.contains("Unknown object C") })

        let unknown = SketchScript.diagnostics(in: "Nope(A)", existing: existing)
        #expect(unknown.count == 1)
        #expect(unknown.first?.message.contains("Unknown command Nope") == true)

        // Diagnostics walk code like the interpreter: command, argument count,
        // arguments left-to-right, statements top-to-bottom, stopping at the
        // first error while keeping earlier warnings.
        let countFirst = SketchScript.diagnostics(in: "Segment(Unknown)")
        #expect(countFirst.count == 1)
        #expect(countFirst.first?.message.contains("takes 2 arguments") == true)
        let leftFirst = SketchScript.diagnostics(in: "Segment(5, C)", existing: existing)
        #expect(leftFirst.count == 1)
        #expect(leftFirst.first?.message.contains("is not a point") == true)
        let topFirst = SketchScript.diagnostics(in: "C = 5\nNope(B)", existing: existing)
        #expect(topFirst.count == 1)
        #expect(topFirst.first?.line == 1)
        let warningThenError = SketchScript.diagnostics(in: "A = (1, 2)\nSegment(5, B)",
                                                        existing: existing)
        #expect(warningThenError.first?.severity == .warning)
        #expect(warningThenError.last?.severity == .error)

        let count = SketchScript.diagnostics(in: "Midpoint(A, B, A)", existing: existing)
        #expect(count.contains { $0.severity == .error && $0.message.contains("takes 2 arguments") })

        let type = SketchScript.diagnostics(in: "Segment(5, B)", existing: existing)
        #expect(type.contains { $0.severity == .error && $0.message.contains("is not a point") })

        let duplicate = SketchScript.diagnostics(in: "A = (0, 0)\nA = (1, 1)")
        #expect(duplicate.contains { $0.severity == .error && $0.line == 2
            && $0.message.contains("defined twice") })

        let warning = SketchScript.diagnostics(in: "A = (1, 2)", existing: existing)
        #expect(warning.contains { $0.severity == .warning && $0.line == 1
            && $0.message.contains("already exists") })
        #expect(!warning.contains { $0.severity == .error })

        let template = SketchScript.diagnostics(in: "Segment(<#point#>, <#point#>)")
        #expect(template.isEmpty)
        let slot = SketchScript.diagnostics(in: "Segment(5, <#point#>)")
        #expect(slot.contains { $0.severity == .error && $0.message.contains("is not a point") })

        let swapped = SketchScript.diagnostics(in: "PerpendicularLine(l, A)", existing: existing)
        #expect(!swapped.contains { $0.severity == .error })
    }

    /// Verifies that syntax spans, context detection, bracket/quote matching
    /// and line starts follow the script grammar.
    @Test("syntax helpers classify spans and match pairs")
    func syntaxHelpers() {
        let source = "# comment\nA = Segment(1.5, \"hi\")"
        let spans = ScriptSyntax.spans(in: source)
        let ns = source as NSString
        func kind(at location: Int) -> ScriptSyntaxKind? {
            spans.first { NSLocationInRange(location, $0.range) }?.kind
        }
        #expect(kind(at: 2) == .comment)
        #expect(kind(at: ns.range(of: "A").location) == .identifier)
        #expect(kind(at: ns.range(of: "Segment").location) == .command)
        #expect(kind(at: ns.range(of: "1.5").location) == .number)
        #expect(kind(at: ns.range(of: "\"hi\"").location) == .string)

        let placeholder = "Segment(<#point#>) # tail"
        let placeholderSpans = ScriptSyntax.spans(in: placeholder)
        let pns = placeholder as NSString
        #expect(placeholderSpans.first {
            NSLocationInRange(pns.range(of: "<#point#>").location, $0.range)
        }?.kind == .placeholder)
        #expect(placeholderSpans.first {
            NSLocationInRange(pns.range(of: "# tail").location, $0.range)
        }?.kind == .comment)

        #expect(ScriptSyntax.context(in: "# hi", at: 3) == .comment)
        #expect(ScriptSyntax.context(in: "Text(1, 2, \"a#b\")", at: 13) == .string)
        #expect(ScriptSyntax.context(in: "Text(1, 2, \"a#b\")", at: 17) == .code)
        #expect(ScriptSyntax.context(in: "<#point#>", at: 4) == .code)

        let parens = "Segment(A, (1, 2))"
        let outer = ScriptSyntax.matchingPair(
            in: parens, selection: NSRange(location: 18, length: 0)
        )
        #expect(outer?.0 == NSRange(location: 7, length: 1))
        #expect(outer?.1 == NSRange(location: 17, length: 1))
        let inner = ScriptSyntax.matchingPair(
            in: parens, selection: NSRange(location: 11, length: 0)
        )
        #expect(inner?.0 == NSRange(location: 11, length: 1))
        #expect(inner?.1 == NSRange(location: 16, length: 1))
        #expect(ScriptSyntax.matchingPair(
            in: "Text(1, 2, \"(\")", selection: NSRange(location: 12, length: 0)
        ) == nil)
        let quotes = "\"hi\""
        let quotePair = ScriptSyntax.matchingPair(
            in: quotes, selection: NSRange(location: 4, length: 0)
        )
        #expect(quotePair?.0 == NSRange(location: 0, length: 1))
        #expect(quotePair?.1 == NSRange(location: 3, length: 1))
        #expect(ScriptSyntax.lineStarts(in: "a\nb\n") == [0, 2, 4])
    }

    /// Verifies that every syntax token keeps readable contrast on the light
    /// and dark editor backgrounds.
    @Test("syntax colours stay readable in light and dark appearance")
    func syntaxColourContrast() {
        func channel(_ value: Double) -> Double {
            return value <= 0.04045
                ? value / 12.92
                : pow((value + 0.055) / 1.055, 2.4)
        }
        func luminance(_ color: RGBA) -> Double {
            return 0.2126 * channel(color.r)
                + 0.7152 * channel(color.g)
                + 0.0722 * channel(color.b)
        }
        func contrast(_ first: RGBA, _ second: RGBA) -> Double {
            let a = luminance(first)
            let b = luminance(second)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
        let lightBackground = RGBA(hex: 0xFFFFFF)
        let darkBackground = RGBA(hex: 0x1E1E1E)
        for kind in ScriptSyntaxKind.allCases {
            #expect(contrast(RGBA(hex: kind.ink.light), lightBackground) >= 4.5)
            #expect(contrast(RGBA(hex: kind.ink.dark), darkBackground) >= 4.5)
        }
    }

    /// Verifies that the built-in script shortcuts cover every action and can
    /// round-trip through their chord representation.
    @Test("script shortcut defaults cover every action")
    func shortcutDefaults() {
        for action in ScriptKeyAction.allCases {
            #expect(!(ScriptKeyAction.defaultBindings[action] ?? []).isEmpty)
        }
        let tab = ScriptKeyChord(keyCode: 48, modifiers: 0, label: "⇥")
        #expect(ScriptKeyAction.defaultBindings[.acceptGhost]?.contains(tab) == true)
        #expect(ScriptKeyAction.defaultBindings[.acceptList]?.contains(tab) == true)
        #expect(ScriptKeyAction.defaultBindings[.dismiss]?.contains(
            ScriptKeyChord(keyCode: 53, modifiers: 0, label: "⎋")) == true)
    }

    /// Verifies that a radius circle and a distance measurement read the
    /// geometry the script described.
    @Test("a script builds a circle by radius and a distance")
    func circleAndMeasurement() throws {
        let model = SketchModel()
        let result = model.runScript("""
        A = (0, 0)
        B = (3, 4)
        c = Circle(A, 2)
        d = Distance(A, B)
        """)
        #expect(result.error == nil)

        let circle = try #require(model.objects.first { $0.label == "c" })
        let path = try #require(model.evaluated(circle.id).path)
        guard case .circle(_, let radius) = path else {
            Issue.record("The circle did not evaluate to a circle")
            return
        }
        #expect(abs(radius - 2) < 1e-9)

        let distance = try #require(model.objects.first { $0.label == "d" })
        let value = try #require(model.evaluated(distance.id).value)
        #expect(abs(value - 5) < 1e-9)
    }

    /// Verifies that coordinates are written and read in the canvas unit, so a
    /// script means the same thing after the unit changes.
    @Test("coordinates follow the canvas unit")
    func coordinatesFollowUnit() throws {
        let model = SketchModel()
        model.settings.lengthUnit = .inches
        let result = model.runScript("A = (1, 1)")
        #expect(result.error == nil)
        let a = try #require(model.objects.first { $0.label == "A" })
        let position = try #require(a.position)
        #expect(abs(position.x - 2.54) < 1e-9)
        #expect(abs(position.y - 2.54) < 1e-9)
    }

    /// Verifies that the sample sketch writes as a script that rebuilds its
    /// labelled points in a fresh document.
    @Test("the sample writes and rebuilds its points")
    func sampleRoundTrip() throws {
        let source = SketchModel.sample()
        let script = source.scriptText()
        #expect(script.contains("A = ("))

        let copy = SketchModel()
        let result = copy.runScript(script)
        #expect(result.error == nil)

        for object in source.objects where object.isPointLike && !object.label.isEmpty {
            guard let position = object.position else {
                continue
            }
            let rebuilt = try #require(copy.objects.first { $0.label == object.label },
                                       "Missing \(object.label)")
            let rebuiltPosition = try #require(rebuilt.position)
            #expect(rebuiltPosition.distance(to: position) < 1e-5)
        }
    }

    /// Verifies that quoted text survives the writer and parser, including a
    /// backslash and a quote.
    @Test("quoted text round-trips")
    func quotedText() throws {
        let model = SketchModel()
        let result = model.runScript(#"Text(1, 2, "a \"quoted\" path \\ end")"#)
        #expect(result.error == nil)
        let caption = try #require(model.objects.first { object in
            if case .caption = object.kind {
                return true
            }
            return false
        })
        guard case .caption(let text) = caption.kind else {
            Issue.record("The caption did not store text")
            return
        }
        #expect(text == "a \"quoted\" path \\ end")
    }

    /// Verifies that every canonical spelling and alias resolves to its
    /// command, whatever the case, and that no two share a spelling.
    @Test("the command registry resolves every spelling once")
    func commandRegistryIsUnique() {
        var seen: [String: ScriptCommandID] = [:]
        for command in ScriptCatalog.commands {
            for spelling in [command.name] + command.aliases {
                let key = spelling.lowercased()
                #expect(seen[key] == nil, "Duplicate spelling \(spelling)")
                seen[key] = command.id
                #expect(ScriptCatalog.command(named: spelling)?.id == command.id)
                #expect(ScriptCatalog.command(named: spelling.uppercased())?.id == command.id)
            }
        }
    }

    /// Verifies that every command id has one description and one lookup.
    @Test("every command id is described once")
    func commandIDsAreUnique() {
        let ids = ScriptCatalog.commands.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ScriptCommandID.allCases {
            #expect(ScriptCatalog.command(id: id) != nil)
        }
    }

    /// Verifies that every measurement kind has a command, and that every
    /// measurement command names its kind.
    @Test("every measurement kind has a command")
    func measurementKindsAreCovered() {
        for kind in MeasureKind.allCases {
            #expect(ScriptCatalog.commands.contains { $0.measureKind == kind })
        }
        for command in ScriptCatalog.commands where command.produces == .measurement {
            #expect(command.measureKind != nil)
        }
    }

    /// Verifies the one variadic command and the optional argument tails.
    @Test("the registry records variadic and optional arguments")
    func registryArgumentShapes() {
        #expect(ScriptCatalog.command(named: "polygon")?.variadic == true)
        #expect(ScriptCatalog.command(named: "Polygon")?.minimumArgumentCount == 3)
        #expect(ScriptCatalog.command(named: "intersect")?.optionalCount == 1)
        #expect(ScriptCatalog.command(named: "Tangent")?.optionalCount == 1)
    }

    /// Verifies that completion sees valid labels with their product and the
    /// selection flag, and skips labels that are not script identifiers.
    @Test("completion snapshots labelled objects and their kinds")
    func completionObjectSnapshot() throws {
        let model = SketchModel()
        let a = model.add(kind: .freePoint, label: "A",
                          position: Vec2(0, 0), silent: true)
        let b = model.add(kind: .freePoint, label: "B",
                          position: Vec2(2, 0), silent: true)
        _ = model.add(kind: .segment(a: a, b: b), label: "s", silent: true)
        _ = model.add(kind: .circle(center: a, through: b), label: "c", silent: true)
        _ = model.add(kind: .caption("note"), label: "with space", silent: true)
        model.select(a)
        let summaries = model.scriptCompletionObjects()
        let summary = try #require(summaries.first { $0.label == "A" })
        #expect(summary.product == .point)
        #expect(summary.isSelected)
        #expect(summaries.contains { $0.product == .straight })
        #expect(summaries.contains { $0.product == .circle })
        #expect(!summaries.contains { $0.label == "with space" })
    }
}
