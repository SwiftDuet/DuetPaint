/// Implemented by whoever wants to know when the settings change.
@MainActor
protocol PaintSettingsObserver: AnyObject {
    /// Some of the settings changed.
    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes)
}

/// What the tool windows change and every document uses: the tool, the two colours and the width of the stroke.
///
/// There is one for the whole application. Each document's ``PaintModel`` reads it when the user paints, so a change
/// made in a tool window applies to whichever document the user draws in next.
@MainActor
final class PaintSettings {
    /// What changed, for ``PaintSettingsObserver/paintSettings(_:didChange:)``.
    struct Changes: OptionSet {
        let rawValue: Int
        static let tool = Changes(rawValue: 1 << 0)
        /// The primary or the secondary colour.
        static let colors = Changes(rawValue: 1 << 1)
        static let strokeWidth = Changes(rawValue: 1 << 2)
        /// What ``PaintSettings/footprint`` says.
        static let footprint = Changes(rawValue: 1 << 3)
        static let all: Changes = [.tool, .colors, .strokeWidth, .footprint]
    }

    private struct WeakObserver {
        weak var value: (any PaintSettingsObserver)?
    }

    /// The stroke widths the user chooses from.
    static let strokeWidths = [1, 2, 4, 8, 16]

    private(set) var tool = Tool.brush
    /// The colour of the left button: what paints, the border of a shape without a fill, and the fill of one with.
    private(set) var primary = RGB.black
    /// The colour of the right button: the border of a filled shape, what the eraser leaves, and the colour that a
    /// selection treats as transparent when it is copied or moved.
    private(set) var secondary = RGB.white
    private(set) var strokeWidth = 2

    private var observers: [WeakObserver] = []

    /// The width in pixels of what the tool touches around the pointer, for the page to draw a cursor of that size.
    /// It is 0 for tools that touch a single point or none.
    var footprint: Int {
        switch tool {
        case .brush: strokeWidth
        case .eraser: eraserSize
        case .spray: 2 * sprayRadius
        default: 0
        }
    }

    /// The side in pixels of the eraser's square.
    var eraserSize: Int { 4 + 2 * strokeWidth }

    /// The radius in pixels of the spray's disc.
    var sprayRadius: Int { 6 + 3 * strokeWidth }

    func addObserver(_ observer: some PaintSettingsObserver) {
        observers.removeAll { $0.value == nil }
        observers.append(WeakObserver(value: observer))
    }

    private func notify(_ changes: Changes) {
        for observer in observers { observer.value?.paintSettings(self, didChange: changes) }
    }

    func selectTool(_ newTool: Tool) {
        guard newTool != tool else { return }
        tool = newTool
        notify([.tool, .footprint])
    }

    func selectPrimary(_ color: RGB) {
        guard color != primary else { return }
        primary = color
        notify(.colors)
    }

    func selectSecondary(_ color: RGB) {
        guard color != secondary else { return }
        secondary = color
        notify(.colors)
    }

    func selectStrokeWidth(_ width: Int) {
        let width = min(max(width, 1), 64)
        guard width != strokeWidth else { return }
        strokeWidth = width
        notify([.strokeWidth, .footprint])
    }
}
