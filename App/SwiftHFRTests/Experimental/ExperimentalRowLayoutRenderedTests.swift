import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1128 (operator feedback of 2026-11-29): on Réglages › Expérimental the description of « MP multiples → dark topic » ran under
/// its switch. Every option row, with its description shown, keeps that description clear of the switch. Measured on the pixels
/// of the hosted page (a SwiftUI `Text` has no view to read a frame from): the page is drawn in red, so the title and the description
/// (red, lighter) are the only red-dominant ink; the switch is gray and white. Red ink inside the switch's frame is the description
/// intruding on it.
@MainActor
@Suite(.serialized)
struct ExperimentalRowLayoutRenderedTests {
    /// What the pixels of a row show.
    struct Measure {
        /// The switch's frame in the window, in points.
        let switchFrame: CGRect
        /// Red-dominant pixels inside the switch's frame.
        let inkInsideSwitch: Int
        /// Red-dominant pixels of the row's cell under the switch's frame (the description, once it clears the switch).
        let inkBelowSwitch: Int
    }

    private static func firstSwitch(in view: UIView) -> UISwitch? {
        if let found = view as? UISwitch { return found }
        for sub in view.subviews {
            if let found = firstSwitch(in: sub) { return found }
        }
        return nil
    }

    /// Hosts the real page for `feature` in a window `width` wide, draws it in red at `size` and reads the red ink around the
    /// switch; `explained` starts the row with its description shown or hidden.
    private func measure(
        _ feature: ExperimentalFeature, size: DynamicTypeSize, width: CGFloat, dark: Bool, explained: Bool = true
    ) async throws -> Measure {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.frame = CGRect(x: 0, y: 0, width: width, height: 900)
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        let groups = [ExperimentalPageLayout.Group(theme: feature.theme, features: [feature])]
        let form = NavigationStack { ExperimentalPageView(groups: groups, settings: settings, showsExplanations: explained) }
            .foregroundStyle(.red)
            .environment(\.dynamicTypeSize, size)
        window.rootViewController = UIHostingController(rootView: form)
        window.isHidden = false
        defer { window.isHidden = true }
        try? await Task.sleep(for: .milliseconds(400))
        window.layoutIfNeeded()
        let found = try #require(Self.firstSwitch(in: window), "no switch in the row")
        let switchFrame = found.convert(found.bounds, to: window)
        var cell: UIView? = found
        while let current = cell, !(current is UICollectionViewCell) { cell = current.superview }
        let cellFrame = try #require(cell, "the switch is in no list cell").convert(try #require(cell).bounds, to: window)
        let scale: CGFloat = 3
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try Self.ink(in: try #require(image.cgImage), switchFrame: switchFrame, cellFrame: cellFrame, scale: scale)
    }

    private static func ink(in image: CGImage, switchFrame: CGRect, cellFrame: CGRect, scale: CGFloat) throws -> Measure {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn, "no bitmap context")
        func isRed(_ x: Int, _ y: Int) -> Bool {
            let offset = (y * width + x) * 4
            let red = Int(pixels[offset]), green = Int(pixels[offset + 1]), blue = Int(pixels[offset + 2])
            return red - green > 40 && red - blue > 40
        }
        let minX = max(0, Int(switchFrame.minX * scale)), maxX = min(width, Int(switchFrame.maxX * scale))
        let minY = max(0, Int(switchFrame.minY * scale)), maxY = min(height, Int(switchFrame.maxY * scale))
        var inside = 0
        for y in minY..<maxY { for x in minX..<maxX where isRed(x, y) { inside += 1 } }
        var below = 0
        for y in maxY..<min(height, Int(cellFrame.maxY * scale)) { for x in 0..<width where isRed(x, y) { below += 1 } }
        return Measure(switchFrame: switchFrame, inkInsideSwitch: inside, inkBelowSwitch: below)
    }

    /// Dynamic Type from the smallest size, where the title line is shorter than the switch, to an accessibility size.
    private static let sizes: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xxxLarge, .accessibility3]
    /// An iPhone 18 Pro, and the width of the operator's device screenshot of 2026-11-29 (about 703 pt).
    private static let widths: [CGFloat] = [402, 700]

    @Test(arguments: ExperimentalFeature.allCases)
    func theDescriptionNeverRunsUnderTheSwitch(feature: ExperimentalFeature) async throws {
        for size in Self.sizes {
            for width in Self.widths {
                for dark in [false, true] {
                    let label = "\(feature) \(size) \(Int(width)) pt \(dark ? "dark" : "light")"
                    let shown = try await measure(feature, size: size, width: width, dark: dark)
                    let hidden = try await measure(feature, size: size, width: width, dark: dark, explained: false)
                    print("MEASURE \(label): switch \(shown.switchFrame) inside \(shown.inkInsideSwitch) below \(shown.inkBelowSwitch)"
                        + " hiddenBelow \(hidden.inkBelowSwitch)")
                    // More ink than the same row with its description hidden: the title alone (it can wrap below the switch) is not it.
                    let shownInk = shown.inkBelowSwitch + shown.inkInsideSwitch
                    let hiddenInk = hidden.inkBelowSwitch + hidden.inkInsideSwitch
                    #expect(shownInk > hiddenInk + 1000, "\(label): the description is not shown")
                    #expect(shown.inkInsideSwitch == 0, "\(label): \(shown.inkInsideSwitch) px of description inside the switch")
                }
            }
        }
    }
}
