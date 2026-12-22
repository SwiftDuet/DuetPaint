import Foundation
import SDBundlerMailbox
import SwiftDuet

/// Creates the windows of the documents and of the tools, and gives the application its menus.
///
/// Each document has a window and a ``PaintModel`` of its own. The tool, colours and stroke windows are single, and
/// change the ``PaintSettings`` that all documents use.
///
/// Each document's window has the menus, whose actions are for that document, and the application has them for the
/// moments when no document is the main window: they act on the document that last had the keyboard.
///
/// Closing the last document ends the application on Windows, and the tool windows close with it. On macOS it stays,
/// as the system's applications do, with the tool windows and a menu bar that can only open a document.
///
/// The tool, the colours and where the windows were are kept in the user's settings, for the next launch.
@MainActor
final class AppDelegate: DesktopDelegate, PaintModelObserver, PaintSettingsObserver, DocumentWindowDelegate {
    let settings = PaintSettings()
    /// Where the tool, the colours and the windows' positions are kept between launches.
    let userSettings: UserSettings
    private(set) var documents: [DocumentWindow] = []
    /// The document that last had the keyboard, which the application's menus act on.
    private(set) var activeDocument: DocumentWindow?
    private var untitledCount = 2
    /// Whether the documents' windows can be attached: the files of the launch are opened before it finishes.
    private var hasLaunched = false
    /// What a tool window gives and a document window spends to become active when the mouse enters it.
    let hoverTicket = HoverTicket()

    /// The size of an image that the Dock makes, with no document to ask the user for one.
    private static let defaultImageSize = ImageSize(width: 640, height: 480)

    /// - Parameter userSettings: Where the tool, the colours and the windows' positions are kept between launches;
    ///   the application's, which must be configured first, by default.
    init(userSettings: UserSettings = Desktop.shared.userSettings) {
        #if os(macOS)
            Desktop.shared.terminatesAfterLastWindowClosed = false
        #endif
        self.userSettings = userSettings
        userSettings.restore(settings)
        let first = DocumentWindow(
            model: PaintModel(settings: settings),
            position: userSettings.position(ofWindow: "document", or: .top)
        )
        first.delegate = self
        first.model.addObserver(self)
        activeDocument = first
        documents = [first]
        settings.addObserver(self)
    }

    func menuBar(for document: DocumentWindow) -> MenuBar {
        menuBar(acting: document)
    }

    /// The menus: Undo and Redo, the selection, the tool and the width of the stroke, which only the tools that draw
    /// lines have. They act on `document`, and without one only New and Open do anything.
    private func menuBar(acting document: DocumentWindow?) -> MenuBar {
        let model = document?.model
        return MenuBar {
            Menu.application
            Menu(Desktop.shared.standardTexts.fileMenu) {
                MenuItem("&New…", shortcut: "n") {
                    if let document { document.startNewDocument() } else { self.newDocumentAskingSize() }
                }
                MenuItem("&Open…", shortcut: "o") {
                    if let document { document.open() } else { self.openFromApplication() }
                }
                MenuItem.separator
                MenuItem("&Save", shortcut: "s") { document?.save() }
                    .enabled(document != nil)
                MenuItem("Save &As…", shortcut: KeyboardShortcut("s", modifiers: [.command, .shift])) {
                    document?.saveAs()
                }
                .enabled(document != nil)
                MenuItem.separator
                MenuItem("&Print…", shortcut: "p") { document?.printImage() }
                    .enabled(document != nil)
                MenuItem.separator
                MenuItem.close
                #if os(Windows)
                    MenuItem.separator
                    MenuItem.quit
                #endif
            }
            Menu(Desktop.shared.standardTexts.editMenu) {
                MenuItem(Desktop.shared.standardTexts.undo, shortcut: "z") { model?.undo() }
                    .enabled(model?.canUndo ?? false)
                MenuItem(Desktop.shared.standardTexts.redo, shortcut: Self.redoShortcut) { model?.redo() }
                    .enabled(model?.canRedo ?? false)
                MenuItem.separator
                // Delete and Backspace stay the page's, which needs them for the text tool.
                MenuItem("C&lear Selection") { model?.clearSelection() }
                    .enabled(model?.selection != nil)
            }
            Menu("&Tools") {
                for group in Tool.groups {
                    for tool in group {
                        MenuItem(tool.title) { self.settings.selectTool(tool) }
                            .checked(self.settings.tool == tool)
                    }
                    MenuItem.separator
                }
                Menu("&Stroke") {
                    for width in PaintSettings.strokeWidths {
                        MenuItem("\(width) px") { self.settings.selectStrokeWidth(width) }
                            .checked(self.settings.strokeWidth == width)
                    }
                }
                .enabled(self.settings.tool.usesStrokeWidth)
            }
            Menu.window
        }
    }

    var menuBar: MenuBar? {
        menuBar(acting: activeDocument)
    }

    /// Redo's shortcut, as each platform has it.
    private static var redoShortcut: KeyboardShortcut {
        #if os(Windows)
            "y"
        #else
            KeyboardShortcut("z", modifiers: [.command, .shift])
        #endif
    }

    // MARK: Documents

    /// The name of a new image: "untitled" for the first, then "untitled 2" and so on, so that windows can be told apart.
    private func nextUntitledName() -> String {
        defer { untitledCount += 1 }
        return "untitled \(untitledCount)"
    }

    /// Opens a window for a document, cascaded from the others; before the launch finishes, it's opened then.
    private func show(_ model: PaintModel) {
        let document = DocumentWindow(model: model, position: documents.isEmpty ? .top : .cascade)
        document.delegate = self
        document.model.addObserver(self)
        documents.append(document)
        activeDocument = document
        guard hasLaunched else { return }
        Desktop.shared.attach(document)
        Desktop.shared.updateMenuBar()
    }

    /// On Windows and Linux, an image opened while DuetPaint runs opens in the instance that runs, as on macOS.
    let isSingleInstance = true

    /// Opens the images that the system asks for, such as those double-clicked. One that's already open comes to the
    /// front, and a new image that nothing has changed is replaced, as with Open.
    func open(urls: [URL]) {
        for url in urls where url.isFileURL {
            if let document = documents.first(where: { $0.model.fileURL == url }) {
                if document.isAttached { document.activate() }
                continue
            }
            do {
                if let document = activeDocument, document.model.isPristine {
                    try document.model.load(from: url)
                    if document.isAttached { document.activate() }
                } else {
                    let model = PaintModel(settings: settings)
                    try model.load(from: url)
                    show(model)
                }
            } catch {
                if activeDocument == nil { newDocument(Self.defaultImageSize) }
                activeDocument?.showFailure(error, toOpen: url)
            }
        }
    }

    private func newDocument(_ size: ImageSize) {
        show(PaintModel(width: size.width, height: size.height, name: nextUntitledName(), settings: settings))
    }

    /// New, when no document's window is there to ask for the size: opens one, and asks in it.
    private func newDocumentAskingSize() {
        show(PaintModel(name: nextUntitledName(), settings: settings))
        activeDocument?.chooseSizeOfNewImage()
    }

    /// Open, when no document's window is there to show the dialog.
    private func openFromApplication() {
        Task {
            let dialog = FileDialog.openFile
                .title("Choose an image to open")
                .types([FileType("DuetPaint Image", extensions: [ImageFile.fileExtension])])
            guard let url = await Desktop.shared.present(dialog) else { return }
            let model = PaintModel(settings: settings)
            if (try? model.load(from: url)) != nil { show(model) }
        }
    }

    func documentWindow(_ document: DocumentWindow, wantsNewDocumentOfSize size: ImageSize) {
        newDocument(size)
    }

    /// With no document open, a click on the Dock icon opens a new one.
    func shouldReopen(hasVisibleWindows: Bool) -> Bool {
        guard documents.isEmpty else { return true }
        newDocument(Self.defaultImageSize)
        return false
    }

    func documentWindow(_ document: DocumentWindow, wantsToShow model: PaintModel) {
        show(model)
    }

    /// The next launch opens its first document where this one was.
    func documentWindow(_ document: DocumentWindow, didMoveTo position: Point) {
        userSettings.savePosition(position, ofWindow: "document")
    }

    func documentWindowShouldActivateOnHover(_ document: DocumentWindow) -> Bool {
        hoverTicket.spend()
    }

    func documentWindowDidGainFocus(_ document: DocumentWindow) {
        guard document !== activeDocument else { return }
        activeDocument = document
        Desktop.shared.updateMenuBar()
    }

    /// The application's menus act on the document that had the keyboard before, or on none.
    func documentWindowDidClose(_ document: DocumentWindow) {
        documents.removeAll { $0 === document }
        if activeDocument === document { activeDocument = documents.last }
        Desktop.shared.updateMenuBar()
    }

    // MARK: Menus

    /// Reads the application's menus again when what they show changes.
    func paintModel(_ model: PaintModel, didChange changes: PaintModel.Changes) {
        if model === activeDocument?.model, !changes.isDisjoint(with: [.document, .selection]) {
            Desktop.shared.updateMenuBar()
        }
    }

    /// Reads the application's menus again when the tool or the stroke change, and saves the tool and the colours.
    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes) {
        if !changes.isDisjoint(with: [.tool, .strokeWidth]) { Desktop.shared.updateMenuBar() }
        userSettings.save(settings, changes: changes)
    }

    /// The tool windows' pages share one web process, where the platform can: they're light, and stay for as long as
    /// the application. Each document keeps a process of its own, so that its work never holds up the tools.
    let toolWindows = Desktop.shared.makeWebProcessGroup()

    func didFinishLaunching() {
        // The first document goes first: the tool windows are placed beside it.
        hasLaunched = true
        guard let first = documents.first else { return }
        for document in documents {
            Desktop.shared.attach(document)
        }
        let tools: [Window] = [
            ToolsWindow(settings: settings, userSettings: userSettings, hoverTicket: hoverTicket, beside: first),
            ColorsWindow(settings: settings, userSettings: userSettings, hoverTicket: hoverTicket, beside: first),
            StrokeWindow(settings: settings, userSettings: userSettings, hoverTicket: hoverTicket, beside: first),
        ]
        for tool in tools {
            Desktop.shared.attach(tool, in: toolWindows)
        }
    }
}

@main
struct DuetPaint {
    @MainActor
    static func main() {
        // First, so that the delegate finds the settings of the last launch.
        Desktop.shared.userSettings = .duetPaint()
        Desktop.shared.applicationID = AppIdentity.appID
        Desktop.shared.documentTypes = AppIdentity.documentTypes.map(DocumentType.init)
        Desktop.shared.delegate = AppDelegate()
        Desktop.shared.run()
    }
}
