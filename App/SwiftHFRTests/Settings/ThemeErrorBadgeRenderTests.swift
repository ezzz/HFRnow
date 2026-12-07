import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1659: every view that draws error text or the outlined unread capsule takes the theme's own `errorText` and `badgeOutline`.
/// Under OG gris both are black (#000000), where the app's shared colours are #B00020 and #5A5A60: each test renders one
/// consumer and fails if it draws the shared colour.
@MainActor
@Suite(.serialized)
struct ThemeErrorBadgeRenderTests {
    private func ogGris() throws -> ThemeSettingsModel {
        let catalog = ThemeCatalog.bundled
        let model = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: catalog)
        model.select(try #require(catalog.themes.first { $0.id == "og-gris" }))
        return model
    }

    private func show(_ content: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 300, height: 700)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: content.appTheme(try ogGris()).ignoresSafeArea())
        window.isHidden = false
        return window
    }

    private struct Shot {
        let pixels: [UInt8]
        let width: Int
        let height: Int
        let scale: CGFloat

        func color(_ x: Int, _ y: Int) -> [Int] { (0..<3).map { Int(pixels[(y * width + x) * 4 + $0]) } }
    }

    private func shot(of window: UIWindow) -> Shot {
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = image.cgImage
        let width = cgImage?.width ?? 0, height = cgImage?.height ?? 0
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        if let cgImage { context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height)) }
        return Shot(pixels: pixels, width: width, height: height, scale: image.scale)
    }

    private func near(_ lhs: [Int], _ rhs: [Int]) -> Bool { zip(lhs, rhs).allSatisfy { abs($0 - $1) <= 3 } }

    /// The pixel 150 pt from the left and `y` pt from the top.
    private func pixel(of window: UIWindow, y: CGFloat = 150) -> [Int] {
        let shot = shot(of: window)
        return shot.color(Int(150 * shot.scale), Int(y * shot.scale))
    }

    private func swatch(_ style: some ShapeStyle) -> some View {
        List { Rectangle().fill(style).frame(height: 300).themedListRow() }.listStyle(.insetGrouped)
    }

    @Test func themedErrorTextIsTheThemesErrorText() async throws {
        let window = try show(swatch(.themedError))
        defer { window.isHidden = true }
        #expect(await until { near(pixel(of: window), [0, 0, 0]) }, "\(pixel(of: window))")
    }

    @Test func accessibleErrorTextIsTheThemesErrorText() async throws {
        let window = try show(swatch(.accessibleError))
        defer { window.isHidden = true }
        #expect(await until { near(pixel(of: window), [0, 0, 0]) }, "\(pixel(of: window))")
    }

    @Test func aThemedDestructiveRowIsTheThemesErrorText() async throws {
        let list = List {
            Button(role: .destructive) {} label: { Rectangle().frame(height: 300) }.themedDestructive().themedListRow()
        }.listStyle(.insetGrouped)
        let window = try show(list)
        defer { window.isHidden = true }
        #expect(await until { near(pixel(of: window), [0, 0, 0]) }, "\(pixel(of: window))")
    }

    /// The outlined capsule's text and border are `badgeOutline`; at the largest size its glyphs cover whole pixels. Nothing
    /// else on the page (#767676) is black, and the shared #5A5A60 never darkens to black.
    @Test func anOutlinedBadgeIsTheThemesBadgeOutline() async throws {
        let badge = BadgeCapsule(text: "non lu", isBold: true, isOutlined: true)
            .environment(\.dynamicTypeSize, .accessibility5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        let window = try show(badge)
        defer { window.isHidden = true }
        func hasBlack() -> Bool {
            let shot = shot(of: window)
            return (0..<shot.height).contains { y in (0..<shot.width).contains { near(shot.color($0, y), [0, 0, 0]) } }
        }
        #expect(await until { hasBlack() })
    }
}
