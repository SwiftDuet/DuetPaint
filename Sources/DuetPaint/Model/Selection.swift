/// The part of the image the user has selected: a rectangle, or the inside of a lasso.
struct Selection: Equatable, Sendable {
    /// Which pixels of the bounds belong to a lasso selection, row by row. `nil` for a rectangular selection.
    var mask: [Bool]?
    var bounds: IntRect
    /// The outline of a lasso selection, relative to the bounds; empty for a rectangular one.
    var outline: [IntPoint]

    init(bounds: IntRect) {
        self.bounds = bounds
        mask = nil
        outline = []
    }

    /// A selection from a closed path, whose pixels are those inside it. `nil` if it holds none inside `canvas`.
    init?(lasso path: [IntPoint], in canvas: IntRect) {
        let bounds = path.boundingRect.intersection(canvas)
        guard path.count >= 3, !bounds.isEmpty else { return nil }
        // Draw the shape in a scratch image and read it back: the same code that fills shapes decides what is inside.
        var scratch = Bitmap(width: bounds.width, height: bounds.height, fill: .white)
        let relative = path.map { IntPoint(x: $0.x - bounds.x, y: $0.y - bounds.y) }
        scratch.fillPolygon(relative.doubles, color: .black)
        scratch.polyline(relative, closed: true, brush: Brush(size: 1, shape: .square), color: .black)
        self.bounds = bounds
        outline = relative
        mask = (0 ..< bounds.width * bounds.height).map { scratch.pixels[$0 * 4] == 0 }
    }

    /// Whether a pixel of the image is selected.
    func contains(_ point: IntPoint) -> Bool {
        guard bounds.contains(point) else { return false }
        guard let mask else { return true }
        return mask[(point.y - bounds.y) * bounds.width + (point.x - bounds.x)]
    }

    func offset(dx: Int, dy: Int) -> Selection {
        var moved = self
        moved.bounds = bounds.offset(dx: dx, dy: dy)
        return moved
    }
}

/// The pixels of a selection, lifted from the image so that they can be put down somewhere else.
struct LiftedPixels: Sendable {
    let width: Int
    let height: Int
    let rgba: [UInt8]
    /// Which pixels are put down, row by row: those of a lasso's inside that aren't transparent. `nil` if all are.
    let mask: [Bool]?

    /// Reads the selected pixels. Those outside the image are white.
    ///
    /// - Parameter transparent: The colour whose pixels aren't put down, so that what is under them shows through.
    init(_ selection: Selection, from bitmap: Bitmap, transparent: RGB? = nil) {
        width = selection.bounds.width
        height = selection.bounds.height
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 4)
        var kept = selection.mask ?? [Bool](repeating: true, count: width * height)
        var hasTransparent = false
        for j in 0 ..< height {
            for i in 0 ..< width {
                let color = bitmap[selection.bounds.x + i, selection.bounds.y + j]
                bytes.append(contentsOf: [color.r, color.g, color.b, 255])
                if color == transparent {
                    kept[j * width + i] = false
                    hasTransparent = true
                }
            }
        }
        rgba = bytes
        mask = selection.mask != nil || hasTransparent ? kept : nil
    }
}

extension Bitmap {
    /// Paints a colour over the selected pixels.
    @discardableResult
    mutating func clear(_ selection: Selection, with color: RGB = .white) -> IntRect {
        guard let mask = selection.mask else { return fill(selection.bounds, with: color) }
        let bounds = selection.bounds
        for j in 0 ..< bounds.height {
            for i in 0 ..< bounds.width where mask[j * bounds.width + i] {
                set(x: bounds.x + i, y: bounds.y + j, to: color)
            }
        }
        return bounds.intersection(self.bounds)
    }

    /// Puts lifted pixels down with their top-left corner at `origin`.
    @discardableResult
    mutating func put(_ lifted: LiftedPixels, at origin: IntPoint) -> IntRect {
        for j in 0 ..< lifted.height {
            let y = origin.y + j
            guard y >= 0, y < height else { continue }
            for i in 0 ..< lifted.width {
                let x = origin.x + i
                guard x >= 0, x < width else { continue }
                if let mask = lifted.mask, !mask[j * lifted.width + i] { continue }
                let k = (j * lifted.width + i) * 4
                set(x: x, y: y, to: RGB(r: lifted.rgba[k], g: lifted.rgba[k + 1], b: lifted.rgba[k + 2]))
            }
        }
        return IntRect(x: origin.x, y: origin.y, width: lifted.width, height: lifted.height).intersection(bounds)
    }
}
