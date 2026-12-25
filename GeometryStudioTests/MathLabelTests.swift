// Tests for math label parsing and runs.

import Testing
@testable import GeometryStudio

@Suite("Math labels")
struct MathLabelTests {
    /// Verifies that plain text parses to a single normal run, matching
    /// `plainText`.
    @Test("plain text passes through")
    func plain() {
        #expect(MathLabel.parse("ABC") == [MathLabelRun(text: "ABC", script: .normal)])
        #expect(MathLabel.plainText("ABC") == "ABC")
    }

    /// Verifies that `^` and `_{}` scripts split into their own runs, with the
    /// text between them staying in one normal run.
    @Test("scripts keep their run")
    func scripts() {
        let runs = MathLabel.parse("A^2 + B_{1}")
        #expect(runs == [
            MathLabelRun(text: "A", script: .normal),
            MathLabelRun(text: "2", script: .superscript),
            MathLabelRun(text: " + B", script: .normal),
            MathLabelRun(text: "1", script: .sub)
        ])
    }

    /// Verifies that Greek commands become characters, with adjacent commands
    /// merging into one normal run.
    @Test("Greek commands become characters")
    func greek() {
        #expect(MathLabel.parse("\\alpha\\beta") == [MathLabelRun(text: "αβ", script: .normal)])
        #expect(MathLabel.plainText("\\Omega") == "Ω")
    }

    /// Verifies that `\overline{AB}` puts U+0305 after each letter while
    /// `\widehat{AB}` puts a single U+0361 after the first.
    @Test("overline and arc add combining marks")
    func decorations() {
        #expect(MathLabel.plainText("\\overline{AB}") == "A\u{0305}B\u{0305}")
        #expect(MathLabel.plainText("\\widehat{AB}") == "A\u{0361}B")
    }

    /// Verifies that an unknown command keeps its letters without the backslash,
    /// and that escaped braces print literally.
    @Test("unknown commands keep their letters")
    func unknown() {
        #expect(MathLabel.plainText("\\foo") == "foo")
        #expect(MathLabel.plainText("\\{x\\}") == "{x}")
    }
}

/// Tests for the cached canvas label builder.
@MainActor
@Suite("Math label cache")
struct MathLabelCacheTests {
    /// Verifies the cached attributed text matches a direct build and stays
    /// stable across repeated lookups, which the canvas relies on during redraws.
    @Test("cached attributed text matches a direct build")
    func cachedMatchesDirect() {
        let fonts = MathLabelStyle.measure.fonts
        let direct = MathLabel.attributed("x^{2}", base: fonts.base, script: fonts.script,
                                          superscriptOffset: 5, subscriptOffset: -2)
        let first = MathLabel.cachedAttributed("x^{2}", style: .measure)
        let second = MathLabel.cachedAttributed("x^{2}", style: .measure)
        #expect(first == direct)
        #expect(second == direct)
    }
}
