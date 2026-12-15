import SwiftDuet

/// What DuetPaint keeps between launches in the user's settings: the tool, the two colours and where each window was.
///
/// The application configures ``Desktop/userSettings`` when it starts, with ``duetPaint()``, and the
/// ``AppDelegate`` reads and writes them through these methods. Each value has a key of its own:
///
/// | Key | Value |
/// |---|---|
/// | `tool` | The tool's name, such as `"brush"`. |
/// | `primaryColor`, `secondaryColor` | The colour as `#rrggbb`. |
/// | `documentWindow.x`, `documentWindow.y`, … | Where the window's top-left corner was, a `Double` each. |
///
/// A value that isn't there, or isn't valid, leaves what it would have changed as it was.
extension UserSettings {
    /// The user's settings of DuetPaint, where each platform keeps them: in the application's domain of the user
    /// defaults on macOS, in `HKEY_CURRENT_USER\Software\SwiftDuet\DuetPaint` on Windows, and in
    /// `~/.config/duetpaint/settings.json` on Linux.
    static func duetPaint() -> UserSettings {
        UserSettings(
            macOS: MacOSUserSettingsConfiguration(),
            windows: WindowsUserSettingsConfiguration(company: "SwiftDuet", application: "DuetPaint"),
            linux: LinuxUserSettingsConfiguration(directory: "duetpaint")
        )
    }

    // MARK: Tool and colours

    /// Changes the tool and the colours to those saved.
    func restore(_ settings: PaintSettings) {
        if let tool = self["tool"]?.string.flatMap(Tool.init(rawValue:)) {
            settings.selectTool(tool)
        }
        if let primary = self["primaryColor"]?.string.flatMap(RGB.init(hex:)) {
            settings.selectPrimary(primary)
        }
        if let secondary = self["secondaryColor"]?.string.flatMap(RGB.init(hex:)) {
            settings.selectSecondary(secondary)
        }
    }

    /// Saves the tool or the colours, if they changed.
    func save(_ settings: PaintSettings, changes: PaintSettings.Changes) {
        if changes.contains(.tool) {
            self["tool"] = .string(settings.tool.rawValue)
        }
        if changes.contains(.colors) {
            self["primaryColor"] = .string(settings.primary.hex)
            self["secondaryColor"] = .string(settings.secondary.hex)
        }
    }

    // MARK: Windows

    /// Where a window goes: where it was when it last moved, or `fallback` if it never did.
    ///
    /// - Parameters:
    ///   - window: The name that tells the window apart from the others, such as `"tools"`.
    ///   - fallback: Where the window goes the first time.
    func position(ofWindow window: String, or fallback: WindowPosition) -> WindowPosition {
        // On Windows a `Double` comes back as its text, which `double` reads too.
        guard let x = self["\(window)Window.x"]?.double, let y = self["\(window)Window.y"]?.double else {
            return fallback
        }
        return .point(Point(x: x, y: y))
    }

    /// Saves where a window is, for the next launch.
    ///
    /// - Parameters:
    ///   - position: The window's top-left corner.
    ///   - window: The name that tells the window apart from the others, such as `"tools"`.
    func savePosition(_ position: Point, ofWindow window: String) {
        self["\(window)Window.x"] = .double(position.x)
        self["\(window)Window.y"] = .double(position.y)
    }
}
