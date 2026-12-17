import Foundation
import SwiftDuet

/// Controller of the window with the tools.
@Exposed("/FrontendSource/src/bridge/ToolsWindow.ts")
final class ToolsWindow: Window, PaintSettingsObserver {
    @Tell var tool: Tool = .brush

    private let settings: PaintSettings
    /// Where the window's position is kept between launches.
    private let userSettings: UserSettings
    private let hoverTicket: HoverTicket

    /// The page with the tools.
    override var page: any Page {
        LocalPage(index: Bundle.module.url(forResource: "tools", withExtension: "html", subdirectory: "Frontend")!)
    }

    /// - Parameters:
    ///   - userSettings: Where the window's position is kept between launches.
    ///   - document: The window to place this one beside, unless it was somewhere else when it last moved.
    init(settings: PaintSettings, userSettings: UserSettings, hoverTicket: HoverTicket, beside document: Window) {
        self.settings = settings
        self.userSettings = userSettings
        self.hoverTicket = hoverTicket
        super.init(title: "Tools",
                   size: Size(width: 92, height: 420),
                   position: userSettings.position(ofWindow: "tools", or: .beside(document, .leftTop)),
                   configuration: .tool.closable(false).resizable(false))
        settings.addObserver(self)
        tool = settings.tool
    }

    override func mouseDidEnter() {
        hoverTicket.gain()
    }

    override func didMove(to position: Point) {
        userSettings.savePosition(position, ofWindow: "tools")
    }

    @Invocable func selectTool(_ tool: Tool) {
        settings.selectTool(tool)
    }

    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes) {
        if changes.contains(.tool) { tool = settings.tool }
    }
}

/// Controller of the window with the colours.
@Exposed("/FrontendSource/src/bridge/ColorsWindow.ts")
final class ColorsWindow: Window, PaintSettingsObserver {
    /// The colours to choose from, as `#rrggbb`.
    @Tell var palette: [String] = Palette.colors.map(\.hex)
    /// The primary colour, of the left button: what paints, the border of a shape without a fill, and the fill of one
    /// with.
    @Tell var primary: String = RGB.black.hex
    /// The secondary colour, of the right button: the border of a filled shape, what the eraser leaves, and what a
    /// selection treats as transparent when it is copied or moved.
    @Tell var secondary: String = RGB.white.hex

    private let settings: PaintSettings
    /// Where the window's position is kept between launches.
    private let userSettings: UserSettings
    private let hoverTicket: HoverTicket

    /// The page with the colours.
    override var page: any Page {
        LocalPage(index: Bundle.module.url(forResource: "colors", withExtension: "html", subdirectory: "Frontend")!)
    }

    /// - Parameters:
    ///   - userSettings: Where the window's position is kept between launches.
    ///   - document: The window to place this one beside, unless it was somewhere else when it last moved.
    init(settings: PaintSettings, userSettings: UserSettings, hoverTicket: HoverTicket, beside document: Window) {
        self.settings = settings
        self.userSettings = userSettings
        self.hoverTicket = hoverTicket
        super.init(title: "Colors",
                   size: Size(width: 408, height: 112),
                   position: userSettings.position(ofWindow: "colors", or: .beside(document, .belowCenter)),
                   configuration: .tool.closable(false).resizable(false))
        settings.addObserver(self)
        paintSettings(settings, didChange: .colors)
    }

    override func mouseDidEnter() {
        hoverTicket.gain()
    }

    override func didMove(to position: Point) {
        userSettings.savePosition(position, ofWindow: "colors")
    }

    @Invocable func selectPrimary(_ hex: String) {
        if let color = RGB(hex: hex) { settings.selectPrimary(color) }
    }

    @Invocable func selectSecondary(_ hex: String) {
        if let color = RGB(hex: hex) { settings.selectSecondary(color) }
    }

    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes) {
        if changes.contains(.colors) {
            primary = settings.primary.hex
            secondary = settings.secondary.hex
        }
    }
}

/// Controller of the window with the stroke widths.
@Exposed("/FrontendSource/src/bridge/StrokeWindow.ts")
final class StrokeWindow: Window, PaintSettingsObserver {
    /// The widths to choose from, in pixels.
    @Tell var widths: [Int] = PaintSettings.strokeWidths
    @Tell var width = 2

    private let settings: PaintSettings
    /// Where the window's position is kept between launches.
    private let userSettings: UserSettings
    private let hoverTicket: HoverTicket

    /// The page with the stroke's width.
    override var page: any Page {
        LocalPage(index: Bundle.module.url(forResource: "stroke", withExtension: "html", subdirectory: "Frontend")!)
    }

    /// - Parameters:
    ///   - userSettings: Where the window's position is kept between launches.
    ///   - document: The window to place this one beside, unless it was somewhere else when it last moved.
    init(settings: PaintSettings, userSettings: UserSettings, hoverTicket: HoverTicket, beside document: Window) {
        self.settings = settings
        self.userSettings = userSettings
        self.hoverTicket = hoverTicket
        super.init(title: "Stroke",
                   size: Size(width: 124, height: 180),
                   position: userSettings.position(ofWindow: "stroke", or: .beside(document, .leftBottom)),
                   configuration: .tool.closable(false).resizable(false).frameless(true).transparent(true))
        settings.addObserver(self)
        width = settings.strokeWidth
    }

    override func mouseDidEnter() {
        hoverTicket.gain()
    }

    override func didMove(to position: Point) {
        userSettings.savePosition(position, ofWindow: "stroke")
    }

    @Invocable func selectWidth(_ width: Int) {
        settings.selectStrokeWidth(width)
    }

    func paintSettings(_ settings: PaintSettings, didChange changes: PaintSettings.Changes) {
        if changes.contains(.strokeWidth) { width = settings.strokeWidth }
    }
}
