import HFRModels

extension ThemeRGB {
    /// The pixels of a four-bytes-per-pixel RGBA buffer, in order. A plain loop with typed steps: Xcode 26 cannot type-check the
    /// `stride(…).map { ThemeRGB(red: Int(data[$0]), green: Int(data[$0 + 1]), …) }` closure in reasonable time (#1740).
    static func pixels(ofRGBA data: [UInt8]) -> [ThemeRGB] {
        var pixels: [ThemeRGB] = []
        pixels.reserveCapacity(data.count / 4)
        var offset = 0
        while offset < data.count {
            let red = Int(data[offset])
            let green = Int(data[offset + 1])
            let blue = Int(data[offset + 2])
            pixels.append(ThemeRGB(red: red, green: green, blue: blue))
            offset += 4
        }
        return pixels
    }
}
