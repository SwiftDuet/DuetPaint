import Foundation

/// A PDF document with the image on one A4 page, for printing.
///
/// The image fills the page within its margins, keeping its proportions, and the page is in landscape when the image
/// is wider than it's tall. Its pixels stay sharp however much it's enlarged: a small image is enlarged in the document
/// itself, each pixel repeated as a square of them, because printers and viewers may smooth an image that the page
/// enlarges, even when the PDF asks them not to.
/// The document is written by hand, so that it's the same on every platform: one page, one image of RGB bytes, and the
/// table of where each object starts.
enum ImagePDF {
    /// The sides of an A4 page, in points, in portrait.
    static let a4 = (width: 595.0, height: 842.0)

    /// The margin around the image, in points: 1.5 cm.
    static let margin = 42.5

    /// The fewest pixels that the longer side of the image has in the document, after it's enlarged.
    static let smallestLongerSide = 1200

    /// Whether a page for `bitmap` is in landscape.
    static func isLandscape(_ bitmap: Bitmap) -> Bool {
        bitmap.width > bitmap.height
    }

    /// The document of `bitmap`.
    static func document(of bitmap: Bitmap) -> Data {
        let landscape = isLandscape(bitmap)
        let pageWidth = landscape ? a4.height : a4.width
        let pageHeight = landscape ? a4.width : a4.height
        let scale = min(
            (pageWidth - 2 * margin) / Double(bitmap.width),
            (pageHeight - 2 * margin) / Double(bitmap.height)
        )
        let width = Double(bitmap.width) * scale
        let height = Double(bitmap.height) * scale
        let drawing = "q \(number(width)) 0 0 \(number(height)) \(number((pageWidth - width) / 2)) "
            + "\(number((pageHeight - height) / 2)) cm /Image Do Q\n"
        let factor = enlargement(of: bitmap)
        let pixels = enlarged(bitmap, by: factor)

        var writer = Writer()
        writer.object("<< /Type /Catalog /Pages 2 0 R >>")
        writer.object("<< /Type /Pages /Kids [3 0 R] /Count 1 >>")
        writer.object(
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(number(pageWidth)) \(number(pageHeight))] "
                + "/Resources << /XObject << /Image 4 0 R >> >> /Contents 5 0 R >>"
        )
        writer.object(
            "<< /Type /XObject /Subtype /Image /Width \(bitmap.width * factor) /Height \(bitmap.height * factor) "
                + "/ColorSpace /DeviceRGB /BitsPerComponent 8 /Interpolate false /Length \(pixels.count) >>",
            stream: pixels
        )
        writer.object("<< /Length \(drawing.utf8.count) >>", stream: Array(drawing.utf8))
        return writer.finished(root: 1)
    }

    /// How many times the image is enlarged in the document, so that its longer side has at least
    /// ``smallestLongerSide`` pixels.
    static func enlargement(of bitmap: Bitmap) -> Int {
        let longer = max(bitmap.width, bitmap.height)
        return max(1, (smallestLongerSide + longer - 1) / longer)
    }

    /// The RGB bytes of `bitmap`, each pixel repeated as a square of `factor` by `factor` pixels.
    static func enlarged(_ bitmap: Bitmap, by factor: Int) -> [UInt8] {
        let rgb = bitmap.rgb
        guard factor > 1 else { return rgb }
        var bytes = [UInt8]()
        bytes.reserveCapacity(rgb.count * factor * factor)
        var row = [UInt8]()
        row.reserveCapacity(bitmap.width * factor * 3)
        for y in 0 ..< bitmap.height {
            row.removeAll(keepingCapacity: true)
            for x in 0 ..< bitmap.width {
                let pixel = rgb[(y * bitmap.width + x) * 3 ..< (y * bitmap.width + x) * 3 + 3]
                for _ in 0 ..< factor {
                    row.append(contentsOf: pixel)
                }
            }
            for _ in 0 ..< factor {
                bytes.append(contentsOf: row)
            }
        }
        return bytes
    }

    /// A number as PDF writes it, with at most two decimals and a point, whatever the user's language.
    private static func number(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        let whole = hundredths / 100
        let fraction = hundredths % 100
        if fraction == 0 {
            return "\(whole)"
        }
        if fraction % 10 == 0 {
            return "\(whole).\(fraction / 10)"
        }
        return "\(whole).\(fraction < 10 ? "0" : "")\(fraction)"
    }

    /// Writes the objects of a document in order, numbered from 1, and remembers where each one starts.
    private struct Writer {
        private var data = Data("%PDF-1.4\n%\u{E2}\u{E3}\u{CF}\u{D3}\n".utf8)
        private var offsets: [Int] = []

        /// Adds an object: a dictionary, followed by a stream if it has one.
        mutating func object(_ dictionary: String, stream: [UInt8]? = nil) {
            offsets.append(data.count)
            data.append(Data("\(offsets.count) 0 obj\n\(dictionary)\n".utf8))
            if let stream {
                data.append(Data("stream\n".utf8))
                data.append(contentsOf: stream)
                data.append(Data("\nendstream\n".utf8))
            }
            data.append(Data("endobj\n".utf8))
        }

        /// The document, with the table of the objects and the trailer that names the root.
        func finished(root: Int) -> Data {
            var data = data
            let table = data.count
            var text = "xref\n0 \(offsets.count + 1)\n0000000000 65535 f \n"
            for offset in offsets {
                let digits = String(offset)
                text += String(repeating: "0", count: 10 - digits.count) + digits + " 00000 n \n"
            }
            text += "trailer\n<< /Size \(offsets.count + 1) /Root \(root) 0 R >>\nstartxref\n\(table)\n%%EOF\n"
            data.append(Data(text.utf8))
            return data
        }
    }
}
