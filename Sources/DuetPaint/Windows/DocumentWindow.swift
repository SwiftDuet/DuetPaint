import Foundation
import SwiftDuet

/// What the page needs to know about the document.
struct DocumentInfo: Codable, Equatable {
    var name: String
    var width: Int
    var height: Int
    var isModified: Bool
}

/// The size of a new image, which the user chooses in the page.
struct ImageSize: Codable, Equatable {
    var width: Int
    var height: Int
}

/// A rectangle of pixels, and the size of the whole image the page must have.
struct SelectionInfo: Codable, Equatable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
}

/// A piece of the image, sent to the page after it changes.
///
/// The page keeps a copy of the image to show it, and puts each frame over it. The first frame, and the one after a
/// change of size, covers the whole image.
struct Frame: Codable {
    /// The size of the whole image.
    var imageWidth: Int
    var imageHeight: Int
    /// The rectangle this frame covers.
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    /// The rectangle's pixels as RGBA bytes, row by row. JSON carries them as base64.
    var pixels: Data

    static let empty = Frame(imageWidth: 0, imageHeight: 0, x: 0, y: 0, width: 0, height: 0, pixels: Data())
}

/// What a document window asks of the application, which owns all of them.
@MainActor
protocol DocumentWindowDelegate: AnyObject {
    /// The menus of a document's window.
    func menuBar(for document: DocumentWindow) -> MenuBar
    /// The user chose New: the application opens a new document, in a window of its own.
    func documentWindow(_ document: DocumentWindow, wantsNewDocumentOfSize size: ImageSize)
    /// The user opened a file that doesn't replace the document: the application shows it in a window of its own.
    func documentWindow(_ document: DocumentWindow, wantsToShow model: PaintModel)
    /// The user moved the document's window.
    func documentWindow(_ document: DocumentWindow, didMoveTo position: Point)
    /// The mouse entered the document's window. Returns whether that makes it the active one.
    func documentWindowShouldActivateOnHover(_ document: DocumentWindow) -> Bool
    /// The document's window became the one that has the keyboard.
    func documentWindowDidGainFocus(_ document: DocumentWindow)
    /// The document's window closed.
    func documentWindowDidClose(_ document: DocumentWindow)
}

/// Controller of a window that shows an image.
///
/// The page only shows the image and forwards the mouse: every pixel is painted here, by the model. Each document has
/// a window of its own, and the windows of the tools, of the colours and of the stroke are the application's, shared
/// by all of them. Closing a document offers to save it, and closing the last one ends the application.
@Exposed("/FrontendSource/src/bridge/DocumentWindow.ts")
final class DocumentWindow: Window, PaintModelObserver, PaintSettingsObserver {
    /// The tool, which decides the cursor.
    @Tell var tool: Tool = .brush
    /// The width of the stroke, which decides the size of the cursor.
    @Tell var strokeWidth = 2
    /// The width in pixels of what the tool touches, for a cursor of that size; 0 if it has none.
    @Tell var footprint = 0
    @Tell var document = DocumentInfo(name: "", width: 0, height: 0, isModified: false)
    /// The selection, if there is one. A lasso's outline is in ``selectionOutline``.
    @Tell var selection: SelectionInfo? = nil
    /// The outline of a lasso selection as x, y, x, y… relative to the selection's corner; empty for a rectangle.
    @Tell var selectionOutline: [Int] = []
    /// The cell of the next character, while text is being typed. A rectangle of pixels, like the selection.
    @Tell var caret: SelectionInfo? = nil
    /// The latest piece of the image. It is sent each time, even if it looks the same as the one before.
    @Tell(emit: .always) var frame: Frame = .empty
    /// A message for the user, such as the reason a file could not be opened. Sent each time.
    @Tell(emit: .always) var notice = ""

    let model: PaintModel
    weak var delegate: (any DocumentWindowDelegate)?
    private var pendingArea: IntRect?
    private var flushTask: Task<Void, Never>?

    /// The page that shows the picture.
    override var page: any Page {
        LocalPage(index: Bundle.module.url(forResource: "document", withExtension: "html", subdirectory: "Frontend")!)
    }

    init(model: PaintModel, position: WindowPosition = .top) {
        self.model = model
        super.init(title: model.name,
                   size: Size(width: 820, height: 640),
                   position: position,
                   configuration: .normal.minimumSize(Size(width: 560, height: 400))
                       .icon(png: Bundle.module.url(forResource: "Icon", withExtension: "png")!))
        model.addObserver(self)
        model.settings.addObserver(self)
        paintModel(model, didChange: .all)
        paintSettings(model.settings, didChange: .all)
        sendFrame(of: model.bitmap.bounds)
    }

    /// The menus, which act on this document.
    override var menuBar: MenuBar? {
        delegate?.menuBar(for: self)
    }

    // MARK: Questions to the page

    /// Asks the user whether to throw away the changes to do something else. Only the page can show the question.
    @Ask(timeout: nil) func confirmDiscard(to action: String) async throws(AskError) -> Bool

    /// Asks the user for the size of a new image, or `nil` if they cancel. Only the page can show the question.
    @Ask(timeout: nil) func askImageSize() async throws(AskError) -> ImageSize?

    // MARK: Mouse and keys

    /// The button went down at a pixel of the image.
    ///
    /// - Parameter secondary: Whether it is the right button, which paints with the two colours swapped.
    @Invocable(arguments: .object) func pointerDown(
        x: Int, y: Int, shift: Bool, alt: Bool, clickCount: Int, secondary: Bool
    ) {
        model.press(at: IntPoint(x: x, y: y), modifiers: Modifiers(shift: shift, alt: alt), clickCount: clickCount,
                    secondaryButton: secondary)
    }

    /// The pointer moved with the button down.
    @Invocable(arguments: .object) func pointerMove(x: Int, y: Int, shift: Bool, alt: Bool) {
        model.drag(to: IntPoint(x: x, y: y), modifiers: Modifiers(shift: shift, alt: alt))
    }

    /// The pointer moved with no button down.
    @Invocable(arguments: .object) func pointerHover(x: Int, y: Int, shift: Bool, alt: Bool) {
        model.hover(to: IntPoint(x: x, y: y), modifiers: Modifiers(shift: shift, alt: alt))
    }

    /// The button went up.
    @Invocable(arguments: .object) func pointerUp(x: Int, y: Int, shift: Bool, alt: Bool) {
        model.release(at: IntPoint(x: x, y: y), modifiers: Modifiers(shift: shift, alt: alt))
    }

    /// Types characters at the caret, when the text tool has one.
    @Invocable func typeText(_ text: String) {
        model.typeText(text)
    }

    /// Backspace, when the text tool has a caret.
    @Invocable func deleteBackward() {
        model.deleteBackward()
    }

    /// Escape: ends the text, or gives up the polygon being drawn, or removes the selection.
    @Invocable func cancel() {
        model.cancel()
    }

    /// Delete: paints the selection with the secondary colour.
    @Invocable func clearSelection() {
        model.clearSelection()
    }

    /// Sends the whole image. The page asks for it when it starts, because it may have missed earlier frames.
    @Invocable func requestFrame() {
        sendFrame(of: model.bitmap.bounds)
    }

    // MARK: Files

    /// The File menu's New: asks for the size and opens a new image in a window of its own.
    func startNewDocument() {
        Task {
            guard let size = try? await askImageSize() else { return }
            let sides = 1 ... Bitmap.maximumSide
            guard sides.contains(size.width), sides.contains(size.height) else { return }
            delegate?.documentWindow(self, wantsNewDocumentOfSize: size)
        }
    }

    /// Asks for the size of the image of a window that was opened for it, and closes the window if the user cancels.
    ///
    /// It is for a document that was opened with no other window to ask in. The page may not have its handler yet, so
    /// the question is repeated for a moment.
    func chooseSizeOfNewImage() {
        Task {
            var size: ImageSize?
            for _ in 0 ..< 40 {
                do {
                    size = try await askImageSize()
                    break
                } catch {
                    guard case .noAnswer? = error as? AskError else { break }
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
            let sides = 1 ... Bitmap.maximumSide
            guard let size, sides.contains(size.width), sides.contains(size.height) else {
                close()
                return
            }
            model.newDocument(width: size.width, height: size.height, name: model.name)
        }
    }

    /// The File menu's Open: opens an image from a file in a window of its own. A new image that nothing has changed
    /// is replaced instead, so that opening a file at launch doesn't leave a blank one behind.
    func open() {
        Task {
            let dialog = FileDialog.openFile
                .title("Choose an image to open")
                .types([FileType("DuetPaint Image", extensions: [ImageFile.fileExtension])])
            guard let url = await present(dialog) else { return }
            do {
                if model.isPristine {
                    try model.load(from: url)
                } else {
                    let opened = PaintModel(settings: model.settings)
                    try opened.load(from: url)
                    delegate?.documentWindow(self, wantsToShow: opened)
                }
            } catch {
                showFailure(error, toOpen: url)
            }
        }
    }

    /// Tells the user why a file couldn't be opened.
    func showFailure(_ error: any Error, toOpen url: URL) {
        notice = "Could not open \(url.lastPathComponent): \(Self.describe(error))"
    }

    /// The File menu's Save: saves the image in its file, or asks for one if it has none.
    func save() {
        Task { _ = await saveDocument(askingForName: model.fileURL == nil) }
    }

    /// The File menu's Save As: saves the image in a file that the user chooses.
    func saveAs() {
        Task { _ = await saveDocument(askingForName: true) }
    }

    /// Saves the image, asking for a name first if told to. Returns whether it was saved.
    private func saveDocument(askingForName: Bool) async -> Bool {
        var url = model.fileURL
        if askingForName || url == nil {
            let suggestion = model.fileURL?.deletingPathExtension().lastPathComponent ?? "untitled"
            let dialog = FileDialog.saveFile(name: suggestion)
                .title("Save the image")
                .types([FileType("DuetPaint Image", extensions: [ImageFile.fileExtension])])
            url = await present(dialog)
        }
        guard let url else { return false }
        do {
            try model.save(to: url)
            return true
        } catch {
            notice = "Could not save \(url.lastPathComponent): \(Self.describe(error))"
            return false
        }
    }

    /// The File menu's Print: prints the image, as a PDF document with one page that it fills.
    func printImage() {
        let bitmap = model.bitmap
        let name = model.name
        let dialog = PrintDialog.print(.pdf(ImagePDF.document(of: bitmap)))
            .jobName(name)
            .orientation(ImagePDF.isLandscape(bitmap) ? .landscape : .portrait)
        Task {
            if await present(dialog) == .failed {
                notice = "Could not print \(name)."
            }
        }
    }

    /// Whether the document may be closed: it has no unsaved changes, or the user chose to lose them.
    private func canDiscardChanges(to action: String) async -> Bool {
        guard model.isModified else { return true }
        return (try? await confirmDiscard(to: action)) ?? false
    }

    private static func describe(_ error: any Error) -> String {
        switch error as? ImageFile.Failure {
        case .wrongLength: "the file is not a DuetPaint image."
        case .unsupportedSize: "the image is larger than \(Bitmap.maximumSide) pixels."
        case nil: error.localizedDescription
        }
    }

    /// Coming from a tool window, the mouse makes this window the active one, so that the user can paint without
    /// clicking it first, and the keyboard shortcuts reach it. Going from document to document doesn't.
    override func mouseDidEnter() {
        if delegate?.documentWindowShouldActivateOnHover(self) == true { activate() }
    }

    override func didGainFocus() {
        delegate?.documentWindowDidGainFocus(self)
    }

    override func didMove(to position: Point) {
        delegate?.documentWindow(self, didMoveTo: position)
    }

    override func shouldClose() async -> Bool {
        await canDiscardChanges(to: "close")
    }

    override func didClose() {
        delegate?.documentWindowDidClose(self)
    }

    // MARK: The model's changes

    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes) {
        if changes.contains(.tool) { tool = settings.tool }
        if changes.contains(.strokeWidth) { strokeWidth = settings.strokeWidth }
        if changes.contains(.footprint) { footprint = settings.footprint }
        if !changes.isDisjoint(with: [.tool, .strokeWidth]) { updateMenuBar() }
    }

    func paintModel(_ model: PaintModel, didChange changes: PaintModel.Changes) {
        if !changes.isDisjoint(with: [.document, .selection]) { updateMenuBar() }
        if changes.contains(.document) {
            document = DocumentInfo(
                name: model.name,
                width: model.bitmap.width,
                height: model.bitmap.height,
                isModified: model.isModified
            )
            title = model.isModified ? model.name + " — Edited" : model.name
        }
        if changes.contains(.caret) {
            caret = model.caret.map { SelectionInfo(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        }
        if changes.contains(.selection) {
            if let selected = model.selection {
                let bounds = selected.bounds
                selection = SelectionInfo(x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height)
                selectionOutline = selected.outline.flatMap { [$0.x, $0.y] }
            } else {
                selection = nil
                selectionOutline = []
            }
        }
    }

    /// Collects what changed and sends it at most about 60 times a second, so that dragging a big shape doesn't
    /// send a megabyte for every mouse event.
    func paintModel(_ model: PaintModel, didPaint area: IntRect) {
        pendingArea = pendingArea.union(area)
        guard flushTask == nil else { return }
        flushTask = Task {
            try? await Task.sleep(for: .milliseconds(16))
            flush()
        }
    }

    func paintModelDidFinishGesture(_ model: PaintModel) {
        flush()
    }

    private func flush() {
        flushTask?.cancel()
        flushTask = nil
        guard let area = pendingArea else { return }
        pendingArea = nil
        sendFrame(of: area)
    }

    private func sendFrame(of area: IntRect) {
        let bitmap = model.bitmap
        let area = area.intersection(bitmap.bounds)
        guard !area.isEmpty else { return }
        frame = Frame(
            imageWidth: bitmap.width,
            imageHeight: bitmap.height,
            x: area.x,
            y: area.y,
            width: area.width,
            height: area.height,
            pixels: Data(bitmap.rgba(in: area))
        )
    }
}
