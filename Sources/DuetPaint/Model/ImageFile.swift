import Foundation

/// The file format: the height and the width as 16-bit little-endian integers, then the pixels as R, G and B bytes,
/// row by row, with no compression.
enum ImageFile {
    /// The extension of the files.
    static let fileExtension = "dpaint"

    enum Failure: Error, Equatable {
        /// The file is shorter than its header says, or longer.
        case wrongLength
        /// A side is zero, or larger than ``Bitmap/maximumSide``.
        case unsupportedSize
    }

    static func encode(_ bitmap: Bitmap) -> Data {
        var data = Data()
        for value in [bitmap.height, bitmap.width] {
            data.append(UInt8(value & 0xFF))
            data.append(UInt8(value >> 8))
        }
        data.append(contentsOf: bitmap.rgb)
        return data
    }

    static func decode(_ data: Data) throws(Failure) -> Bitmap {
        let bytes = [UInt8](data)
        guard bytes.count >= 4 else { throw .wrongLength }
        let height = Int(bytes[0]) | Int(bytes[1]) << 8
        let width = Int(bytes[2]) | Int(bytes[3]) << 8
        guard width >= 1, height >= 1, width <= Bitmap.maximumSide, height <= Bitmap.maximumSide else {
            throw .unsupportedSize
        }
        guard bytes.count == 4 + width * height * 3 else { throw .wrongLength }
        guard let bitmap = Bitmap(width: width, height: height, rgb: bytes[4...]) else { throw .wrongLength }
        return bitmap
    }
}
