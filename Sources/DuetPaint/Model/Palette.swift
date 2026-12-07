/// The colours the user chooses from: twelve hues in four tones, and a ramp of sixteen greys.
enum Palette {
    static let colors: [RGB] = {
        var colors = [RGB]()
        // Each row is a tone: (saturation, value).
        let tones: [(saturation: Double, value: Double)] = [(1, 1), (0.5, 1), (1, 0.65), (1, 0.35)]
        for (row, (saturation, value)) in tones.enumerated() {
            for hue in 0 ..< 12 {
                colors.append(rgb(hue: Double(hue) * 30, saturation: saturation, value: value))
            }
            // Four greys per row, so that the whole ramp reads from white to black, left to right and top to bottom.
            for step in 0 ..< 4 {
                let index = row * 4 + step
                let grey = UInt8((255.0 * (1 - Double(index) / 15)).rounded())
                colors.append(RGB(r: grey, g: grey, b: grey))
            }
        }
        return colors
    }()

    /// Converts a colour from hue (in degrees), saturation and value.
    static func rgb(hue: Double, saturation: Double, value: Double) -> RGB {
        let c = value * saturation
        let x = c * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = value - c
        let (r, g, b): (Double, Double, Double) = switch Int(hue / 60) % 6 {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        func byte(_ v: Double) -> UInt8 { UInt8(((v + m) * 255).rounded()) }
        return RGB(r: byte(r), g: byte(g), b: byte(b))
    }
}
