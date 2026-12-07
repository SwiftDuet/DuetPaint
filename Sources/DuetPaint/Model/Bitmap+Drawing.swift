import Foundation

/// The shape of the pen that strokes are drawn with.
enum BrushShape: Sendable {
    case round
    case square
}

/// A pen: a shape of pixels, stamped along a path. Rows are kept as spans so that stamping is fast.
struct Brush: Sendable {
    /// One row of the stamp: `dy` rows below the centre, from `dx0` to `dx1` (included) either side of it.
    struct Span: Sendable {
        var dy: Int
        var dx0: Int
        var dx1: Int
    }

    let size: Int
    let spans: [Span]

    /// How far the stamp reaches from its centre in any direction; enough to size a dirty rectangle.
    var reach: Int { size }

    init(size: Int, shape: BrushShape) {
        let size = max(size, 1)
        self.size = size
        let half = size / 2
        let radius = Double(size) / 2
        var spans = [Span]()
        for j in 0 ..< size {
            var first = -1, last = -1
            for i in 0 ..< size {
                let inside: Bool
                switch shape {
                case .square:
                    inside = true
                case .round:
                    let dx = Double(i) + 0.5 - radius
                    let dy = Double(j) + 0.5 - radius
                    inside = dx * dx + dy * dy <= radius * radius
                }
                if inside {
                    if first < 0 { first = i }
                    last = i
                }
            }
            if first >= 0 {
                spans.append(Span(dy: j - half, dx0: first - half, dx1: last - half))
            }
        }
        self.spans = spans
    }
}

extension Bitmap {
    /// Fills a rectangle, clipped to the image.
    @discardableResult
    mutating func fill(_ rect: IntRect, with color: RGB) -> IntRect {
        let rect = rect.intersection(bounds)
        for y in rect.y ..< rect.maxY {
            fillSpan(y: y, x: rect.x, count: rect.width, color: color)
        }
        return rect
    }

    /// Stamps the brush with its centre at a pixel.
    @discardableResult
    mutating func stamp(_ brush: Brush, at point: IntPoint, color: RGB) -> IntRect {
        for span in brush.spans {
            let y = point.y + span.dy
            guard y >= 0, y < height else { continue }
            let x0 = max(point.x + span.dx0, 0)
            let x1 = min(point.x + span.dx1, width - 1)
            if x1 >= x0 {
                fillSpan(y: y, x: x0, count: x1 - x0 + 1, color: color)
            }
        }
        return IntRect(x: point.x, y: point.y, width: 1, height: 1).outset(brush.reach).intersection(bounds)
    }

    /// Draws a straight line by stamping the brush at every step (Bresenham).
    @discardableResult
    mutating func line(from a: IntPoint, to b: IntPoint, brush: Brush, color: RGB) -> IntRect {
        let dx = abs(b.x - a.x), dy = -abs(b.y - a.y)
        let sx = a.x < b.x ? 1 : -1, sy = a.y < b.y ? 1 : -1
        var error = dx + dy
        var point = a
        var touched = IntRect.zero
        while true {
            touched = touched.union(stamp(brush, at: point, color: color))
            if point == b { break }
            let doubled = 2 * error
            if doubled >= dy {
                error += dy
                point.x += sx
            }
            if doubled <= dx {
                error += dx
                point.y += sy
            }
        }
        return touched
    }

    /// Draws the lines between consecutive points, and from the last to the first if `closed`.
    @discardableResult
    mutating func polyline(_ points: [IntPoint], closed: Bool, brush: Brush, color: RGB) -> IntRect {
        guard let first = points.first else { return .zero }
        var touched = stamp(brush, at: first, color: color)
        for (a, b) in zip(points, points.dropFirst()) {
            touched = touched.union(line(from: a, to: b, brush: brush, color: color))
        }
        if closed, points.count > 2, let last = points.last {
            touched = touched.union(line(from: last, to: first, brush: brush, color: color))
        }
        return touched
    }

    /// Fills the inside of a polygon (even-odd rule). A pixel is inside if its centre is.
    @discardableResult
    mutating func fillPolygon(_ points: [DoublePoint], color: RGB) -> IntRect {
        guard points.count >= 3 else { return .zero }
        let minY = max(Int(points.map(\.y).min()!.rounded(.up)), 0)
        let maxY = min(Int(points.map(\.y).max()!.rounded(.down)), height - 1)
        guard minY <= maxY else { return .zero }
        var touched = IntRect.zero
        var crossings = [Double]()
        for y in minY ... maxY {
            crossings.removeAll(keepingCapacity: true)
            let yy = Double(y)
            var previous = points[points.count - 1]
            for current in points {
                if (previous.y <= yy && yy < current.y) || (current.y <= yy && yy < previous.y) {
                    crossings.append(previous.x + (yy - previous.y) * (current.x - previous.x) / (current.y - previous.y))
                }
                previous = current
            }
            crossings.sort()
            var i = 0
            while i + 1 < crossings.count {
                let x0 = max(Int(crossings[i].rounded(.up)), 0)
                let x1 = min(Int(crossings[i + 1].rounded(.down)), width - 1)
                if x1 >= x0 {
                    fillSpan(y: y, x: x0, count: x1 - x0 + 1, color: color)
                    touched = touched.union(IntRect(x: x0, y: y, width: x1 - x0 + 1, height: 1))
                }
                i += 2
            }
        }
        return touched
    }

    /// Replaces the region of connected pixels that have the colour of the pixel at `start` with `color`.
    @discardableResult
    mutating func floodFill(from start: IntPoint, color: RGB) -> IntRect {
        guard contains(x: start.x, y: start.y) else { return .zero }
        let target = self[start.x, start.y]
        guard target != color else { return .zero }
        var touched = IntRect.zero
        var stack = [start]
        while let seed = stack.popLast() {
            guard self[seed.x, seed.y] == target else { continue }
            var left = seed.x, right = seed.x
            while left > 0, self[left - 1, seed.y] == target { left -= 1 }
            while right < width - 1, self[right + 1, seed.y] == target { right += 1 }
            fillSpan(y: seed.y, x: left, count: right - left + 1, color: color)
            touched = touched.union(IntRect(x: left, y: seed.y, width: right - left + 1, height: 1))
            for y in [seed.y - 1, seed.y + 1] where y >= 0 && y < height {
                var x = left
                while x <= right {
                    if self[x, y] == target {
                        stack.append(IntPoint(x: x, y: y))
                        while x <= right, self[x, y] == target { x += 1 }
                    } else {
                        x += 1
                    }
                }
            }
        }
        return touched
    }

    /// Scatters `dots` pixels at random inside a disc.
    @discardableResult
    mutating func spray(
        at center: IntPoint,
        radius: Int,
        dots: Int,
        color: RGB,
        using generator: inout some RandomNumberGenerator
    ) -> IntRect {
        let radius = max(radius, 1)
        for _ in 0 ..< dots {
            let angle = Double.random(in: 0 ..< 2 * .pi, using: &generator)
            let distance = Double.random(in: 0 ... 1, using: &generator).squareRoot() * Double(radius)
            set(
                x: center.x + Int((cos(angle) * distance).rounded()),
                y: center.y + Int((sin(angle) * distance).rounded()),
                to: color
            )
        }
        return IntRect(x: center.x, y: center.y, width: 1, height: 1).outset(radius + 1).intersection(bounds)
    }
}

// MARK: - Outlines of shapes

/// The outlines of the shapes that are drawn between two corners.
enum ShapeOutline {
    /// The ellipse that fits in the rectangle. `inflate` is how far to push the outline out: 0 for the path of a
    /// stroke, which runs through the middle of the pixels, and 0.5 for a filled shape, which covers whole pixels.
    static func ellipse(in rect: IntRect, inflate: Double) -> [DoublePoint] {
        let a = Double(rect.width - 1) / 2 + inflate
        let b = Double(rect.height - 1) / 2 + inflate
        let cx = Double(rect.x) + Double(rect.width - 1) / 2
        let cy = Double(rect.y) + Double(rect.height - 1) / 2
        let steps = max(32, Int(3.2 * (a + b)))
        return (0 ..< steps).map { i in
            let angle = 2 * Double.pi * Double(i) / Double(steps)
            return DoublePoint(x: cx + a * cos(angle), y: cy + b * sin(angle))
        }
    }

    /// The rectangle with rounded corners; see ``ellipse(in:inflate:)`` for `inflate`.
    static func roundedRectangle(in rect: IntRect, inflate: Double) -> [DoublePoint] {
        let left = Double(rect.x) - inflate, top = Double(rect.y) - inflate
        let right = Double(rect.maxX - 1) + inflate, bottom = Double(rect.maxY - 1) + inflate
        let radius = min(16, min(right - left, bottom - top) / 2)
        let corners = [
            (right - radius, top + radius, -Double.pi / 2),
            (right - radius, bottom - radius, 0),
            (left + radius, bottom - radius, Double.pi / 2),
            (left + radius, top + radius, Double.pi),
        ]
        var points = [DoublePoint]()
        for (cx, cy, start) in corners {
            for step in 0 ... 8 {
                let angle = start + Double.pi / 2 * Double(step) / 8
                points.append(DoublePoint(x: cx + radius * cos(angle), y: cy + radius * sin(angle)))
            }
        }
        return points
    }
}

extension [DoublePoint] {
    /// The points rounded to whole pixels, without repeating a pixel twice in a row.
    var pixels: [IntPoint] {
        var result = [IntPoint]()
        for point in self {
            let pixel = IntPoint(x: Int(point.x.rounded()), y: Int(point.y.rounded()))
            if result.last != pixel { result.append(pixel) }
        }
        return result
    }
}

extension [IntPoint] {
    var doubles: [DoublePoint] {
        map { DoublePoint(x: Double($0.x), y: Double($0.y)) }
    }

    /// The smallest rectangle that holds every point, or an empty one.
    var boundingRect: IntRect {
        guard let first else { return .zero }
        return dropFirst().reduce(IntRect(from: first, to: first)) { $0.union(IntRect(from: $1, to: $1)) }
    }
}
