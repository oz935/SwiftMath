import XCTest
@testable import SwiftMath

// The commands a sample of 24 long mathematics and physics articles uses and
// 1.7.3 refused. These tests only parse; AddedCommandsTests sets the same forms.
final class ArticleCommandsTests: XCTestCase {

    private func parse(_ tex: String, file: StaticString = #filePath, line: UInt = #line) throws -> MTMathList {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: tex, error: &error)
        XCTAssertNil(error, "\(tex): \(String(describing: error))", file: file, line: line)
        return try XCTUnwrap(list, file: file, line: line)
    }

    private func assertRefused(_ tex: String, file: StaticString = #filePath, line: UInt = #line) {
        var error: NSError?
        XCTAssertNil(MTMathListBuilder.build(fromString: tex, error: &error), tex, file: file, line: line)
        XCTAssertNotNil(error, tex, file: file, line: line)
    }

    private func nuclei(_ list: MTMathList?) -> String {
        (list?.atoms ?? []).map(\.nucleus).joined()
    }

    // MARK: Environments

    func testAlignPairsItsColumnsRightThenLeft() throws {
        for env in ["align", "align*", "aligned"] {
            let tex = "\\begin{\(env)} a &= b & c &= d \\\\ e &= f & g &= h \\end{\(env)}"
            let table = try XCTUnwrap(try parse(tex).atoms.first as? MTMathTable, env)
            XCTAssertEqual(table.numRows, 2, env)
            XCTAssertEqual(table.numColumns, 4, env)
            XCTAssertEqual((0..<4).map { table.get(alignmentForColumn: $0) }, [.right, .left, .right, .left], env)
            // The space between pairs opens the third column.
            XCTAssertEqual((table.cells[0][2].atoms.first as? MTMathSpace)?.space, 36, env)
        }
    }

    func testAlignedatTakesItsCountAndAddsNoSpace() throws {
        for env in ["alignedat", "alignat", "alignat*"] {
            let table = try XCTUnwrap(try parse("\\begin{\(env)}{2} a &= b & c &= d \\end{\(env)}").atoms.first as? MTMathTable)
            XCTAssertEqual(nuclei(table.cells[0][0]), "a", env)
            XCTAssertEqual(nuclei(table.cells[0][2]), "c", env)
            assertRefused("\\begin{\(env)} a &= b \\end{\(env)}")
        }
    }

    func testArrayAlignsItsColumnsAndRefusesARule() throws {
        let table = try XCTUnwrap(try parse("\\begin{array}{lcr} a & b & c \\end{array}").atoms.first as? MTMathTable)
        XCTAssertEqual((0..<3).map { table.get(alignmentForColumn: $0) }, [.left, .center, .right])
        assertRefused("\\begin{array}{c|c} a & b \\end{array}")
        assertRefused("\\begin{array}{c} a & b \\end{array}")
        assertRefused("\\begin{array}{c} a \\\\ \\hline b \\end{array}")
    }

    func testSmallmatrixIsInScriptStyle() throws {
        let table = try XCTUnwrap(try parse("\\begin{smallmatrix} a & b \\\\ c & d \\end{smallmatrix}").atoms.first as? MTMathTable)
        XCTAssertEqual((table.cells[1][1].atoms.first as? MTMathStyle)?.style, .script)
    }

    func testARowBreaksGapIsNotDrawn() throws {
        for gap in ["[6pt]", "[-0.5 em]", "*", "*[3mu]"] {
            let table = try XCTUnwrap(try parse("\\begin{matrix} a \\\\\(gap) b \\end{matrix}").atoms.first as? MTMathTable)
            XCTAssertEqual(nuclei(table.cells[1][0]), "b", gap)
        }
        // A bracket that holds no length is content.
        let table = try XCTUnwrap(try parse("\\begin{matrix} a \\\\ [b] \\end{matrix}").atoms.first as? MTMathTable)
        XCTAssertEqual(nuclei(table.cells[1][0]), "[b]")
    }

    func testARowBreakBeforeTheEndMakesNoRow() throws {
        let table = try XCTUnwrap(try parse("\\begin{matrix} a & b \\\\ c & d \\\\ \\end{matrix}").atoms.first as? MTMathTable)
        XCTAssertEqual(table.numRows, 2)
    }

    // MARK: Fractions and delimiters

    func testDfracAndTfracCarryTheirStyle() throws {
        for (command, style) in [("dfrac", MTLineStyle.display), ("cfrac", .display), ("tfrac", .text)] {
            let list = try parse("\\\(command){1}{2}")
            let fraction = try XCTUnwrap(list.atoms.first as? MTFraction)
            XCTAssertEqual(fraction.style, style)
            XCTAssertEqual((list.finalized.atoms.first as? MTFraction)?.style, style)
            XCTAssertEqual(nuclei(fraction.numerator), "1")
            XCTAssertEqual(nuclei(fraction.denominator), "2")
        }
        XCTAssertNil((try parse("\\frac{1}{2}").atoms.first as? MTFraction)?.style)
        assertRefused("\\cfrac[l]{1}{2}")
    }

    func testBigDelimitersAreSpacedByTheirEnding() throws {
        for (command, height) in [("big", 1.08), ("Big", 1.62), ("bigg", 2.16), ("Bigg", 2.7)] {
            for (ending, type) in [("", MTMathAtomType.ordinary), ("l", .open), ("m", .relation), ("r", .close)] {
                let inner = try XCTUnwrap(try parse("\\\(command)\(ending)|").atoms.first as? MTInner)
                XCTAssertEqual(inner.leftBoundary?.nucleus, "|")
                XCTAssertNil(inner.rightBoundary)
                XCTAssertEqual(try XCTUnwrap(inner.delimiterHeight), height, accuracy: 0.001)
                XCTAssertEqual(inner.spacingType, type)
            }
        }
        assertRefused("\\bigl x")
    }

    func testAMinusAfterABigOpeningDelimiterIsASign() throws {
        XCTAssertEqual(try parse("\\bigl( -a").finalized.atoms[1].type, .unaryOperator)
        XCTAssertEqual(try parse("a \\bigr) - b").finalized.atoms[2].type, .binaryOperator)
    }

    // MARK: Names, dots, negations, text

    func testOperatornameIsAnOperator() throws {
        let plain = try XCTUnwrap(try parse("\\operatorname{tr}(A)").atoms.first as? MTLargeOperator)
        XCTAssertEqual(plain.nucleus, "tr")
        XCTAssertFalse(plain.limits)
        let starred = try XCTUnwrap(try parse("\\operatorname*{arg\\,max}_{x}").atoms.first as? MTLargeOperator)
        XCTAssertEqual(starred.nucleus, "arg max")
        XCTAssertTrue(starred.limits)
        XCTAssertEqual(nuclei(starred.subScript), "x")
        // What an operator's name cannot hold is refused, never dropped.
        for name in ["", "x^2", "\\frac{a}{b}", "\\mathbf{E}"] {
            assertRefused("\\operatorname{\(name)}")
        }
    }

    func testDotsFollowWhatComesNext() throws {
        XCTAssertEqual(try parse("a \\dots + b").atoms[1].nucleus, "\u{22EF}")
        XCTAssertEqual(try parse("a \\dots \\leq b").atoms[1].nucleus, "\u{22EF}")
        XCTAssertEqual(try parse("a, \\dots, b").atoms[2].nucleus, "\u{2026}")
        XCTAssertEqual(try parse("a \\dots").atoms[1].nucleus, "\u{2026}")
    }

    func testNotNegatesTheRelationAfterIt() throws {
        for (tex, negated) in [("\\not=", "\u{2260}"), ("\\not\\in", "\u{2209}"), ("\\not \\le", "\u{2270}")] {
            let atom = try XCTUnwrap(try parse(tex).atoms.first)
            XCTAssertEqual(atom.nucleus, negated)
            XCTAssertEqual(atom.type, .relation)
        }
        assertRefused("\\not x")
    }

    func testTextKeepsItsSpaces() throws {
        for command in ["text", "textrm", "textbf", "mbox", "hbox"] {
            for gap in ["", " "] {
                let list = try parse("\\\(command)\(gap){if n}")
                XCTAssertEqual(nuclei(list), "if n", command)
                XCTAssertNotEqual(list.atoms.first?.fontStyle, .defaultStyle, command)
            }
        }
        XCTAssertEqual(nuclei(try parse("a~b")), "a b")
        XCTAssertEqual(nuclei(try parse("\\mathrm{a b}")), "ab")
    }

    func testVarsigmaIsNotRho() throws {
        XCTAssertEqual(try parse("\\varsigma").atoms.first?.nucleus, "\u{03C2}")
    }

    // MARK: Scripts

    func testAScriptAfterAGroupWithScriptsKeepsTheIndexOrder() throws {
        for tex in ["{R^a}_{b}", "\\mathbf{R^a}_{b}"] {
            let staggered = try parse(tex)
            XCTAssertEqual(staggered.atoms.count, 2, tex)
            XCTAssertEqual(nuclei(staggered.atoms[0].superScript), "a", tex)
            XCTAssertNil(staggered.atoms[0].subScript, tex)
            XCTAssertEqual(nuclei(staggered.atoms[1].subScript), "b", tex)
        }
        // One without scripts of its own takes the script itself.
        XCTAssertEqual(nuclei(try parse("{R}_{b}").atoms.first?.subScript), "b")
    }

    // MARK: Writing back

    func testTheNewFormsRoundTrip() throws {
        for tex in [
            "\\tfrac{1}{2}", "\\dfrac{1}{2}", "\\bigl( x\\Biggr] ", "\\operatorname{tr}A",
            "\\operatorname*{arg\\,max}_{x}",
        ] {
            XCTAssertEqual(MTMathListBuilder.mathListToString(try parse(tex)), tex)
        }
    }

    func testAnUnknownCommandIsStillRefused() {
        for tex in ["\\stackrel{a}{b}", "\\overbrace{a}", "\\begin{align} a \\foo \\end{align}", "\\begin{tabular} a \\end{tabular}"] {
            assertRefused(tex)
        }
    }
}
