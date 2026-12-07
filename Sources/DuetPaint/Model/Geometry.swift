/// A pixel position in the image. The origin is the top-left pixel; `x` grows to the right and `y` downwards.
struct IntPoint: Hashable, Sendable {
    var x: Int
    var y: Int
}

/// A point with fractional coordinates, used to describe the outlines of shapes before they are drawn.
struct DoublePoint: Hashable, Sendable {
    var x: Double
    var y: Double
}

/// A rectangle of whole pixels. An empty rectangle has no width or no height.
struct IntRect: Hashable, Sendable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    static let zero = IntRect(x: 0, y: 0, width: 0, height: 0)

    var maxX: Int { x + width }
    var maxY: Int { y + height }
    var isEmpty: Bool { width <= 0 || height <= 0 }

    /// The rectangle with two pixels as opposite corners, both included, whatever their order.
    init(from a: IntPoint, to b: IntPoint) {
        x = min(a.x, b.x)
        y = min(a.y, b.y)
        width = abs(a.x - b.x) + 1
        height = abs(a.y - b.y) + 1
    }

    init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The smallest rectangle that holds both. An empty rectangle adds nothing.
    func union(_ other: IntRect) -> IntRect {
        if isEmpty { return other }
        if other.isEmpty { return self }
        let left = min(x, other.x), top = min(y, other.y)
        return IntRect(x: left, y: top, width: max(maxX, other.maxX) - left, height: max(maxY, other.maxY) - top)
    }

    /// The part that both rectangles share, or an empty rectangle.
    func intersection(_ other: IntRect) -> IntRect {
        let left = max(x, other.x), top = max(y, other.y)
        let right = min(maxX, other.maxX), bottom = min(maxY, other.maxY)
        guard right > left, bottom > top else { return .zero }
        return IntRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// The rectangle grown by `amount` pixels on every side.
    func outset(_ amount: Int) -> IntRect {
        IntRect(x: x - amount, y: y - amount, width: width + 2 * amount, height: height + 2 * amount)
    }

    func offset(dx: Int, dy: Int) -> IntRect {
        IntRect(x: x + dx, y: y + dy, width: width, height: height)
    }

    func contains(_ point: IntPoint) -> Bool {
        point.x >= x && point.x < maxX && point.y >= y && point.y < maxY
    }
}

extension IntRect? {
    /// The union of two optional rectangles, where `nil` is the empty one.
    func union(_ other: IntRect) -> IntRect {
        self?.union(other) ?? other
    }
}
