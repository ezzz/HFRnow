import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1808: the column the system lays the reader's bar items in (`\.barsInSideColumn`) takes the reader page's own background, in
/// every bundled theme and both appearances, and nothing changes where the bars are not in a side column.
@MainActor
struct ReaderSideColumnTests {
    private static func components(_ color: UIColor, dark: Bool) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    /// Every theme of the gallery, selected the way the settings do (Legacy and the seasonal themes included).
    private static func appearances() -> [(id: String, appearance: ThemeAppearance)] {
        ThemeCatalog.bundled.themes.map { theme in
            let model = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: .bundled)
            model.select(theme)
            return (theme.id, model.appearance)
        }
    }

    @Test func theBundledThemesAreFound() {
        #expect(Self.appearances().count >= 8, "Legacy, Swift, Rétro, the OG themes, Noël abusé and Spooktober")
    }

    @Test func theSideColumnIsTheReaderPageBackgroundForEveryBundledTheme() {
        for (id, appearance) in Self.appearances() {
            let fill = ReaderSideColumn.fill(appearance, barsInSideColumn: true)
            for dark in [false, true] {
                #expect(
                    fill.map { Self.components($0, dark: dark) } == Self.components(appearance.readerBackground, dark: dark),
                    "\(id) \(dark ? "dark" : "light")"
                )
            }
        }
    }

    /// The legacy dark styles and the « Doux » light style are not gallery themes: they set the page's colour too.
    @Test func theSideColumnFollowsLegacysStylesToo() {
        var oled = ThemeAppearance.standard
        oled.darkStyle = .oled
        for appearance in [ThemeAppearance.standard, oled] {
            let fill = ReaderSideColumn.fill(appearance, barsInSideColumn: true)
            #expect(fill != nil)
            #expect(fill.map { Self.components($0, dark: true) } == Self.components(appearance.readerBackground, dark: true))
        }
    }

    /// Over Noël abusé's drawn backdrop the page is transparent and so is the column: the art continues behind the controls.
    @Test func overADrawnBackdropTheColumnIsTransparentToo() throws {
        let appearance = ThemeAppearance.standard.applying(.noelAbuse)
        let fill = try #require(ReaderSideColumn.fill(appearance, barsInSideColumn: true))
        #expect(Self.components(fill, dark: true)[3] == 0)
    }

    /// No change in compact width or with the bars at the bottom: nothing is painted.
    @Test func withoutASideColumnNothingIsPainted() {
        for (_, appearance) in Self.appearances() {
            #expect(ReaderSideColumn.fill(appearance, barsInSideColumn: false) == nil)
        }
    }
}

/// The wiring the helper's tests cannot see: both hosts of the reader's web view attach the modifier, and it paints through every
/// container safe area (the column's corners beside the top inset and the bubble strip too, #1808).
struct ReaderSideColumnSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    @Test(arguments: ["Reader/TopicReaderView.swift", "FilteredPosts/FilteredPostsView.swift"])
    func everyHostOfTheReadersWebViewAttachesTheSideColumnBackground(file: String) throws {
        #expect(try Self.text(file).contains(".modifier(ReaderSideColumnBackground())"))
    }

    @Test func theFillPaintsThroughEveryContainerSafeAreaWithThePagesToken() throws {
        let source = try Self.text("Reader/ReaderSideColumnBackground.swift")
        #expect(source.contains("ReaderPageStrip.backdrop(for: appearance).ignoresSafeArea(.container)"))
        #expect(!source.contains("edges: .horizontal"), "horizontal only left dark corners beside the top inset and the strip")
    }
}
