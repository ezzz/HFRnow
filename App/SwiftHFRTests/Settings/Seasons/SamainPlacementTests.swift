import CoreGraphics
import Foundation
import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Where Spooktober soft's art goes and what it may cover (#1469, THEMES.md §4 rules 7 and 9): the web in the corner, the pair in
/// the large title's row, the geometry of a background that reports no insets.
@MainActor
struct SamainPlacementTests {
    private func theme(_ seasonal: SeasonalTheme) throws -> ThemeDefinition {
        try #require(ThemeCatalog.bundled.themes.first { $0.id == seasonal.rawValue })
    }

    /// A screen and its insets.
    private struct Screen {
        var size: CGSize
        var top: CGFloat
        var bottom: CGFloat
    }

    private static let screens = [
        Screen(size: CGSize(width: 402, height: 874), top: 59, bottom: 34),
        Screen(size: CGSize(width: 1024, height: 1366), top: 24, bottom: 20),
        Screen(size: CGSize(width: 375, height: 667), top: 20, bottom: 0),
        Screen(size: CGSize(width: 320, height: 568), top: 20, bottom: 0),
        Screen(size: CGSize(width: 260, height: 700), top: 24, bottom: 0),
        Screen(size: CGSize(width: 466, height: 678), top: 0, bottom: 0),
        Screen(size: CGSize(width: 874, height: 402), top: 0, bottom: 21)
    ]

    /// The board (`theme-samain.jpg`): the web hangs in the top trailing corner. It starts just under the status bar (its time and
    /// icons are never under art, rule 9), is no taller than the navigation bar's row (so never over a content row, the final
    /// review of #1441), compact on a screen with no status bar inset (a phone in landscape, the Duo), and faded. The candelabra
    /// and the bat are not in the backdrop: they are in the large title's row.
    @Test func theSoftBackdropIsTheWebInTheCornerClearOfTheStatusBarAndTheRows() throws {
        for device in Self.screens {
            let pieces = SamainLayout.pieces(.soft, in: device.size, topInset: device.top, bottomInset: device.bottom)
            #expect(pieces.map(\.art) == [.web], "\(device.size)")
            let web = try #require(pieces.first)
            let row = device.top >= SamainLayout.statusBarMinimumInset ? SamainLayout.navigationRow : SamainLayout.compactNavigationRow
            #expect(web.mirrored && web.frame.maxX == device.size.width && web.frame.minY == device.top, "\(device.size)")
            #expect(web.frame.maxY <= device.top + row, "\(device.size)")
            #expect(web.opacity == SamainLayout.webOpacity)
            // The web hangs in the trailing corner only; a leading column of title text is never under it.
            #expect(web.frame.width <= device.size.width * 0.2 + 1e-9)
        }
    }

    /// `view` drawn by SwiftUI at 2x on an opaque background in `size`, as sRGB pixels.
    private func pixels(_ view: some View, size: CGSize) throws -> [ThemeRGB] {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height, alignment: .topLeading))
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &data, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 0, to: data.count, by: 4).map {
            ThemeRGB(red: Int(data[$0]), green: Int(data[$0 + 1]), blue: Int(data[$0 + 2]))
        }
    }

    /// The one exception to rule 9: the web's strands pass behind the navigation bar's trailing button, faded and without the
    /// rim. Measured on what renders (the real `SamainPieceView`, rim included when it applies, #1489 review: stacked rim shadows
    /// had rebuilt the fade to near-opaque white): no pixel under the button keeps the glyph (the tint) under 3:1 (WCAG 1.4.11) or
    /// a label under 4.5:1, in either variant.
    @Test(arguments: [ColorScheme.light, .dark])
    func theRenderedWebBehindTheNavigationButtonKeepsItsGlyphAndLabelReadable(scheme: ColorScheme) throws {
        let variants = try #require(try theme(.spooktoberSoft).variants)
        let tokens = scheme == .dark ? variants.dark : variants.light
        let label = scheme == .dark ? ThemeRGB(red: 255, green: 255, blue: 255) : ThemeRGB(red: 0, green: 0, blue: 0)
        let rgb = tokens.background
        let fill = Color(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
        let size = CGSize(width: 44, height: 44)
        let web = SamainLayout.Piece(art: .web, frame: CGRect(origin: .zero, size: size), mirrored: true, opacity: SamainLayout.webOpacity)
        let drawn = try pixels(
            ZStack { fill; SamainPieceView(piece: web, kind: .soft) }.environment(\.colorScheme, scheme), size: size
        )
        #expect(drawn.contains { $0 != tokens.background }, "the web is drawn")
        let glyph = drawn.map { $0.contrast(with: tokens.accentText) }.min() ?? 0
        let text = drawn.map { $0.contrast(with: label) }.min() ?? 0
        #expect(glyph >= 3, "\(scheme): the tint glyph is \(glyph):1 on the worst pixel")
        #expect(text >= 4.5, "\(scheme): the label is \(text):1 on the worst pixel")
    }

    /// The title row's art: the candelabra and the bat are drawn after a large title only where they fit on its line, and only
    /// for Spooktober soft (rule 7: never under text; a screen without a large title, such as a category's topic list, never
    /// has them; a scrolled title takes them along). A render with the theme and one without it differ exactly when it is drawn.
    fileprivate struct TitleCase: CustomTestStringConvertible, Sendable {
        var title: String
        var size: DynamicTypeSize
        var shown: Bool
        var testDescription: String { "\(title) @ \(size) shown \(shown)" }
    }

    nonisolated fileprivate static let titleCases = [
        TitleCase(title: "HFR", size: .large, shown: true),
        TitleCase(title: "Catégories", size: .large, shown: true),
        TitleCase(title: "Catégories", size: .accessibility3, shown: false),
        TitleCase(title: "Réglages", size: .accessibility5, shown: false),
        TitleCase(title: "Réglages de l'application et des comptes", size: .large, shown: false)
    ]

    private func titleRender(_ title: String, size: DynamicTypeSize, decorations: String?) throws -> [ThemeRGB] {
        var appearance = ThemeAppearance.standard
        appearance.themeDecorations = decorations
        let row = Text(title).scaledFont(.largeTitle).fontWeight(.bold).samainTitleArt()
            .frame(width: 330, alignment: .leading)
            .environment(\.themeAppearance, appearance)
            .environment(\.dynamicTypeSize, size)
            .environment(\.colorScheme, .dark)
        return try pixels(ZStack(alignment: .topLeading) { Color.black; row }, size: CGSize(width: 330, height: 400))
    }

    @Test(arguments: SamainPlacementTests.titleCases)
    fileprivate func theTitleArtIsDrawnOnlyWhereItFitsOnTheTitlesLine(item: TitleCase) throws {
        let plain = try titleRender(item.title, size: item.size, decorations: nil)
        let soft = try titleRender(item.title, size: item.size, decorations: SamainLayout.Kind.soft.rawValue)
        let full = try titleRender(item.title, size: item.size, decorations: SamainLayout.Kind.full.rawValue)
        #expect((soft != plain) == item.shown, "\(item.testDescription)")
        #expect(full == plain, "Spooktober abusé draws nothing beside a title")
    }

    private func geometry(
        _ size: CGSize, y: CGFloat = 0, reported: EdgeInsets = EdgeInsets(), window: BackdropGeometry.Window?
    ) -> BackdropGeometry {
        BackdropGeometry(reported: reported, proxy: size, frame: CGRect(origin: CGPoint(x: 0, y: y), size: size), window: window)
    }

    /// The geometry of a background that reports no insets (a navigation container's) takes the window's, on the edges it touches.
    @Test func aBackgroundThatReportsNoInsetsTakesItsWindowsOnTheEdgesItTouches() {
        let portrait = BackdropGeometry.Window(insets: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), height: 874)
        let phone = CGSize(width: 402, height: 874)
        let full = geometry(phone, window: portrait)
        #expect(full.size == phone && full.top == 62 && full.bottom == 34 && full.offset == .zero)
        // A column that starts lower (a split view's, under another bar) has no top inset of its own to avoid.
        let lower = geometry(CGSize(width: 300, height: 700), y: 100, window: portrait)
        #expect(lower.top == 0 && lower.bottom == 0)
        // Not known yet (the first layout pass): no inset.
        let unknown = geometry(phone, window: nil)
        #expect(unknown.top == 0 && unknown.bottom == 0)
        // After a rotation the same background reads the new window.
        let landscape = BackdropGeometry.Window(insets: EdgeInsets(top: 0, leading: 62, bottom: 21, trailing: 62), height: 402)
        let turned = geometry(CGSize(width: 874, height: 402), window: landscape)
        #expect(turned.top == 0 && turned.bottom == 21)
    }

    /// A background that does report insets starts at the safe area: its size gets them back and its origin moves up by them.
    @Test func aBackgroundThatReportsInsetsKeepsTheOldCorrection() {
        let insets = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let found = geometry(CGSize(width: 402, height: 781), y: 59, reported: insets, window: nil)
        #expect(found.size == CGSize(width: 402, height: 874) && found.top == 59 && found.bottom == 34)
        #expect(found.offset == CGSize(width: 0, height: -59))
    }

    /// A window of the app's scene hosting a navigation container whose background is the real `ThemeScreenBackdrop`, as a screen is,
    /// drawn as an image once the render has settled: the window is the key one (the backdrop reads the key window of its size, so
    /// the host app's own window is never the one read), its insets have arrived, and two drawings in a row are the same picture.
    /// With `plain`, the picture must also differ from it: the art waits for the window's insets, and a picture settled before they
    /// arrive is the plain background. A fixed sleep read a picture still being laid out on a loaded runner (#1522).
    private func screenshot(
        decorations: String?, scene: UIWindowScene, differingFrom plain: UIImage? = nil
    ) async throws -> (UIImage, CGFloat) {
        let window = UIWindow(windowScene: scene)
        window.frame = scene.effectiveGeometry.coordinateSpace.bounds
        window.overrideUserInterfaceStyle = .dark
        let backdrop = ThemeScreenBackdrop(fill: .black, decorations: decorations)
        // As the app's screens are: a tab's navigation stack, the background of its container.
        window.rootViewController = UIHostingController(rootView: TabView {
            NavigationStack {
                Color.clear.containerBackground(for: .navigation) { backdrop }
            }
            .tabItem { Text("Forums") }
        })
        // Only the top half is drawn and compared: the web hangs in the top corner, and the tab bar at the bottom is system glass
        // that differs from one drawing to the next even when nothing changed (rows 2558+ of 2622 differed in the #1522 failures).
        let upperHalf = CGRect(x: 0, y: 0, width: window.bounds.width, height: window.bounds.height / 2)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var previous: Data?
        var latest: UIImage?
        let settled = await until(every: .milliseconds(100), timeout: .seconds(60)) {
            window.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: upperHalf).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let data = image.pngData()
            defer { previous = data; latest = image }
            guard window.isKeyWindow, window.safeAreaInsets.top >= SamainLayout.statusBarMinimumInset, data == previous else {
                return false
            }
            return plain.map { data != $0.pngData() } ?? true
        }
        try #require(settled, "the render of the window settled")
        return (try #require(latest), window.safeAreaInsets.top)
    }

    /// The real backdrop, in a real window with a top inset, as a navigation container's background: nothing is drawn above the
    /// window's top inset (the web beside the battery was the round 2 finding of #1489), and the web is drawn below it.
    @Test func theWebOfARealBackdropStartsUnderTheWindowsTopInset() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let (plain, top) = try await screenshot(decorations: nil, scene: scene)
        let (soft, _) = try await screenshot(decorations: SamainLayout.Kind.soft.rawValue, scene: scene, differingFrom: plain)
        try #require(top >= SamainLayout.statusBarMinimumInset, "this test runs on a device with a status bar inset")
        let scale = plain.scale
        let width = Int(plain.size.width * scale)
        let before = try rows(of: plain, width: width), after = try rows(of: soft, width: width)
        let differing = zip(before, after).enumerated().filter { $0.element.0 != $0.element.1 }.map(\.offset)
        let first = try #require(differing.first, "the web is drawn")
        #expect(CGFloat(first) >= (top * scale).rounded(.down) - 1, "the web starts at row \(first), the inset is \(top * scale)")
        #expect(CGFloat(differing.last ?? 0) <= ((top + SamainLayout.navigationRow) * scale).rounded(.up) + 1)
    }

    private func rows(of image: UIImage, width: Int) throws -> [[UInt8]] {
        let cgImage = try #require(image.cgImage)
        var data = [UInt8](repeating: 0, count: width * cgImage.height * 4)
        let context = try #require(CGContext(
            data: &data, width: width, height: cgImage.height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: cgImage.height))
        return stride(from: 0, to: data.count, by: width * 4).map { Array(data[$0..<($0 + width * 4)]) }
    }

    /// A background that reports no insets and has not heard from its window draws no inset-placed art yet.
    @Test func aBackgroundWhoseWindowIsNotKnownYetPlacesNoArt() {
        #expect(!geometry(CGSize(width: 402, height: 874), window: nil).isKnown)
        let window = BackdropGeometry.Window(insets: EdgeInsets(), height: 874)
        #expect(geometry(CGSize(width: 402, height: 874), window: window).isKnown)
    }
}
