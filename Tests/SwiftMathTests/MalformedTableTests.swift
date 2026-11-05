import XCTest
@testable import SwiftMath

// Malformed sources this fork must answer with a parse error or a table, never
// a trap: Swift keeps array bounds checks in -O, so an index past the end is a
// crash in a shipping app (oz935/nice#2580).
final class MalformedTableTests: XCTestCase {

    private let font = MTFontManager.fontManager.latinModernFont(withSize: 14)!

    private func table(in list: MTMathList?) throws -> MTMathTable {
        let atom = try XCTUnwrap(list?.atoms.first)
        if let table = atom as? MTMathTable { return table }
        let inner = try XCTUnwrap(atom as? MTInner)
        return try XCTUnwrap(inner.innerList?.atoms.first as? MTMathTable)
    }

    // The first \\ starts a table. The \\ in the group ends the group (without
    // its }) and the next \\ ends a second row, both inside one cell: the
    // builder used to make one row for them and index the one after it.
    func testTwoRowBreaksInOneCellMakeBothRows() throws {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: "\\\\{\\\\\\\\i", error: &error)
        XCTAssertNil(error)
        let table = try table(in: list)
        XCTAssertEqual(table.numRows, 4)
        XCTAssertEqual(table.cells[3].first?.atoms.first?.nucleus, "i")
        XCTAssertNotNil(MTTypesetter.createLineForMathList(list, font: font, style: .display))
    }

    // The same through a superscript in a named environment: the script's
    // argument reads one \cr and the cell the next.
    func testRowBreaksUnderAScriptInAnEnvironment() throws {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: "\\begin{matrix}x^\\cr\\cr a\\end{matrix}", error: &error)
        XCTAssertNil(error)
        let table = try table(in: list)
        XCTAssertEqual(table.numRows, 3)
        XCTAssertNotNil(MTTypesetter.createLineForMathList(list, font: font, style: .display))
    }

    // A } read while looking for a \sqrt degree's ] has no opening brace: a
    // parse error, where a debug build used to stop on an assertion.
    func testClosingBraceInASqrtDegreeIsMismatched() {
        for tex in ["\\sqrt[}", "\\sqrt[x}]y", "a\\sqrt[ }b"] {
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: tex, error: &error)
            XCTAssertNil(list, tex)
            XCTAssertEqual(error?.code, MTParseErrors.mismatchBraces.rawValue, tex)
        }
    }
}
