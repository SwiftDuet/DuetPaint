/// An opaque colour with 8 bits per channel.
struct RGB: Hashable, Sendable {
    var r: UInt8
    var g: UInt8
    var b: UInt8

    static let white = RGB(r: 255, g: 255, b: 255)
    static let black = RGB(r: 0, g: 0, b: 0)

    /// The colour as the CSS notation `#rrggbb`.
    var hex: String {
        func pair(_ value: UInt8) -> String {
            let digits = String(value, radix: 16)
            return digits.count == 1 ? "0" + digits : digits
        }
        return "#" + pair(r) + pair(g) + pair(b)
    }

    /// Reads `#rrggbb`, or returns `nil` for anything else.
    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(r: UInt8(value >> 16), g: UInt8((value >> 8) & 0xFF), b: UInt8(value & 0xFF))
    }

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }
}

/// The image: a grid of pixels, kept as RGBA bytes (the alpha is always 255) so that the page can show them as they
/// are, and so that a copy costs nothing until one of the two is changed.
///
/// Drawing is in `Bitmap+Drawing.swift`. Everything that draws clips to the image and returns the rectangle it may
/// have changed.
struct Bitmap: Equatable, Sendable {
    /// The largest width or height the application accepts.
    static let maximumSide = 2048

    let width: Int
    let height: Int
    private(set) var pixels: [UInt8]

    var bounds: IntRect { IntRect(x: 0, y: 0, width: width, height: height) }

    /// An image filled with one colour. The sizes are clamped to 1...``maximumSide``.
    init(width: Int, height: Int, fill: RGB = .white) {
        let width = min(max(width, 1), Self.maximumSide)
        let height = min(max(height, 1), Self.maximumSide)
        self.width = width
        self.height = height
        var row = [UInt8]()
        row.reserveCapacity(width * 4)
        for _ in 0 ..< width {
            row.append(contentsOf: [fill.r, fill.g, fill.b, 255])
        }
        var pixels = [UInt8]()
        pixels.reserveCapacity(width * height * 4)
        for _ in 0 ..< height {
            pixels.append(contentsOf: row)
        }
        self.pixels = pixels
    }

    /// An image from RGB bytes, three per pixel, or `nil` if their number doesn't match the size.
    init?(width: Int, height: Int, rgb: some Collection<UInt8>) {
        guard width >= 1, height >= 1, width <= Self.maximumSide, height <= Self.maximumSide,
              rgb.count == width * height * 3 else { return nil }
        self.width = width
        self.height = height
        var pixels = [UInt8]()
        pixels.reserveCapacity(width * height * 4)
        var index = rgb.startIndex
        for _ in 0 ..< width * height {
            pixels.append(rgb[index])
            index = rgb.index(after: index)
            pixels.append(rgb[index])
            index = rgb.index(after: index)
            pixels.append(rgb[index])
            index = rgb.index(after: index)
            pixels.append(255)
        }
        self.pixels = pixels
    }

    func contains(x: Int, y: Int) -> Bool {
        x >= 0 && x < width && y >= 0 && y < height
    }

    /// The colour of a pixel, or white outside the image.
    subscript(x: Int, y: Int) -> RGB {
        guard contains(x: x, y: y) else { return .white }
        let i = (y * width + x) * 4
        return RGB(r: pixels[i], g: pixels[i + 1], b: pixels[i + 2])
    }

    /// Sets a pixel; outside the image it does nothing.
    mutating func set(x: Int, y: Int, to color: RGB) {
        guard contains(x: x, y: y) else { return }
        let i = (y * width + x) * 4
        pixels[i] = color.r
        pixels[i + 1] = color.g
        pixels[i + 2] = color.b
    }

    /// The RGBA bytes of a rectangle, row by row. The rectangle is clipped to the image first.
    func rgba(in rect: IntRect) -> [UInt8] {
        let rect = rect.intersection(bounds)
        var bytes = [UInt8]()
        bytes.reserveCapacity(rect.width * rect.height * 4)
        for y in rect.y ..< rect.maxY {
            let start = (y * width + rect.x) * 4
            bytes.append(contentsOf: pixels[start ..< start + rect.width * 4])
        }
        return bytes
    }

    /// The image as RGB bytes, three per pixel.
    var rgb: [UInt8] {
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 3)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            bytes.append(pixels[i])
            bytes.append(pixels[i + 1])
            bytes.append(pixels[i + 2])
        }
        return bytes
    }

    /// The smallest rectangle that holds every pixel that differs from `other`, or `nil` if they are the same.
    /// Images of different sizes differ everywhere.
    func differences(from other: Bitmap) -> IntRect? {
        guard width == other.width, height == other.height else { return bounds }
        var result: IntRect?
        for y in 0 ..< height {
            let start = y * width * 4
            let end = start + width * 4
            if pixels[start ..< end] == other.pixels[start ..< end] { continue }
            var left = 0
            while pixels[start + left * 4 ..< start + left * 4 + 3] == other.pixels[start + left * 4 ..< start + left * 4 + 3] {
                left += 1
            }
            var right = width - 1
            while pixels[start + right * 4 ..< start + right * 4 + 3] == other.pixels[start + right * 4 ..< start + right * 4 + 3] {
                right -= 1
            }
            result = result.union(IntRect(x: left, y: y, width: right - left + 1, height: 1))
        }
        return result
    }

    // Package-internal access for the drawing code, which writes whole spans at a time.

    /// Writes `color` to `count` pixels of row `y`, starting at `x`, which must lie inside the image.
    mutating func fillSpan(y: Int, x: Int, count: Int, color: RGB) {
        var i = (y * width + x) * 4
        for _ in 0 ..< count {
            pixels[i] = color.r
            pixels[i + 1] = color.g
            pixels[i + 2] = color.b
            i += 4
        }
    }

    /// Copies a rectangle of `other`, which must have the same size, over this image.
    mutating func restore(_ rect: IntRect, from other: Bitmap) {
        let rect = rect.intersection(bounds)
        guard !rect.isEmpty, other.width == width, other.height == height else { return }
        for y in rect.y ..< rect.maxY {
            let start = (y * width + rect.x) * 4
            let end = start + rect.width * 4
            pixels.replaceSubrange(start ..< end, with: other.pixels[start ..< end])
        }
    }
}
