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

    func testABracketThatOpensTheFirstCellIsContent() throws {
        // amsmath reads a position only right after the name.
        let spaced = try XCTUnwrap(try parse("\\begin{aligned} [b] &= [a] \\end{aligned}").atoms.first as? MTMathTable)
        XCTAssertEqual(nuclei(spaced.cells[0][0]), "[b]")
        let line = try XCTUnwrap(try parse("\\begin{gathered}\n[t] = T \\end{gathered}").atoms.first as? MTMathTable)
        XCTAssertEqual(nuclei(line.cells[0][0]), "[t]=T")
        let position = try XCTUnwrap(try parse("\\begin{aligned}[t] a &= b \\end{aligned}").atoms.first as? MTMathTable)
        XCTAssertEqual(nuclei(position.cells[0][0]), "a")
    }

    func testGatherCasesAndSplitTakeTheirColumns() throws {
        for (env, body, columns) in [
            ("gather*", "a \\\\ b", 1), ("gathered", "a \\\\ b", 1), ("cases", "a \\\\ b", 1),
            ("cases", "a & b \\\\ c & d", 2), ("split", "a \\\\ b", 1), ("split", "a &= b \\\\ &= c", 2),
        ] {
            let list = try parse("\\begin{\(env)} \(body) \\end{\(env)}")
            let table = (list.atoms.first as? MTInner)?.innerList?.atoms.compactMap { $0 as? MTMathTable }.first
                ?? list.atoms.first as? MTMathTable
            XCTAssertEqual(table?.numRows, 2, env)
            XCTAssertEqual(table?.numColumns, columns, env)
        }
        assertRefused("\\begin{split} a & b & c \\end{split}")
        assertRefused("\\begin{cases} a & b & c \\end{cases}")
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
        assertRefused("\\cfrac [l]{1}{2}")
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
        for name in ["", "x^2", "\\frac{a}{b}", "\\mathbf{E}", "\u{0394}x", "rank\u{79E9}", "a$b"] {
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

    func testAFontCommandKeepsALetterOutsideASCII() throws {
        for command in ["mathbf", "mathrm", "text"] {
            for gap in [" ", "\n"] {
                let list = try parse("\\\(command)\(gap)\u{0444}x")
                XCTAssertEqual(nuclei(list), "\u{0444}x", command)
                XCTAssertNotEqual(list.atoms[0].fontStyle, .defaultStyle, command)
                XCTAssertEqual(list.atoms[1].fontStyle, .defaultStyle, command)
            }
        }
    }

    func testASpaceInTextIsNotAnArgument() throws {
        for command in ["text", "textrm", "textbf", "textit", "textsf", "texttt", "mbox"] {
            let text = command == "mbox" ? "\\mbox{\\frac 1 2}" : "\\\(command){a $\\frac 1 2$}"
            let fraction = try XCTUnwrap(try parse(text).atoms.last as? MTFraction, command)
            XCTAssertEqual(fraction.numerator.map(nuclei), "1", command)
            XCTAssertEqual(fraction.denominator.map(nuclei), "2", command)
        }
        let power = try parse("\\textrm{area x^ 2}")
        XCTAssertEqual(nuclei(power), "area x")
        XCTAssertEqual(power.atoms.last?.superScript.map(nuclei), "2")
        let root = try XCTUnwrap(try parse("\\textit{root \\sqrt 2}").atoms.last as? MTRadical)
        XCTAssertEqual(root.radicand.map(nuclei), "2")
        let hat = try XCTUnwrap(try parse("\\textbf{vector \\hat n}").atoms.last as? MTAccent)
        XCTAssertEqual(hat.innerList.map(nuclei), "n")
    }

    func testARowKeepsALetterBeforeABracket() throws {
        let table = try XCTUnwrap(try parse("\\begin{matrix}a\\\\\u{0444}[2pt]b\\end{matrix}").atoms.first as? MTMathTable)
        XCTAssertEqual(nuclei(table.cells[1][0]), "\u{0444}[2pt]b")
    }

    func testABoxHoldsItsWordsOrIsRefused() throws {
        XCTAssertEqual(nuclei(try parse("\\mbox{it's so}")), "it's so")
        for tex in ["\\mbox{if $x$}", "\\hbox to 5pt{a}", "\\mbox{5\u{20AC}}"] {
            assertRefused(tex)
        }
    }

    func testCommandsThatDrawNothingLeaveTheRest() throws {
        for command in ["\\nonumber ", "\\notag ", "\\vphantom{\\frac{a}{b}}"] {
            XCTAssertEqual(nuclei(try parse("x\(command)y")), "xy", command)
        }
    }

    func testEachSymbolIsItsOwnCharacter() throws {
        let symbols: [String: String] = [
            "triangleq": "\u{225C}", "leqslant": "\u{2A7D}", "geqslant": "\u{2A7E}", "lesssim": "\u{2272}",
            "gtrsim": "\u{2273}", "preceq": "\u{2AAF}", "succeq": "\u{2AB0}", "subsetneq": "\u{228A}",
            "supsetneq": "\u{228B}", "nsubseteq": "\u{2288}", "nsupseteq": "\u{2289}", "nmid": "\u{2224}",
            "nparallel": "\u{2226}", "vdash": "\u{22A2}", "dashv": "\u{22A3}", "vDash": "\u{22A8}",
            "Vdash": "\u{22A9}", "trianglelefteq": "\u{22B4}", "coloneqq": "\u{2254}", "therefore": "\u{2234}",
            "because": "\u{2235}", "hookrightarrow": "\u{21AA}", "hookleftarrow": "\u{21A9}",
            "rightharpoonup": "\u{21C0}", "rightharpoondown": "\u{21C1}", "leftharpoonup": "\u{21BC}",
            "leftharpoondown": "\u{21BD}", "rightleftharpoons": "\u{21CC}", "longmapsto": "\u{27FC}",
            "twoheadrightarrow": "\u{21A0}", "lvert": "|", "rvert": "|", "lVert": "\u{2016}", "rVert": "\u{2016}",
            "Box": "\u{25A1}", "varnothing": "\u{2205}", "smallsetminus": "\u{2216}", "dotsc": "\u{2026}",
            "dotso": "\u{2026}", "dotsb": "\u{22EF}", "dotsm": "\u{22EF}", "dotsi": "\u{22EF}",
            "varGamma": "\u{1D6E4}", "varDelta": "\u{1D6E5}", "varTheta": "\u{1D6E9}", "varLambda": "\u{1D6EC}",
            "varXi": "\u{1D6EF}", "varPi": "\u{1D6F1}", "varSigma": "\u{1D6F4}", "varUpsilon": "\u{1D6F6}",
            "varPhi": "\u{1D6F7}", "varPsi": "\u{1D6F9}", "varOmega": "\u{1D6FA}",
        ]
        for (name, character) in symbols {
            XCTAssertEqual(nuclei(try parse("\\\(name) ")), character, name)
        }
        for (name, character) in ["ni": "\u{220C}", "equiv": "\u{2262}", "geq": "\u{2271}", "sim": "\u{2241}",
            "approx": "\u{2249}", "cong": "\u{2247}", "mid": "\u{2224}", "parallel": "\u{2226}",
            "subset": "\u{2284}", "supset": "\u{2285}", "subseteq": "\u{2288}", "supseteq": "\u{2289}",
            "to": "\u{219B}", "Rightarrow": "\u{21CF}"] {
            XCTAssertEqual(nuclei(try parse("\\not\\\(name) ")), character, name)
        }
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
            "\\operatorname*{arg\\,max}_{x}", "\\begin{array}{lr}a&b\\\\ c&d\\end{array}",
            "\\begin{alignedat}{2}a&=b&c&=d\\end{alignedat}", "\\begin{align}a&=b&c&=d\\end{align}",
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
