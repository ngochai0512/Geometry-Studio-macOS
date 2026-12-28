// Script completion: context scanning, ranking, templates and insertion.

import Foundation
import Testing
@testable import GeometryStudio

@Suite("Script completion")
struct ScriptCompletionTests {

    /// Returns the completion context at an offset, defaulting to the end.
    private func context(_ source: String, at offset: Int? = nil) -> ScriptCompletionContext? {
        let position = offset ?? source.count
        let caret = source.index(source.startIndex, offsetBy: position)
        return ScriptCompletion.context(in: source, caret: caret)
    }

    /// Returns suggestions for a source string.
    private func complete(_ source: String, at offset: Int? = nil,
                          objects: [ScriptObjectSummary] = [],
                          bindings: [ScriptObjectSummary] = [],
                          recent: [ScriptCommandID] = []) -> [ScriptCompletionSuggestion] {
        guard let resolved = context(source, at: offset) else {
            return []
        }
        return ScriptCompletion.suggestions(for: resolved, objects: objects,
                                            bindings: bindings, recent: recent)
    }

    /// Returns the titles of suggestions for a source string.
    private func titles(_ source: String, at offset: Int? = nil,
                        objects: [ScriptObjectSummary] = [],
                        bindings: [ScriptObjectSummary] = [],
                        recent: [ScriptCommandID] = []) -> [String] {
        complete(source, at: offset, objects: objects, bindings: bindings,
                 recent: recent).map(\.title)
    }

    // MARK: - Contexts

    /// Verifies that a statement head and the value after `=` are told apart
    /// and that the prefix is the part of the identifier before the caret.
    @Test("statement heads and values are recognised")
    func statementPositions() {
        let head = context("se", at: 2)
        #expect(head?.position == .statement)
        #expect(head?.prefix == "se")

        let value = context("s = se", at: 6)
        #expect(value?.position == .afterEquals)
        #expect(value?.prefix == "se")
    }

    /// Verifies that calls, nested calls, argument indexes, variadic arguments
    /// and coordinate pairs each produce the right position.
    @Test("arguments, nesting and coordinate pairs are recognised")
    func argumentContexts() {
        let first = context("Segment(", at: 8)
        #expect(first?.position == .argument(command: .segment, index: 0))
        #expect(first?.prefix == "")

        let second = context("Segment(A, ", at: 11)
        #expect(second?.position == .argument(command: .segment, index: 1))

        let nested = context("PerpendicularLine(A, Line(", at: 26)
        #expect(nested?.position == .argument(command: .line, index: 0))

        let variadic = context("Polygon(A, ", at: 11)
        #expect(variadic?.position == .argument(command: .polygon, index: 1))

        let coordinate = context("A = (1, ", at: 8)
        #expect(coordinate?.position == .coordinates)
    }

    /// Verifies that the replacement range covers the whole identifier even
    /// when the caret sits in its middle.
    @Test("the replacement range covers the whole identifier")
    func midTokenRange() throws {
        let source = "s = Seg(A, B)"
        let head = try #require(context(source, at: 6))
        #expect(head.prefix == "Se")
        #expect(head.token == "Seg")
        #expect(source[head.replacementRange] == "Seg")
        #expect(head.position == .afterEquals)
    }

    /// Verifies that quotes, comments and numbers suppress completion.
    @Test("quotes, comments and numbers suppress completion")
    func suppression() {
        #expect(context("Text(1, 2, \"abc") == nil)
        #expect(context("Function(\"x\") # not") == nil)
        #expect(context("Segment(A, B) # comment") == nil)
        #expect(context("123") == nil)
        #expect(context("Segment(A, 12") == nil)
        // A `#` inside a closing quoted argument is not a comment.
        #expect(context("Text(1, 2, \"# not a comment\"")?.position
                == .argument(command: .text, index: 2))
    }

    // MARK: - Ranking

    /// Verifies that a prefix puts the matching command first.
    @Test("a prefix ranks its command first")
    func prefixRanking() {
        #expect(titles("se").first == "Segment")
    }

    /// Verifies that equal prefix matches sort by shorter name and then
    /// alphabetically, as the plan describes.
    @Test("prefix matches sort shortest first, then alphabetically")
    func prefixOrder() {
        let result = titles("pr")
        #expect(Array(result.prefix(4)) == [
            "Perimeter",
            "ParallelLine",
            "PerpendicularLine",
            "PerpendicularBisector"
        ])
    }

    /// Verifies that aliases resolve to the canonical command and the detail
    /// mentions the alias that matched.
    @Test("aliases resolve to their canonical commands")
    func aliases() throws {
        #expect(titles("plot").first == "Function")
        #expect(titles("caption").first == "Text")
        #expect(titles("perpendicular").first == "PerpendicularLine")
        let plot = try #require(complete("plot").first)
        #expect(plot.title == "Function")
        #expect(plot.detail.contains("Plot"))
    }

    /// Verifies that an explicit empty query lists commands alphabetically.
    @Test("an empty query lists commands alphabetically")
    func emptyQueryOrder() {
        let result = titles("")
        #expect(result.first == "Abscissa")
        let sorted = result.sorted { $0.lowercased() < $1.lowercased() }
        #expect(result == sorted)
    }

    /// Verifies that ghost text appends only the missing suffix of a matching
    /// title and stays empty for empty queries or non-prefix alias matches.
    @Test("ghost suffix completes prefix matches only")
    func ghostSuffix() throws {
        let segment = try #require(complete("se").first { $0.title == "Segment" })
        #expect(ScriptCompletion.ghostSuffix(for: segment, prefix: "se") == "gment")
        #expect(ScriptCompletion.ghostSuffix(for: segment, prefix: "SE") == "gment")
        #expect(ScriptCompletion.ghostSuffix(for: segment, prefix: "") == nil)
        #expect(ScriptCompletion.ghostSuffix(for: segment, prefix: "Segment") == nil)
        let plot = try #require(complete("plot").first)
        #expect(plot.title == "Function")
        #expect(ScriptCompletion.ghostSuffix(for: plot, prefix: "plot") == nil)
    }

    /// Verifies that a non-prefix subsequence and a camel-case initialism
    /// still match, while an unrelated query returns nothing.
    @Test("subsequences match and unrelated text does not")
    func subsequences() {
        let matches = titles("pln")
        #expect(matches.contains("ParallelLine"))
        #expect(matches.contains("PerpendicularLine"))
        #expect(titles("pb").first == "PerpendicularBisector")
        #expect(titles("zzz").isEmpty)
    }

    /// Verifies that a single character only matches a prefix, so typing inside
    /// an argument does not pull in unrelated commands by subsequence.
    @Test("a single character matches only prefixes")
    func singleCharacterPrefix() {
        #expect(titles("q").isEmpty)
        #expect(titles("p").contains("Point"))
    }

    /// Verifies that an accepted command's recency breaks a prefix tie.
    @Test("recent commands break prefix ties")
    func recentRanking() {
        #expect(titles("pr").first == "Perimeter")
        #expect(titles("pr", recent: [.perpendicularBisector]).first
                == "PerpendicularBisector")
    }

    /// Verifies that the list never grows past the cap.
    @Test("the list caps at twelve rows")
    func suggestionCap() {
        let objects = (0..<30).map {
            ScriptObjectSummary(label: "P\($0)", product: .point)
        }
        let result = complete("Segment(", objects: objects)
        #expect(result.count == ScriptCompletion.maximumSuggestionCount)
    }

    // MARK: - Kinds and objects

    /// Verifies that an argument position ranks compatible object kinds and
    /// nested commands above mismatched ones, without hiding them.
    @Test("argument kinds rank compatible suggestions first")
    func kindFiltering() throws {
        let objects = [
            ScriptObjectSummary(label: "A", product: .point),
            ScriptObjectSummary(label: "s", product: .straight),
            ScriptObjectSummary(label: "c", product: .circle),
            ScriptObjectSummary(label: "d", product: .measurement)
        ]
        let point = complete("Segment(", objects: objects)
        let aIndex = try #require(point.firstIndex { $0.title == "A" })
        let sIndex = try #require(point.firstIndex { $0.title == "s" })
        #expect(aIndex < sIndex)
        #expect(point.contains { $0.title == "Midpoint" })
        #expect(point.first?.detail == "point")

        let straight = complete("PerpendicularLine(A, ", objects: objects)
        #expect(straight.first?.title == "s")
        #expect(straight.contains { $0.title == "Line" })

        let path = complete("Intersect(Line(A, B), ", objects: objects)
        #expect(Array(path.prefix(2).map(\.title)) == ["c", "s"])

        let circle = complete("Circle(A, ", objects: objects)
        #expect(circle.first?.title == "A")

        let polygon = complete("Polygon(A, ", objects: objects)
        #expect(polygon.first?.title == "A")
    }

    /// Verifies that number, text, optional and out-of-range arguments offer
    /// no identifier suggestions.
    @Test("non-name arguments offer no suggestions")
    func suppressedArgumentKinds() {
        #expect(titles("Point(").isEmpty)
        #expect(titles("Text(1, 2, ").isEmpty)
        #expect(titles("Function(").isEmpty)
        #expect(titles("Intersect(A, B, ").isEmpty)
        #expect(titles("Point(1, 2, ").isEmpty)
    }

    /// Verifies that objects and earlier bindings are each offered once.
    @Test("objects and bindings are offered once")
    func objectsAndBindings() {
        let objects = [ScriptObjectSummary(label: "A", product: .point)]
        let bindings = [
            ScriptObjectSummary(label: "A", product: .point),
            ScriptObjectSummary(label: "B", product: .point)
        ]
        let result = complete("Segment(", objects: objects, bindings: bindings)
        #expect(result.filter { $0.title == "A" }.count == 1)
        #expect(result.contains { $0.title == "B" })
    }

    /// Verifies that selection breaks ties between equal objects.
    @Test("the current selection breaks object ties")
    func selectionBoost() {
        let objects = [
            ScriptObjectSummary(label: "P", product: .point),
            ScriptObjectSummary(label: "Q", product: .point, isSelected: true)
        ]
        #expect(titles("Segment(", objects: objects).first == "Q")
    }

    /// Verifies that labels match without case or diacritics but insert the
    /// exact stored spelling.
    @Test("labels match folded and insert exactly")
    func foldedLabels() throws {
        let objects = [ScriptObjectSummary(label: "Ă", product: .point)]
        let result = complete("Segment(a", objects: objects)
        let first = try #require(result.first)
        #expect(first.title == "Ă")
        #expect(first.template.text == "Ă")
    }

    /// Verifies that earlier complete lines supply bound names with products
    /// inferred from their expressions, ignoring comments and the caret line.
    @Test("earlier lines supply bindings with inferred products")
    func boundNames() {
        let source = "A = (1, 2)\ns = Segment(A, (3, 4))\nSegment("
        let bindings = ScriptCompletion.bindings(in: source, before: source.endIndex)
        #expect(bindings.map(\.label) == ["A", "s"])
        #expect(bindings.first?.product == .point)
        #expect(bindings.last?.product == .straight)

        let result = complete(source, bindings: bindings)
        #expect(result.contains { $0.title == "A" })
        #expect(result.contains { $0.title == "s" })

        let commented = "A = (1, 2) # first\n# B = (3, 4)\nC = Circle(A, 2)\nS"
        let second = ScriptCompletion.bindings(in: commented, before: commented.endIndex)
        #expect(second.map(\.label) == ["A", "C"])
        #expect(second.last?.product == .circle)
    }

    /// Verifies coordinate bindings use the point form while command calls
    /// with inline coordinates or pipes in text do not become bindings.
    @Test("coordinate bindings do not capture command calls")
    func coordinateBindings() {
        let source = """
        A(1|2)
        B:(3, 4)
        C = (5|6)
        Segment(A, (7|8))
        Text(1, 2, "a|b")
        S
        """
        let bindings = ScriptCompletion.bindings(in: source, before: source.endIndex)
        #expect(bindings.map(\.label) == ["A", "B", "C"])
        #expect(bindings.allSatisfy { $0.product == .point })
        #expect(context("A(1|", at: 4)?.position == .coordinates)
        #expect(context("Segm(", at: 5)?.position == .argument(command: nil, index: 0))
    }

    // MARK: - Templates

    /// Verifies the exact template text for representative commands.
    @Test("templates snapshot for representative commands")
    func templateSnapshots() {
        func text(_ name: String) -> String? {
            guard let command = ScriptCatalog.command(named: name) else {
                return nil
            }
            return ScriptCompletion.template(for: command).text
        }
        #expect(text("Segment") == "Segment(<#point#>, <#point#>)")
        #expect(text("Point") == "Point(<#x#>, <#y#>)")
        #expect(text("Circle") == "Circle(<#center#>, <#point or radius#>)")
        #expect(text("Function") == "Function(\"<#expression#>\")")
        #expect(text("Text") == "Text(<#x#>, <#y#>, \"<#caption#>\")")
        #expect(text("Intersect") == "Intersect(<#path#>, <#path#>)")
        #expect(text("Polygon") == "Polygon(<#point#>, <#point#>, <#point#>)")
        #expect(text("Tangent") == "Tangent(<#object#>, <#object#>)")
        #expect(text("AngleBisector") == "AngleBisector(<#point#>, <#vertex#>, <#point#>)")
        #expect(text("Angle") == "Angle(<#first point#>, <#vertex#>, <#second point#>)")
        #expect(text("Arc") == "Arc(<#circle#>, <#start point#>, <#end point#>)")
    }

    /// Verifies the exact template text for every command id, so adding a
    /// command forces a deliberate template decision.
    @Test("every command template is snapshotted")
    func allTemplateSnapshots() {
        let expected: [String: String] = [
            "Point": "Point(<#x#>, <#y#>)",
            "Segment": "Segment(<#point#>, <#point#>)",
            "Ray": "Ray(<#point#>, <#point#>)",
            "Line": "Line(<#point#>, <#point#>)",
            "Midpoint": "Midpoint(<#point#>, <#point#>)",
            "Intersect": "Intersect(<#path#>, <#path#>)",
            "PerpendicularLine": "PerpendicularLine(<#point#>, <#straight object#>)",
            "ParallelLine": "ParallelLine(<#point#>, <#straight object#>)",
            "AngleBisector": "AngleBisector(<#point#>, <#vertex#>, <#point#>)",
            "PerpendicularBisector": "PerpendicularBisector(<#point#>, <#point#>)",
            "Circle": "Circle(<#center#>, <#point or radius#>)",
            "Arc": "Arc(<#circle#>, <#start point#>, <#end point#>)",
            "ArcThrough": "ArcThrough(<#point#>, <#point#>, <#point#>)",
            "Polygon": "Polygon(<#point#>, <#point#>, <#point#>)",
            "Angle": "Angle(<#first point#>, <#vertex#>, <#second point#>)",
            "Vector": "Vector(<#point#>, <#point#>)",
            "Tangent": "Tangent(<#object#>, <#object#>)",
            "RadicalAxis": "RadicalAxis(<#circle#>, <#circle#>)",
            "Distance": "Distance(<#point#>, <#point#>)",
            "Length": "Length(<#path#>)",
            "Perimeter": "Perimeter(<#polygon#>)",
            "Circumference": "Circumference(<#circle#>)",
            "AngleMeasure": "AngleMeasure(<#point#>, <#point#>, <#point#>)",
            "ArcAngle": "ArcAngle(<#arc#>)",
            "ArcLength": "ArcLength(<#arc#>)",
            "Area": "Area(<#path#>)",
            "Radius": "Radius(<#circle#>)",
            "Ratio": "Ratio(<#path#>, <#path#>)",
            "Coordinates": "Coordinates(<#point#>)",
            "Abscissa": "Abscissa(<#point#>)",
            "Ordinate": "Ordinate(<#point#>)",
            "PolarDistance": "PolarDistance(<#point#>)",
            "PolarDirection": "PolarDirection(<#point#>)",
            "CoordinateDistance": "CoordinateDistance(<#point#>, <#point#>)",
            "Equation": "Equation(<#path#>)",
            "Slope": "Slope(<#straight object#>)",
            "Function": "Function(\"<#expression#>\")",
            "Text": "Text(<#x#>, <#y#>, \"<#caption#>\")"
        ]
        for command in ScriptCatalog.commands {
            #expect(ScriptCompletion.template(for: command).text == expected[command.name],
                    "template for \(command.name)")
        }
        #expect(expected.count == ScriptCatalog.commands.count)
    }

    /// Verifies that every command has a call template with one slot per
    /// required argument and a non-empty signature.
    @Test("every command has a complete template")
    func allTemplates() throws {
        for id in ScriptCommandID.allCases {
            let command = try #require(ScriptCatalog.command(id: id))
            let template = ScriptCompletion.template(for: command)
            #expect(template.text.hasPrefix(command.name + "("))
            #expect(template.text.hasSuffix(")"))
            #expect(template.slotRanges.count == command.minimumArgumentCount)
            #expect(template.slotLabels.allSatisfy { !$0.isEmpty })
            #expect(!ScriptCompletion.signature(for: command).isEmpty)
        }
    }

    /// Verifies that a text slot sits inside the inserted quotes.
    @Test("text slots select inside the quotes")
    func textSlotInsideQuotes() throws {
        let command = try #require(ScriptCatalog.command(named: "Function"))
        let template = ScriptCompletion.template(for: command)
        let slot = try #require(template.firstSlot)
        #expect(String(template.text[template.text.startIndex..<slot.lowerBound])
                == "Function(\"")
        #expect(String(template.text[slot.upperBound...]) == "\")")
        #expect(template.slotLabels == ["expression"])
    }

    // MARK: - Applying

    /// Verifies that accepting a command replaces the typed token and selects
    /// its first slot.
    @Test("accepting a command replaces the token and selects the first slot")
    func applyingCommand() throws {
        let source = "se"
        let tokenContext = try #require(context(source))
        let suggestion = try #require(complete(source).first)
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "Segment(<#point#>, <#point#>)")
        #expect(edit.slots.count == 2)
        #expect(String(edit.text[edit.slots[0]]) == "<#point#>")
        #expect(String(edit.text[edit.slots[1]]) == "<#point#>")
        #expect(edit.caret == edit.slots[0].lowerBound)
        #expect(edit.text.distance(from: edit.text.startIndex, to: edit.caret) == 8)
    }

    /// Verifies that accepting a text argument puts the caret inside quotes.
    @Test("accepting a text command selects inside the quotes")
    func applyingTextCommand() throws {
        let source = "fu"
        let tokenContext = try #require(context(source))
        let suggestion = try #require(complete(source).first)
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "Function(\"<#expression#>\")")
        #expect(edit.slots.count == 1)
        #expect(edit.caret == edit.slots[0].lowerBound)
        #expect(String(edit.text[..<edit.caret].suffix(1)) == "\"")
    }

    /// Verifies that accepting an object inserts its label with no slots.
    @Test("accepting an object inserts its label without slots")
    func applyingObject() throws {
        let source = "Segment("
        let objects = [ScriptObjectSummary(label: "A", product: .point)]
        let tokenContext = try #require(context(source))
        let suggestion = try #require(complete(source, objects: objects).first)
        #expect(suggestion.title == "A")
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "Segment(A")
        #expect(edit.slots.isEmpty)
        #expect(edit.caret == edit.text.endIndex)
    }

    /// Verifies that accepting replaces only the identifier under the caret,
    /// keeping the rest of the line intact.
    @Test("accepting keeps the surrounding line text")
    func applyingMidLine() throws {
        let source = "s = Seg"
        let tokenContext = try #require(context(source))
        let suggestion = try #require(complete(source).first)
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "s = Segment(<#point#>, <#point#>)")
        #expect(edit.caret == edit.slots[0].lowerBound)
        #expect(edit.replacement == "Segment(<#point#>, <#point#>)")
        #expect(source[edit.replacedRange] == "Seg")
    }

    /// Verifies that accepting inside a multi-line script replaces only the
    /// token and keeps every other line intact, with slots measured in the new
    /// full text.
    @Test("accepting inside a multi-line script keeps the rest intact")
    func applyingInsideScript() throws {
        let source = "# Geometry Studio script\n# One command per line\n\nLine\nA = (1, 2)\n"
        let line = try #require(source.range(of: "Line"))
        let caretOffset = source.distance(from: source.startIndex, to: line.upperBound)
        let tokenContext = try #require(context(source, at: caretOffset))
        let suggestion = try #require(complete(source, at: caretOffset).first)
        #expect(suggestion.title == "Line")
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "# Geometry Studio script\n# One command per line\n\nLine(<#point#>, <#point#>)\nA = (1, 2)\n")
        #expect(edit.replacement == "Line(<#point#>, <#point#>)")
        #expect(source[edit.replacedRange] == "Line")
        #expect(edit.slots.count == 2)
        #expect(String(edit.text[edit.slots[0]]) == "<#point#>")
        #expect(String(edit.text[edit.slots[1]]) == "<#point#>")
        #expect(edit.caret == edit.slots[0].lowerBound)
    }

    /// Verifies that empty parentheses the user already typed are filled with
    /// the template instead of becoming a second pair.
    @Test("empty parentheses are reused for the template")
    func mergingEmptyParens() throws {
        let source = "Segment()"
        let tokenContext = try #require(context(source, at: 7))
        let suggestion = try #require(complete(source, at: 7).first)
        #expect(suggestion.title == "Segment")
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "Segment(<#point#>, <#point#>)")
        #expect(edit.slots.count == 2)
        #expect(edit.caret == edit.slots[0].lowerBound)
        #expect(edit.replacement == "Segment(<#point#>, <#point#>)")
        #expect(source[edit.replacedRange] == "Segment()")
    }

    /// Verifies that existing non-empty arguments are left untouched.
    @Test("existing arguments are kept when the name is completed")
    func mergingExistingArguments() throws {
        let source = "Segment(A, B)"
        let tokenContext = try #require(context(source, at: 7))
        let suggestion = try #require(complete(source, at: 7).first)
        let edit = ScriptCompletion.applying(suggestion, to: source,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "Segment(A, B)")
        #expect(edit.slots.isEmpty)
        #expect(edit.text.distance(from: edit.text.startIndex, to: edit.caret) == 7)
        #expect(edit.replacement == "Segment")
        #expect(source[edit.replacedRange] == "Segment")
    }

    /// Verifies that spaces before the parentheses and a partial name still
    /// merge cleanly.
    @Test("merging tolerates spaces and partial names")
    func mergingSpacedParens() throws {
        let spaced = "Segment ( )"
        let tokenContext = try #require(context(spaced, at: 7))
        let suggestion = try #require(complete(spaced, at: 7).first)
        let edit = ScriptCompletion.applying(suggestion, to: spaced,
                                             replacing: tokenContext.replacementRange)
        #expect(edit.text == "Segment(<#point#>, <#point#>)")
        #expect(edit.slots.count == 2)

        let partial = "Seg()"
        let partialContext = try #require(context(partial, at: 3))
        let partialSuggestion = try #require(complete(partial, at: 3).first)
        let partialEdit = ScriptCompletion.applying(partialSuggestion, to: partial,
                                                    replacing: partialContext.replacementRange)
        #expect(partialEdit.text == "Segment(<#point#>, <#point#>)")
        #expect(partialEdit.slots.count == 2)

        let filled = "Segment (A)"
        let filledContext = try #require(context(filled, at: 7))
        let filledSuggestion = try #require(complete(filled, at: 7).first)
        let filledEdit = ScriptCompletion.applying(filledSuggestion, to: filled,
                                                   replacing: filledContext.replacementRange)
        #expect(filledEdit.text == "Segment (A)")
        #expect(filledEdit.slots.isEmpty)
    }

    /// Verifies the placeholder scanner and line helper used by Tab stops and
    /// the Run guard.
    @Test("placeholder helpers find slots and their line")
    func snippetHelpers() throws {
        let text = "Segment(<#point#>, <#point#>)\nText(1, 2, \"<#caption#>\")"
        let ranges = ScriptSnippet.placeholderRanges(in: text)
        #expect(ranges.map { String(text[$0]) } == [
            "<#point#>", "<#point#>", "<#caption#>"
        ])
        #expect(ScriptSnippet.hasPlaceholder(text))
        #expect(!ScriptSnippet.hasPlaceholder("Segment(A, B)"))
        let start = try #require(text.range(of: "Text")).lowerBound
        let line = ScriptSnippet.lineRange(in: text, containing: start)
        #expect(String(text[line]) == "Text(1, 2, \"<#caption#>\")")
        #expect(ScriptSnippet.placeholderRanges(in: "Segment(<#point").isEmpty)
        #expect(ScriptSnippet.placeholderRanges(in: "").isEmpty)
        let crossLine = "Segment(<#point\nNext(<#point#>)"
        #expect(ScriptSnippet.placeholderRanges(in: crossLine)
            .map { String(crossLine[$0]) } == ["<#point#>"])

        // Comments and unclosed markers are ignored; quoted placeholders remain.
        let commented = "# <#comment#>\nSegment(<#point#>) # <#tail#>"
        #expect(ScriptSnippet.placeholderRanges(in: commented)
            .map { String(commented[$0]) } == ["<#point#>"])
        let unclosed = "# <#point\nSegment(<#point#>)"
        #expect(ScriptSnippet.placeholderRanges(in: unclosed)
            .map { String(unclosed[$0]) } == ["<#point#>"])
        let quoted = "Text(1, 2, \"# <#caption#>\")"
        #expect(ScriptSnippet.placeholderRanges(in: quoted)
            .map { String(quoted[$0]) } == ["<#caption#>"])
    }

    /// Verifies that the initial caret skips leading comment lines and stops
    /// before the first command or blank line.
    @Test("initial caret follows the leading comments")
    func initialCaretOffset() {
        let script = "# Geometry Studio script\n# One command per line\n\n(1, 2)\n"
        let offset = ScriptSnippet.offsetAfterLeadingComments(in: script)
        #expect(offset == 48)
        let index = script.utf16.index(script.utf16.startIndex, offsetBy: offset)
        let rest = String(script[index...])
        #expect(rest.hasPrefix("\n(1, 2)"))

        #expect(ScriptSnippet.offsetAfterLeadingComments(in: "# only") == 6)
        #expect(ScriptSnippet.offsetAfterLeadingComments(in: "# a\n# b\n") == 8)
        #expect(ScriptSnippet.offsetAfterLeadingComments(in: "A = (1, 2)") == 0)
        #expect(ScriptSnippet.offsetAfterLeadingComments(in: "") == 0)
    }

    /// Verifies the pure Tab/Shift-Tab and Escape selection rules used by the
    /// editor, without needing a text view.
    @Test("snippet selection helpers step and finish")
    func snippetSelectionHelpers() {
        let text = "Segment(<#point#>, <#point#>)"
        let first = ScriptSnippet.nextPlaceholderSelection(
            in: text,
            selection: NSRange(location: 0, length: 0),
            forward: true
        )
        #expect(first == NSRange(location: 8, length: 9))
        let second = ScriptSnippet.nextPlaceholderSelection(
            in: text,
            selection: NSRange(location: 8, length: 9),
            forward: true
        )
        #expect(second == NSRange(location: 19, length: 9))
        let end = ScriptSnippet.nextPlaceholderSelection(
            in: text,
            selection: NSRange(location: 19, length: 9),
            forward: true
        )
        #expect(end == NSRange(location: 29, length: 0))
        #expect(ScriptSnippet.nextPlaceholderSelection(
            in: text,
            selection: NSRange(location: 29, length: 0),
            forward: true
        ) == nil)
        #expect(ScriptSnippet.nextPlaceholderSelection(
            in: text,
            selection: NSRange(location: 29, length: 0),
            forward: false
        ) == NSRange(location: 19, length: 9))
        #expect(ScriptSnippet.snippetEndSelection(
            in: text,
            selection: NSRange(location: 8, length: 9)
        ) == NSRange(location: 29, length: 0))
        #expect(ScriptSnippet.snippetEndSelection(
            in: text,
            selection: NSRange(location: 29, length: 0)
        ) == nil)
        #expect(ScriptSnippet.nextPlaceholderSelection(
            in: "Segment(A, B)",
            selection: NSRange(location: 3, length: 0),
            forward: true
        ) == nil)
    }
}
