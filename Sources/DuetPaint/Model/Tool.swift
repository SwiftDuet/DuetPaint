/// The tools of the tools window.
enum Tool: String, Codable, CaseIterable, Sendable {
    case lasso, select, hand, text
    case bucket, spray, brush, pencil, eraser
    case line
    case rectangle, filledRectangle
    case roundedRectangle, filledRoundedRectangle
    case oval, filledOval
    case freeform, filledFreeform
    case polygon, filledPolygon

    /// Whether the tool draws a shape between the point where the button went down and the one where it is now.
    var isShape: Bool {
        switch self {
        case .line, .rectangle, .filledRectangle, .roundedRectangle, .filledRoundedRectangle, .oval, .filledOval: true
        default: false
        }
    }

    /// Whether the tool fills the shape it draws, with the primary colour inside a border of the secondary one.
    var isFilled: Bool {
        switch self {
        case .filledRectangle, .filledRoundedRectangle, .filledOval, .filledFreeform, .filledPolygon: true
        default: false
        }
    }

    /// Whether the tool makes a selection.
    var isSelection: Bool {
        self == .lasso || self == .select
    }

    /// Whether the width of the stroke changes what the tool paints: the line of a brush, a line or a border. The
    /// pencil always has one pixel, and the others paint no line.
    var usesStrokeWidth: Bool {
        switch self {
        case .brush, .eraser, .spray, .line, .rectangle, .roundedRectangle, .oval, .freeform, .polygon,
             .filledRectangle, .filledRoundedRectangle, .filledOval, .filledFreeform, .filledPolygon: true
        case .lasso, .select, .hand, .text, .bucket, .pencil: false
        }
    }

    /// The tools in the groups that the Tools menu separates.
    static let groups: [[Tool]] = [
        [.lasso, .select, .hand, .text],
        [.bucket, .spray, .brush, .pencil, .eraser],
        [.line],
        [.rectangle, .filledRectangle],
        [.roundedRectangle, .filledRoundedRectangle],
        [.oval, .filledOval],
        [.freeform, .filledFreeform],
        [.polygon, .filledPolygon],
    ]

    /// The tool's name, as the Tools menu shows it.
    var title: String {
        switch self {
        case .lasso: "Lasso"
        case .select: "Select"
        case .hand: "Hand"
        case .text: "Text"
        case .bucket: "Bucket"
        case .spray: "Spray"
        case .brush: "Brush"
        case .pencil: "Pencil"
        case .eraser: "Eraser"
        case .line: "Line"
        case .rectangle: "Rectangle"
        case .filledRectangle: "Filled Rectangle"
        case .roundedRectangle: "Rounded Rectangle"
        case .filledRoundedRectangle: "Filled Rounded Rectangle"
        case .oval: "Oval"
        case .filledOval: "Filled Oval"
        case .freeform: "Freeform"
        case .filledFreeform: "Filled Freeform"
        case .polygon: "Polygon"
        case .filledPolygon: "Filled Polygon"
        }
    }
}
