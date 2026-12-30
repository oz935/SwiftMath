//
//  Where each mark of a typeset formula was read from, so that a host can turn
//  a tap on the drawing into a place in the string.
//
//  This software may be modified and distributed under the terms of the
//  MIT license. See the LICENSE file for details.
//

import CoreText
import Foundation

/// One mark a display draws (a symbol, a fraction's bar, a root's sign, a delimiter, an
/// accent) and the piece of the parsed string it was read from.
public struct MTSourceMark: Equatable {
    /// Relative to the display's own position, on its baseline; y grows upwards.
    public let bounds: CGRect
    /// UTF-8 offsets in the string the list was built from (`MTMathAtom.sourceRange`).
    public let range: Range<Int>
}

extension MTMathListDisplay {
    /// The marks of this display, in drawing order. A mark with no place in the string is
    /// left out. Reads the display and changes nothing.
    public func sourceMarks() -> [MTSourceMark] {
        var marks = [MTSourceMark]()
        Self.add(self, at: CGPoint(x: -position.x, y: -position.y), within: nil, to: &marks)
        return marks
    }
    
    /// Adds the marks of `display`, whose position is relative to `origin`. A part that no
    /// atom of the string stands for (the `mod` of `\pmod`) counts as `outer`'s, the range
    /// of the construct it is in.
    private static func add(
        _ display: MTDisplay?, at origin: CGPoint, within outer: Range<Int>?, to marks: inout [MTSourceMark]
    ) {
        guard let display = display else { return }
        let range = display.sourceRange ?? outer
        let position = CGPoint(x: origin.x + display.position.x, y: origin.y + display.position.y)
        
        func mark(x: CGFloat = 0, width: CGFloat, from bottom: CGFloat, to top: CGFloat) {
            guard let range = range, width > 0, top > bottom else { return }
            marks.append(MTSourceMark(
                bounds: CGRect(x: position.x + x, y: position.y + bottom, width: width, height: top - bottom),
                range: range))
        }
        func rule(x: CGFloat = 0, width: CGFloat, y: CGFloat, thickness: CGFloat) {
            mark(x: x, width: width, from: y - thickness / 2, to: y + thickness / 2)
        }
        
        if let list = display as? MTMathListDisplay {
            for child in list.subDisplays {
                add(child, at: position, within: range, to: &marks)
            }
        } else if let line = display as? MTCTLineDisplay {
            add(line, at: position, within: range, to: &marks)
        } else if let fraction = display as? MTFractionDisplay {
            // The parts of a construct are placed in its parent, not in it.
            add(fraction.numerator, at: origin, within: range, to: &marks)
            rule(width: fraction.width, y: fraction.linePosition, thickness: fraction.lineThickness)
            add(fraction.denominator, at: origin, within: range, to: &marks)
        } else if let radical = display as? MTRadicalDisplay {
            add(radical.degree, at: origin, within: range, to: &marks)
            if let glyph = radical._radicalGlyph {
                mark(x: radical._radicalShift, width: glyph.width, from: -glyph.descent, to: glyph.ascent)
                rule(
                    x: radical._radicalShift + glyph.width, width: radical.radicand?.width ?? 0,
                    y: radical.ascent - radical.topKern - radical.lineThickness / 2,
                    thickness: radical.lineThickness)
            }
            add(radical.radicand, at: origin, within: range, to: &marks)
        } else if let limits = display as? MTLargeOpLimitsDisplay {
            add(limits.nucleus, at: origin, within: range, to: &marks)
            add(limits.upperLimit, at: origin, within: range, to: &marks)
            add(limits.lowerLimit, at: origin, within: range, to: &marks)
        } else if let line = display as? MTLineDisplay {
            add(line.inner, at: origin, within: range, to: &marks)
            rule(width: line.inner?.width ?? 0, y: line.lineShiftUp, thickness: line.lineThickness)
        } else if let accent = display as? MTAccentDisplay {
            add(accent.accentee, at: origin, within: range, to: &marks)
            // The accent's glyph can be reported with no width and down to the baseline: its
            // place is what it adds above the accentee.
            mark(width: accent.width, from: accent.accentee?.ascent ?? 0, to: accent.ascent)
        } else if let brace = display as? MTUnderBraceDisplay {
            add(brace.inner, at: origin, within: range, to: &marks)
            // The brace's own display has no size; its place is what is left below the content.
            mark(width: brace.width, from: -brace.descent, to: -brace.inner.descent)
        } else {
            // A glyph, or one built of parts.
            mark(width: display.width, from: -display.descent, to: display.ascent)
        }
    }
    
    /// The symbols of a line, each the width of its own letters.
    private static func add(
        _ line: MTCTLineDisplay, at position: CGPoint, within outer: Range<Int>?, to marks: inout [MTSourceMark]
    ) {
        guard let string = line.attributedString?.string, line.ascent + line.descent > 0 else { return }
        func mark(from start: CGFloat, to end: CGFloat, _ range: Range<Int>?) {
            guard let range = range, end > start else { return }
            marks.append(MTSourceMark(
                bounds: CGRect(
                    x: position.x + start, y: position.y - line.descent,
                    width: end - start, height: line.ascent + line.descent),
                range: range))
        }
        
        // An atom's font can change its letter (`x` is drawn as 𝑥), never the number of them.
        guard line.atoms.reduce(0, { $0 + $1.nucleus.count }) == string.count else {
            let ranges = line.atoms.compactMap { $0.sourceRange }
            guard let start = ranges.map(\.lowerBound).min(), let end = ranges.map(\.upperBound).max() else {
                return mark(from: 0, to: line.width, outer)
            }
            return mark(from: 0, to: line.width, start..<end)
        }
        var index = string.startIndex
        for atom in line.atoms {
            let end = string.index(index, offsetBy: atom.nucleus.count)
            mark(
                from: CTLineGetOffsetForStringIndex(line.line, index.utf16Offset(in: string), nil),
                to: CTLineGetOffsetForStringIndex(line.line, end.utf16Offset(in: string), nil),
                atom.sourceRange ?? outer)
            index = end
        }
    }
}
