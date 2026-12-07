/// A fixed-size bitmap font: IBM Plex Mono, drawn into cells of 12 × 24 pixels by `Scripts/GenerateFont.swift`.
///
/// It has the printable ASCII characters and those of Latin-1 (U+00A0 to U+00FF), which cover Portuguese. Any other
/// character is drawn as a question mark.
enum BitmapFont {
    static let width = BitmapFontData.width
    static let height = BitmapFontData.height

    /// The rows of a character, from the top, with the leftmost pixel in the most significant bit.
    static func rows(for scalar: Unicode.Scalar) -> ArraySlice<UInt16> {
        let index = switch scalar.value {
        case 32 ... 126: Int(scalar.value) - 32
        case 160 ... 255: 95 + Int(scalar.value) - 160
        default: Int(UnicodeScalar("?").value) - 32
        }
        return BitmapFontData.rows[index * height ..< (index + 1) * height]
    }

    /// Whether the font can type the character: a single, printable one.
    static func accepts(_ character: Character) -> Bool {
        character.unicodeScalars.count == 1 && character.unicodeScalars.first!.value >= 32
            && character.unicodeScalars.first!.value != 127
    }
}

extension Bitmap {
    /// Draws lines of text with the font, each character in a cell of 12 × 24 pixels, the first one with its top-left
    /// corner at `origin`. Only the pixels of the characters are drawn: what is behind shows through.
    @discardableResult
    mutating func drawText(_ lines: [String], at origin: IntPoint, color: RGB) -> IntRect {
        var columns = 0
        for (lineNumber, line) in lines.enumerated() {
            let top = origin.y + lineNumber * BitmapFont.height
            columns = max(columns, line.count)
            for (column, character) in line.enumerated() {
                let left = origin.x + column * BitmapFont.width
                guard let scalar = character.unicodeScalars.first else { continue }
                for (row, bits) in BitmapFont.rows(for: scalar).enumerated() where bits != 0 {
                    for bit in 0 ..< BitmapFont.width where bits & (0x8000 >> UInt16(bit)) != 0 {
                        set(x: left + bit, y: top + row, to: color)
                    }
                }
            }
        }
        return IntRect(x: origin.x, y: origin.y, width: columns * BitmapFont.width, height: lines.count * BitmapFont.height)
            .intersection(bounds)
    }
}
