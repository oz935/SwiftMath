import XCTest
@testable import SwiftMath

// Well-formed sources that stopped the typesetter in this fork, found by a seeded
// fuzz in Nice (oz935/nice#2586). Each must typeset in a debug build too: the
// host's tests run Debug, and a debug assertion on a peer's source fails them.
final class TypesetterTrapTests: XCTestCase {

    private let font = MTFontManager.fontManager.latinModernFont(withSize: 14)!

    private func typeset(_ latex: String) throws -> MTMathListDisplay {
        var error: NSError?
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: latex, error: &error), latex)
        XCTAssertNil(error, latex)
        return try XCTUnwrap(MTTypesetter.createLineForMathList(list, font: font, style: .display), latex)
    }

    // finalize turns a binary operator before a relation or punctuation into an
    // ordinary atom, but a space or a coloured group hides the pair from it, and
    // the typesetter asserted on the invalid pair it then met.
    func testAnInvalidSpacePairGetsNoSpace() throws {
        for latex in ["x+\\,,", "x+\\quad)", "x+\\textcolor{red}{=}", "x+\\textcolor{red}{,}"] {
            XCTAssertGreaterThan(try typeset(latex).width, 0, latex)
        }
        // Release builds already gave the pair no space, so the width is the
        // same as with the operator made ordinary by hand.
        XCTAssertEqual(try typeset("x+\\textcolor{red}{=}").width,
                       try typeset("x{+}\\textcolor{red}{=}").width, accuracy: 0.001)
    }

    // A coloured run of digits after an atom: its parts were fused while still
    // numbers, a type the spacing table has no column for, and a release build
    // indexed the table at Int.max.
    func testAColouredNumberAfterAnAtomKeepsItsSpace() throws {
        for latex in ["x = \\textcolor{red}{12}", "x\\textcolor{red}{12}", "x = \\textcolor{red}{3.5}"] {
            XCTAssertGreaterThan(try typeset(latex).width, 0, latex)
        }
        // Read as ordinary, the run gets the relation's thick space, as `x = 12` does.
        XCTAssertGreaterThan(try typeset("x = \\textcolor{red}{12}").width,
                             try typeset("x\\textcolor{red}{12}").width)
        XCTAssertEqual(try typeset("x = \\textcolor{red}{12}").width, try typeset("x = 12").width, accuracy: 0.001)
    }

    // An overline's scripts were laid out unfinalized, so a fraction in one had
    // no index range and the fraction display asserted on it.
    func testAnOverlinesScriptsAreFinalized() throws {
        for latex in ["\\overline{x}_{\\frac12}", "\\overline{x}^\\frac12", "\\overline\\alpha_\\frac12"] {
            XCTAssertGreaterThan(try typeset(latex).width, 0, latex)
        }
        var error: NSError?
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: "\\overline{x}_{\\frac12}", error: &error))
        let overline = try XCTUnwrap(list.finalized.atoms.first as? MTOverLine)
        XCTAssertEqual(overline.subScript?.atoms.first?.indexRange.length, 1)
    }
}
