import Foundation

/// The keys that change what a gesture does.
struct Modifiers: Sendable {
    var shift = false
    var alt = false
}

/// Implemented by whoever wants to know when the model changes. Every method has an empty default.
@MainActor
protocol PaintModelObserver: AnyObject {
    /// Something other than the pixels changed.
    func paintModel(_ model: PaintModel, didChange changes: PaintModel.Changes)
    /// The pixels of a rectangle changed. It is called often while the user draws.
    func paintModel(_ model: PaintModel, didPaint area: IntRect)
    /// A gesture ended: the pixels are final until the next one.
    func paintModelDidFinishGesture(_ model: PaintModel)
}

extension PaintModelObserver {
    func paintModel(_ model: PaintModel, didChange changes: PaintModel.Changes) {}
    func paintModel(_ model: PaintModel, didPaint area: IntRect) {}
    func paintModelDidFinishGesture(_ model: PaintModel) {}
}

/// The model of one document: the image, its selection and history, and the rules of painting. It knows nothing about
/// windows or the web.
///
/// The tool, the colours and the width of the stroke aren't the document's: they're the application's
/// ``PaintSettings``, shared by every document.
///
/// The page sends what the user does with the mouse as a gesture: ``press(at:modifiers:clickCount:)``, any number of
/// ``drag(to:modifiers:)`` and a ``release(at:modifiers:)``. The model paints, and tells its observers which
/// rectangle changed.
@MainActor
final class PaintModel: PaintSettingsObserver {
    /// What changed, for ``PaintModelObserver/paintModel(_:didChange:)``.
    struct Changes: OptionSet {
        let rawValue: Int
        static let selection = Changes(rawValue: 1 << 0)
        /// The name, the size, the modified flag or what can be undone.
        static let document = Changes(rawValue: 1 << 1)
        /// What ``PaintModel/caret`` says.
        static let caret = Changes(rawValue: 1 << 2)
        static let all: Changes = [.selection, .document, .caret]
    }

    /// The two colours that a gesture paints with, as the button that started it chooses them: the left button's
    /// primary is the primary and the right button's swaps them.
    private struct Ink {
        /// What paints: a line, the border of a shape without a fill, and the fill of one with.
        var primary: RGB
        /// The border of a filled shape, and what the eraser leaves.
        var secondary: RGB
    }

    /// A saved state: what undo and redo go back to.
    private struct Snapshot {
        var bitmap: Bitmap
        var selection: Selection?
    }

    /// How a selection is dragged.
    private enum MoveMode {
        /// Only the selection's frame moves, as in Photoshop's marquee; the pixels stay where they are.
        case frame
        /// The pixels are copied to the new place, and the original stays.
        case copy
        /// The pixels leave their place, which becomes the secondary colour, and go to the new one.
        case move
    }

    private struct Move {
        var start: IntPoint
        var original: Selection
        var lifted: LiftedPixels
        /// The image without the selection, or with it still in place when copying.
        var base: Bitmap
        var mode: MoveMode
        var dirty: IntRect
    }

    private enum Gesture {
        case stroke(last: IntPoint, brush: Brush, color: RGB)
        case spray
        case shape(anchor: IntPoint, base: Bitmap, dirty: IntRect)
        case freeform(points: [IntPoint], base: Bitmap)
        case lasso(points: [IntPoint])
        case marquee(anchor: IntPoint)
        case move(Move)
        case polygon(points: [IntPoint], base: Bitmap, dirty: IntRect)
        case text(TextSession)
    }

    /// Text that is being typed: the characters are in the image, and can still be changed until the session ends.
    private struct TextSession {
        var origin: IntPoint
        var lines = [""]
        /// The image before the text, which the text is drawn over again at each change.
        var base: Bitmap
        var color: RGB
        var dirty = IntRect.zero
    }

    private struct WeakObserver {
        weak var value: (any PaintModelObserver)?
    }

    /// The tool, the colours and the stroke, which every document shares.
    let settings: PaintSettings
    private(set) var bitmap: Bitmap
    private(set) var selection: Selection?
    private(set) var name: String
    private(set) var fileURL: URL?
    private(set) var isModified = false

    private var tool: Tool { settings.tool }
    private var strokeWidth: Int { settings.strokeWidth }

    /// Whether the document is a new one that nothing has changed: nothing is lost by replacing it with another.
    var isPristine: Bool { !isModified && fileURL == nil && undoStack.isEmpty && redoStack.isEmpty }

    /// The cell where the next character typed will go, while text is being typed.
    var caret: IntRect? {
        guard case let .text(session) = gesture else { return nil }
        return IntRect(
            x: session.origin.x + session.lines[session.lines.count - 1].count * BitmapFont.width,
            y: session.origin.y + (session.lines.count - 1) * BitmapFont.height,
            width: BitmapFont.width,
            height: BitmapFont.height
        )
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    /// The state when the current gesture began, kept until it ends to know whether it changed the image.
    private var pending: Snapshot?
    private var gesture: Gesture?
    private var observers: [WeakObserver] = []
    private var ink = Ink(primary: .black, secondary: .white)
    private var sprayCenter = IntPoint(x: 0, y: 0)
    private var sprayTask: Task<Void, Never>?
    private var generator = SystemRandomNumberGenerator()

    /// The memory that undo may use, in bytes.
    private static let undoBudget = 192 * 1024 * 1024

    init(width: Int = 640, height: Int = 480, name: String = "untitled", settings: PaintSettings = PaintSettings()) {
        bitmap = Bitmap(width: width, height: height)
        self.name = name
        self.settings = settings
        settings.addObserver(self)
    }

    // MARK: Observers

    func addObserver(_ observer: some PaintModelObserver) {
        observers.removeAll { $0.value == nil }
        observers.append(WeakObserver(value: observer))
    }

    private func notify(_ changes: Changes) {
        for observer in observers { observer.value?.paintModel(self, didChange: changes) }
    }

    private func painted(_ area: IntRect) {
        let area = area.intersection(bitmap.bounds)
        guard !area.isEmpty else { return }
        for observer in observers { observer.value?.paintModel(self, didPaint: area) }
    }

    private func finished() {
        for observer in observers { observer.value?.paintModelDidFinishGesture(self) }
    }

    // MARK: Settings

    /// A change of tool ends a polygon that is being drawn, and the text that is being typed.
    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes) {
        guard changes.contains(.tool) else { return }
        if case .polygon = gesture { cancel() }
        if case .text = gesture { endGesture() }
    }

    // MARK: Gestures

    /// The button went down at a pixel.
    ///
    /// - Parameters:
    ///   - clickCount: 1 for a click, 2 for the second click of a double click.
    ///   - secondaryButton: Whether the button is the right one, which paints with the colours swapped.
    func press(at point: IntPoint, modifiers: Modifiers, clickCount: Int = 1, secondaryButton: Bool = false) {
        if case .polygon = gesture, tool == .polygon || tool == .filledPolygon {
            addPolygonVertex(point, clickCount: clickCount)
            return
        }
        if gesture != nil { endGesture() }
        ink = secondaryButton
            ? Ink(primary: settings.secondary, secondary: settings.primary)
            : Ink(primary: settings.primary, secondary: settings.secondary)
        switch tool {
        case .hand:
            break
        case .pencil, .brush, .eraser:
            beginChange()
            let brush: Brush
            let paint: RGB
            switch tool {
            case .pencil: (brush, paint) = (Brush(size: 1, shape: .square), ink.primary)
            case .brush: (brush, paint) = (Brush(size: strokeWidth, shape: .round), ink.primary)
            default: (brush, paint) = (Brush(size: settings.eraserSize, shape: .square), ink.secondary)
            }
            painted(bitmap.stamp(brush, at: point, color: paint))
            gesture = .stroke(last: point, brush: brush, color: paint)
        case .spray:
            beginChange()
            sprayCenter = point
            sprayOnce()
            gesture = .spray
            sprayTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(25))
                    guard let self, case .spray = self.gesture else { return }
                    self.sprayOnce()
                }
            }
        case .text:
            beginChange()
            gesture = .text(TextSession(origin: point, base: bitmap, color: ink.primary))
            notify(.caret)
        case .bucket:
            beginChange()
            painted(bitmap.floodFill(from: point, color: ink.primary))
            endGesture()
        case .line, .rectangle, .filledRectangle, .roundedRectangle, .filledRoundedRectangle, .oval, .filledOval:
            beginChange()
            gesture = .shape(anchor: point, base: bitmap, dirty: .zero)
            dragShape(to: point, modifiers: modifiers)
        case .freeform, .filledFreeform:
            beginChange()
            gesture = .freeform(points: [point], base: bitmap)
            painted(bitmap.stamp(previewBrush, at: point, color: borderColor))
        case .polygon, .filledPolygon:
            beginChange()
            gesture = .polygon(points: [point], base: bitmap, dirty: .zero)
            previewPolygon(hover: point)
        case .select, .lasso:
            if let selection, selection.contains(point) {
                startMove(at: point, selection: selection, modifiers: modifiers)
            } else {
                setSelection(nil)
                gesture = tool == .select ? .marquee(anchor: point) : .lasso(points: [point])
            }
        }
    }

    /// The pointer moved with the button down.
    func drag(to point: IntPoint, modifiers: Modifiers) {
        switch gesture {
        case let .stroke(last, brush, paint):
            painted(bitmap.line(from: last, to: point, brush: brush, color: paint))
            gesture = .stroke(last: point, brush: brush, color: paint)
        case .spray:
            sprayCenter = point
        case .shape:
            dragShape(to: point, modifiers: modifiers)
        case .freeform(var points, let base):
            if let last = points.last, last != point {
                points.append(point)
                painted(bitmap.line(from: last, to: point, brush: previewBrush, color: borderColor))
                gesture = .freeform(points: points, base: base)
            }
        case .lasso(var points):
            points.append(point)
            let bounds = points.boundingRect.intersection(bitmap.bounds)
            if bounds.isEmpty {
                setSelection(nil)
            } else {
                var preview = Selection(bounds: bounds)
                preview.outline = points.map { IntPoint(x: $0.x - bounds.x, y: $0.y - bounds.y) }
                setSelection(preview)
            }
            gesture = .lasso(points: points)
        case let .marquee(anchor):
            let bounds = IntRect(from: anchor, to: point).intersection(bitmap.bounds)
            setSelection(bounds.isEmpty ? nil : Selection(bounds: bounds))
        case let .move(move):
            dragMove(move, to: point)
        case .polygon, .text, nil:
            break
        }
    }

    /// The pointer moved with no button down. Only a polygon that is being drawn cares.
    func hover(to point: IntPoint, modifiers: Modifiers) {
        if case .polygon = gesture { previewPolygon(hover: point) }
    }

    /// The button went up.
    func release(at point: IntPoint, modifiers: Modifiers) {
        switch gesture {
        case .freeform(var points, let base):
            if points.last != point { points.append(point) }
            finishFreeform(points: points, base: base)
            endGesture()
        case let .lasso(points):
            let lasso = Selection(lasso: points, in: bitmap.bounds)
            setSelection(lasso)
            endGesture()
        case let .marquee(anchor):
            let bounds = IntRect(from: anchor, to: point).intersection(bitmap.bounds)
            let isClick = abs(point.x - anchor.x) < 2 && abs(point.y - anchor.y) < 2
            setSelection(bounds.isEmpty || isClick ? nil : Selection(bounds: bounds))
            endGesture()
        case .polygon, .text, nil:
            break
        case .stroke, .spray, .shape, .move:
            endGesture()
        }
    }

    /// Escape: gives up the polygon being drawn, or else removes the selection.
    func cancel() {
        if case let .polygon(_, base, dirty) = gesture {
            bitmap.restore(dirty, from: base)
            painted(dirty)
            pending = nil
            gesture = nil
            finished()
        } else if case .text = gesture {
            endGesture()
        } else if gesture == nil {
            setSelection(nil)
        }
    }

    /// Paints the selection with the secondary colour.
    func clearSelection() {
        guard let selection, gesture == nil else { return }
        beginChange()
        painted(bitmap.clear(selection, with: settings.secondary))
        commitPending()
        finished()
    }

    // MARK: Gestures, in detail

    /// Saves the state before a gesture that may change the image, and takes the selection away.
    private func beginChange() {
        pending = Snapshot(bitmap: bitmap, selection: selection)
        if tool != .select, tool != .lasso { setSelection(nil) }
    }

    /// Ends the gesture, and records it for undo if it changed the image.
    private func endGesture() {
        sprayTask?.cancel()
        sprayTask = nil
        let wasTyping = caret != nil
        gesture = nil
        commitPending()
        if wasTyping { notify(.caret) }
        finished()
    }

    private func commitPending() {
        guard let pending else { return }
        self.pending = nil
        guard bitmap != pending.bitmap else { return }
        undoStack.append(pending)
        let limit = min(max(Self.undoBudget / (bitmap.width * bitmap.height * 4), 2), 30)
        if undoStack.count > limit { undoStack.removeFirst(undoStack.count - limit) }
        redoStack.removeAll()
        isModified = true
        notify(.document)
    }

    private func setSelection(_ new: Selection?) {
        guard new != selection else { return }
        selection = new
        notify(.selection)
    }

    private func sprayOnce() {
        let radius = settings.sprayRadius
        painted(bitmap.spray(at: sprayCenter, radius: radius, dots: max(6, radius * radius / 12), color: ink.primary,
                             using: &generator))
    }

    /// The pen of the border of a freeform shape or a polygon, which also shows it while it is being drawn.
    private var previewBrush: Brush {
        Brush(size: strokeWidth, shape: .round)
    }

    /// The colour of a shape's border: the secondary one around a fill, and the primary one, which paints, when the
    /// shape has none.
    private var borderColor: RGB {
        tool.isFilled ? ink.secondary : ink.primary
    }

    // MARK: Shapes

    private func dragShape(to point: IntPoint, modifiers: Modifiers) {
        guard case let .shape(anchor, base, dirty) = gesture else { return }
        bitmap.restore(dirty, from: base)
        let end = modifiers.shift ? Self.constrained(tool, from: anchor, to: point) : point
        let area = render(tool, from: anchor, to: end)
        painted(dirty.union(area))
        gesture = .shape(anchor: anchor, base: base, dirty: area)
    }

    /// With Shift held: squares and circles, and lines at multiples of 45°.
    static func constrained(_ tool: Tool, from a: IntPoint, to b: IntPoint) -> IntPoint {
        var dx = b.x - a.x, dy = b.y - a.y
        if tool == .line {
            if abs(dx) > 2 * abs(dy) {
                dy = 0
            } else if abs(dy) > 2 * abs(dx) {
                dx = 0
            } else {
                let side = max(abs(dx), abs(dy))
                dx = dx < 0 ? -side : side
                dy = dy < 0 ? -side : side
            }
        } else {
            let side = max(abs(dx), abs(dy))
            dx = dx < 0 ? -side : side
            dy = dy < 0 ? -side : side
        }
        return IntPoint(x: a.x + dx, y: a.y + dy)
    }

    /// Draws a shape between two corners, and returns what it may have changed.
    ///
    /// A line and the border of a shape without a fill have the primary colour. A filled shape has the primary colour
    /// inside a border of the stroke's width in the secondary colour.
    private func render(_ tool: Tool, from a: IntPoint, to b: IntPoint) -> IntRect {
        let rect = IntRect(from: a, to: b)
        let round = Brush(size: strokeWidth, shape: .round)
        let reach = rect.outset(strokeWidth + 1)
        let border = borderColor
        switch tool {
        case .line:
            return bitmap.line(from: a, to: b, brush: round, color: ink.primary)
        case .rectangle, .filledRectangle:
            var area = IntRect.zero
            if tool == .filledRectangle { area = bitmap.fill(rect, with: ink.primary) }
            let square = Brush(size: strokeWidth, shape: .square)
            let corners = [
                IntPoint(x: rect.x, y: rect.y), IntPoint(x: rect.maxX - 1, y: rect.y),
                IntPoint(x: rect.maxX - 1, y: rect.maxY - 1), IntPoint(x: rect.x, y: rect.maxY - 1),
            ]
            return area.union(bitmap.polyline(corners, closed: true, brush: square, color: border))
        case .roundedRectangle, .filledRoundedRectangle, .oval, .filledOval:
            let isOval = tool == .oval || tool == .filledOval
            let outline = isOval
                ? ShapeOutline.ellipse(in: rect, inflate: 0)
                : ShapeOutline.roundedRectangle(in: rect, inflate: 0)
            let path = outline.pixels
            // The fill follows the pixels of the border's path, so that it never comes out from under the border.
            if tool == .filledRoundedRectangle || tool == .filledOval {
                bitmap.fillPolygon(path.doubles, color: ink.primary)
            }
            return bitmap.polyline(path, closed: true, brush: round, color: border).union(reach)
        default:
            return .zero
        }
    }

    // MARK: Freeform shapes and polygons

    /// Closes the path of a freeform shape, and draws it as it should stay.
    private func finishFreeform(points: [IntPoint], base: Bitmap) {
        let area = points.boundingRect.outset(strokeWidth + 1)
        bitmap.restore(area, from: base)
        painted(drawClosed(points).union(area))
    }

    /// Draws a closed path as a border, in the secondary colour over the primary one if the tool fills, and in the
    /// primary one if it doesn't.
    private func drawClosed(_ points: [IntPoint]) -> IntRect {
        var area = IntRect.zero
        if tool == .filledFreeform || tool == .filledPolygon {
            area = bitmap.fillPolygon(points.doubles, color: ink.primary)
        }
        return area.union(bitmap.polyline(points, closed: true, brush: previewBrush, color: borderColor))
    }

    private func addPolygonVertex(_ point: IntPoint, clickCount: Int) {
        guard case .polygon(var points, let base, let dirty) = gesture else { return }
        let closes = points.count >= 3 && abs(points[0].x - point.x) <= 3 && abs(points[0].y - point.y) <= 3
        if clickCount >= 2 || closes {
            finishPolygon(points: points, base: base, dirty: dirty)
            return
        }
        if points.last != point { points.append(point) }
        gesture = .polygon(points: points, base: base, dirty: dirty)
        previewPolygon(hover: point)
    }

    private func finishPolygon(points: [IntPoint], base: Bitmap, dirty: IntRect) {
        bitmap.restore(dirty, from: base)
        var area = dirty
        if points.count >= 3 { area = area.union(drawClosed(points)) }
        painted(area)
        endGesture()
    }

    /// Shows the polygon so far and the segment that would join its last vertex to the pointer.
    private func previewPolygon(hover point: IntPoint) {
        guard case let .polygon(points, base, dirty) = gesture else { return }
        bitmap.restore(dirty, from: base)
        let path = points.last == point ? points : points + [point]
        let area = bitmap.polyline(path, closed: false, brush: previewBrush, color: borderColor)
        painted(dirty.union(area))
        gesture = .polygon(points: points, base: base, dirty: area)
    }

    // MARK: Text

    /// Types characters at the caret. A line break starts a new line; control characters are ignored.
    func typeText(_ text: String) {
        guard case var .text(session) = gesture else { return }
        for character in text.precomposedStringWithCanonicalMapping {
            if character.isNewline {
                session.lines.append("")
            } else if BitmapFont.accepts(character) {
                session.lines[session.lines.count - 1].append(character)
            }
        }
        redraw(session)
    }

    /// Deletes the character before the caret, or joins the line to the one before.
    func deleteBackward() {
        guard case var .text(session) = gesture else { return }
        if !session.lines[session.lines.count - 1].isEmpty {
            session.lines[session.lines.count - 1].removeLast()
        } else if session.lines.count > 1 {
            session.lines.removeLast()
        }
        redraw(session)
    }

    /// Draws the text again over the image as it was before it.
    private func redraw(_ session: TextSession) {
        var session = session
        bitmap.restore(session.dirty, from: session.base)
        let area = bitmap.drawText(session.lines, at: session.origin, color: session.color)
        painted(session.dirty.union(area))
        session.dirty = area
        gesture = .text(session)
        notify(.caret)
    }

    // MARK: Moving a selection

    private func startMove(at point: IntPoint, selection: Selection, modifiers: Modifiers) {
        beginChange()
        var base = bitmap
        let mode: MoveMode = modifiers.alt ? .move : modifiers.shift ? .copy : .frame
        if mode == .move { base.clear(selection, with: settings.secondary) }
        gesture = .move(Move(
            start: point,
            original: selection,
            lifted: LiftedPixels(selection, from: bitmap, transparent: settings.secondary),
            base: base,
            mode: mode,
            dirty: .zero
        ))
    }

    private func dragMove(_ move: Move, to point: IntPoint) {
        var move = move
        let dx = point.x - move.start.x, dy = point.y - move.start.y
        let origin = IntPoint(x: move.original.bounds.x + dx, y: move.original.bounds.y + dy)
        switch move.mode {
        case .frame:
            break
        case .move, .copy:
            let restored = move.dirty.union(move.original.bounds)
            bitmap.restore(restored, from: move.base)
            move.dirty = bitmap.put(move.lifted, at: origin)
            painted(restored.union(move.dirty))
        }
        gesture = .move(move)
        setSelection(move.original.offset(dx: dx, dy: dy))
    }

    // MARK: Undo and redo

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        abandonGesture()
        redoStack.append(Snapshot(bitmap: bitmap, selection: selection))
        restore(previous)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        abandonGesture()
        undoStack.append(Snapshot(bitmap: bitmap, selection: selection))
        restore(next)
    }

    private func restore(_ snapshot: Snapshot) {
        let before = bitmap
        bitmap = snapshot.bitmap
        selection = snapshot.selection
        isModified = true
        if let changed = bitmap.differences(from: before) { painted(changed) }
        notify([.selection, .document])
        finished()
    }

    /// Drops a gesture that is under way, as undo must when the user presses Command-Z in the middle of one.
    private func abandonGesture() {
        sprayTask?.cancel()
        sprayTask = nil
        let wasTyping = caret != nil
        gesture = nil
        commitPending()
        if wasTyping { notify(.caret) }
    }

    // MARK: Documents

    /// Replaces the image with a white one.
    func newDocument(width: Int, height: Int, name: String = "untitled") {
        replace(with: Bitmap(width: width, height: height), name: name, url: nil, modified: false)
    }

    /// Replaces the image with the one in a file.
    func load(from url: URL) throws {
        let image = try ImageFile.decode(Data(contentsOf: url))
        replace(with: image, name: url.lastPathComponent, url: url, modified: false)
    }

    /// Writes the image to a file, which becomes the document's.
    func save(to url: URL) throws {
        try ImageFile.encode(bitmap).write(to: url, options: .atomic)
        fileURL = url
        name = url.lastPathComponent
        isModified = false
        notify(.document)
    }

    private func replace(with image: Bitmap, name: String, url: URL?, modified: Bool) {
        abandonGesture()
        bitmap = image
        self.name = name
        fileURL = url
        isModified = modified
        undoStack.removeAll()
        redoStack.removeAll()
        selection = nil
        painted(bitmap.bounds)
        notify(.all)
        finished()
    }
}
