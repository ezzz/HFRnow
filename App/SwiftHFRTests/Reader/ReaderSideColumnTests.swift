import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1808: the column the system lays the reader's bar items in (`\.barsInSideColumn`) takes the reader page's own background, at
/// every dark brightness and in both appearances, and nothing changes where the bars are not in a side column.
@MainActor
struct ReaderSideColumnTests {
    private static func components(_ color: UIColor, dark: Bool) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    /// The app's theme at three dark brightnesses, as the settings set it.
    private static func appearances() -> [(id: String, appearance: ThemeAppearance)] {
        [0.0, 1.0, 1.5].map { brightness in
            let model = ThemeSettingsModel(store: InMemorySettingsStore())
            model.darkBrightness = brightness
            return ("brightness \(brightness)", model.appearance)
        }
    }

    @Test func theSideColumnIsTheReaderPageBackgroundAtEveryBrightness() {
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

    /// The reader is the web view's one host since the filtered posts open in it (#2031).
    @Test func theHostOfTheReadersWebViewAttachesTheSideColumnBackground() throws {
        #expect(try Self.text("Reader/TopicReaderView.swift").contains(".modifier(ReaderSideColumnBackground())"))
    }

    @Test func theFillPaintsThroughEveryContainerSafeAreaWithThePagesToken() throws {
        let source = try Self.text("Reader/ReaderSideColumnBackground.swift")
        #expect(source.contains("ReaderSideColumn.backdrop(for: appearance).ignoresSafeArea(.container)"))
        #expect(!source.contains("edges: .horizontal"), "horizontal only left dark corners beside the top inset and the strip")
    }
}
