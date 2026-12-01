// Tests for the expression parser and its evaluation.

import Testing
@testable import GeometryStudio

@Suite("Expression parser")
struct ExpressionTests {
    /// Evaluates an expression at the given `x` and angle unit.
    /// Returns nil when the source does not parse or the result is undefined.
    private func value(_ source: String, x: Double = 0, unit: AngleUnit = .radians) throws -> Double? {
        var expression = try #require(Expression(source))
        expression.setAngleUnit(unit)
        return expression.evaluate(x: x)
    }

    /// Verifies that multiplication binds before addition, `^` is
    /// right-associative and unary minus applies.
    @Test("operator precedence and associativity")
    func precedence() throws {
        #expect(try value("1+2*3") == 7)
        #expect(try value("(1+2)*3") == 9)
        #expect(try value("2^3^2") == 512)
        #expect(try value("-3+5") == 2)
    }

    /// Verifies the built-in `sqrt`, `abs` and `ln` functions.
    @Test("built-in functions")
    func functions() throws {
        #expect(try value("sqrt(9)") == 3)
        #expect(try value("abs(-2)") == 2)
        #expect(abs(try #require(try value("ln(e)")) - 1) < 1e-12)
    }

    /// Verifies that trigonometry honours the unit, so `sin(90)` is 1 in degrees.
    @Test("trigonometry follows the angle unit")
    func angleUnit() throws {
        #expect(abs(try #require(try value("sin(0)")) - 0) < 1e-12)
        #expect(abs(try #require(try value("sin(90)", unit: .degrees)) - 1) < 1e-12)
        #expect(abs(try #require(try value("cos(180)", unit: .degrees)) + 1) < 1e-12)
        #expect(abs(try #require(try value("sin(pi/2)")) - 1) < 1e-12)
    }

    /// Verifies implicit multiplication, unparenthesised applications and `y =` forms.
    @Test("implicit multiplication and unparenthesised functions")
    func implicitForms() throws {
        #expect(try value("2x+1", x: 3) == 7)
        #expect(try value("2(x+1)", x: 2) == 6)
        #expect(abs(try #require(try value("sin x", x: .pi / 2)) - 1) < 1e-12)
        #expect(abs(try #require(try value("2sin x", x: .pi / 2)) - 2) < 1e-12)
        #expect(abs(try #require(try value("f(x)=sin x", x: .pi / 2)) - 1) < 1e-12)
        #expect(try value("y = 2x+1", x: 3) == 7)
    }

    /// Verifies that leftover tokens and truncated sources are rejected, not dropped.
    @Test("unconsumed tokens are rejected, not silently dropped")
    func trailingTokens() throws {
        #expect(try value("2x+1", x: 10) == 21)
        #expect(try value("2x+1)") == nil)
        #expect(try value("1+") == nil)
    }

    /// Verifies that the `x` argument is bound inside the expression.
    @Test("x is bound from the argument")
    func xBinding() throws {
        #expect(try value("x*2", x: 3) == 6)
    }

    /// Verifies that division by zero, `ln(0)`, a negative square root and
    /// unknown names give nil, not zero.
    @Test("undefined results are nil, not zero")
    func undefined() throws {
        #expect(try value("1/0") == nil)
        #expect(try value("ln(0)") == nil)
        #expect(try value("sqrt(-1)") == nil)
        #expect(try value("unknown") == nil)
    }

    /// Verifies that an unknown character and an empty source fail at parse time.
    @Test("an unknown character is rejected at parse time")
    func invalidSource() {
        #expect(Expression("1$2") == nil)
        #expect(Expression("") == nil)
    }
}
