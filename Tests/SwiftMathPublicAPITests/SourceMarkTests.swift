import CoreGraphics
import XCTest
import SwiftMath  // deliberately NOT @testable: this target proves the public surface

// Every mark a display draws says which piece of the string it was read from, so a host
// can turn a tap on the drawing into a place in the source.
final class SourceMarkTests: XCTestCase {

    private func marks(_ tex: String) throws -> [(piece: String, bounds: CGRect)] {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: tex, error: &error)
        XCTAssertNil(error, "parse error for \(tex)")
        let font = try XCTUnwrap(MTFontManager.manager.latinModernFont(withSize: 14))
        let display = try XCTUnwrap(MTTypesetter.createLineForMathList(list, font: font, style: .display))
        let bytes = Array(tex.utf8)
        return display.sourceMarks().map { (String(decoding: bytes[$0.range], as: UTF8.self), $0.bounds) }
    }
    
    private func pieces(_ tex: String) throws -> [String] { try marks(tex).map { $0.piece } }

    func testASymbolIsItsCharacterOrCommand() throws {
        XCTAssertEqual(try pieces("x + \\alpha 12"), ["x", "+", "\\alpha", "1", "2"])
    }

    func testAScriptIsApartFromItsBase() throws {
        XCTAssertEqual(try pieces("x^{2}_i"), ["x", "2", "i"])
    }

    func testAFontKeepsTheLettersOfItsArgument() throws {
        XCTAssertEqual(try pieces("\\mathbf{12}\\text{ab}"), ["1", "2", "a", "b"])
    }

    func testTheRuleOfAConstructIsTheWholeOfIt() throws {
        XCTAssertEqual(try pieces("\\frac{a}{b}"), ["a", "\\frac{a}{b}", "b"])
        XCTAssertEqual(try pieces("\\sqrt[3]{x}"), ["3", "\\sqrt[3]{x}", "\\sqrt[3]{x}", "x"])
        XCTAssertEqual(try pieces("\\overline{z}"), ["z", "\\overline{z}"])
        XCTAssertEqual(try pieces("\\hat{x}"), ["x", "\\hat{x}"])
        XCTAssertEqual(try pieces("\\underbrace{a}_k"), ["a", "\\underbrace{a}", "k"])
        XCTAssertEqual(
            try pieces("\\left(x\\right)"), ["\\left(x\\right)", "x", "\\left(x\\right)"])
    }

    func testAnOperatorIsApartFromItsLimits() throws {
        XCTAssertEqual(try pieces("\\sum_{n}^{k}"), ["\\sum", "k", "n"])
        XCTAssertEqual(try pieces("\\lim_{x}"), ["\\lim", "x"])
    }

    func testTheCellsOfATable() throws {
        XCTAssertEqual(try pieces("\\begin{matrix}a&b\\\\c&d\\end{matrix}"), ["a", "b", "c", "d"])
    }

    func testAPartNothingStandsForIsItsConstructs() throws {
        XCTAssertEqual(
            try pieces("\\pmod{3}"), ["\\pmod{3}", "\\pmod{3}", "3", "\\pmod{3}"])
    }

    func testOffsetsCountUTF8() throws {
        XCTAssertEqual(try pieces("Бx"), ["Б", "x"])
    }

    func testTheMarksLieWhereTheyAreDrawn() throws {
        let marks = try marks("\\frac{a}{b}")
        XCTAssertGreaterThan(marks[0].bounds.minY, marks[1].bounds.maxY)
        XCTAssertLessThan(marks[2].bounds.maxY, marks[1].bounds.minY)
        let row = try self.marks("x+y")
        XCTAssertEqual(row[0].bounds.maxX, row[1].bounds.minX, accuracy: 0.01)
        XCTAssertEqual(row[1].bounds.maxX, row[2].bounds.minX, accuracy: 0.01)
    }

    func testMarksDoNotMoveWithTheDisplay() throws {
        let list = MTMathListBuilder.build(fromString: "x^2")
        let font = try XCTUnwrap(MTFontManager.manager.latinModernFont(withSize: 14))
        let display = try XCTUnwrap(MTTypesetter.createLineForMathList(list, font: font, style: .display))
        let before = display.sourceMarks()
        display.position = CGPoint(x: 40, y: -7)
        for (old, new) in zip(before, display.sourceMarks()) {
            XCTAssertEqual(old.range, new.range)
            XCTAssertEqual(old.bounds.minX, new.bounds.minX, accuracy: 0.001)
            XCTAssertEqual(old.bounds.minY, new.bounds.minY, accuracy: 0.001)
        }
    }
}
