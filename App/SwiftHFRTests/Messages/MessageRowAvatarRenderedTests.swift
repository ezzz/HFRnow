import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The avatar of an MP row is drawn, not a bare disc (#1465): legacy's group picture and grey silhouette (#2054) are in the asset catalog
/// for light and dark, and stand out from their ground. Invented pseudos only; with `AVATAR_SHOT_DIR` set it also writes each render as
/// a PNG.
@MainActor
@Suite(.serialized)
struct MessageRowAvatarRenderedTests {
    private struct Host: View {
        let model: ThemeSettingsModel
        let pseudo: String?
        let isGroup: Bool
        let dark: Bool
        var body: some View {
            ZStack {
                Color(uiColor: .systemBackground)
                MessageAvatarView(pseudo: pseudo, isGroup: isGroup).frame(width: 48, height: 48)
            }
            .frame(width: 120, height: 120)
            .ignoresSafeArea()
            .appTheme(model)
            .preferredColorScheme(dark ? .dark : .light)
        }
    }

    /// The luminance spread (0...255) inside the disc's centre: a bare disc has none, a picture has a lot.
    private func spread(dark: Bool, pseudo: String?, isGroup: Bool) async throws -> Int {
        let model = ThemeSettingsModel(store: InMemorySettingsStore())
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
        window.rootViewController = UIHostingController(rootView: Host(model: model, pseudo: pseudo, isGroup: isGroup, dark: dark))
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(700))
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let folder = ProcessInfo.processInfo.environment["AVATAR_SHOT_DIR"], let data = image.pngData() {
            let name = "\(isGroup ? "group" : "single")-\(dark ? "dark" : "light").png"
            try data.write(to: URL(fileURLWithPath: folder).appending(path: name))
        }
        return Self.spread(of: image)
    }

    /// Max minus min luminance over the central 24 x 24 points of a 120 x 120 render (the disc is 48 points wide).
    private static func spread(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        let width = cgImage.width, height = cgImage.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var low = 255, high = 0
        for y in 48..<72 {
            for x in 48..<72 {
                let index = (y * width + x) * 4
                let luma = (Int(data[index]) * 3 + Int(data[index + 1]) * 6 + Int(data[index + 2])) / 10
                low = min(low, luma)
                high = max(high, luma)
            }
        }
        return high - low
    }

    @Test("A group row shows its icon on the disc, light and dark", arguments: [false, true])
    func groupIconIsVisible(dark: Bool) async throws {
        let spread = try await spread(dark: dark, pseudo: nil, isGroup: true)
        #expect(spread >= 30, "dark=\(dark): spread \(spread)")
    }

    @Test("A one-to-one row without a cached avatar shows the grey silhouette, light and dark", arguments: [false, true])
    func silhouetteIsVisible(dark: Bool) async throws {
        let spread = try await spread(dark: dark, pseudo: "user1", isGroup: false)
        #expect(spread >= 30, "dark=\(dark): spread \(spread)")
        // Legacy's own picture, not a drawing: `avatar_male_gray_on_light_48x48`, `…_on_dark_…` (`MPListView.swift:932-935` @ 87fe0d1c).
        #expect(MessageAvatarView.placeholder(isGroup: false) == "MPSilhouette")
        #expect(MessageAvatarView.placeholder(isGroup: true) == "MPGroup")
    }

    @Test("Legacy's pictures have a light and a dark version", arguments: ["MPSilhouette", "MPGroup"])
    func bothVersionsAreInTheCatalog(name: String) throws {
        func data(_ style: UIUserInterfaceStyle) throws -> Data {
            let image = try #require(UIImage(named: name, in: nil, compatibleWith: UITraitCollection(userInterfaceStyle: style)))
            return try #require(image.pngData())
        }
        #expect(try data(.light) != data(.dark))
    }
}
