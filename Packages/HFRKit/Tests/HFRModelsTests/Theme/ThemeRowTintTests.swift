import Foundation
import Testing
@testable import HFRModels

/// A flagged or super-favourite row carries a tint pill (`RowTint`): its text, info line and counters are checked on every tint
/// the app draws, at both strengths (#1659, Fable review of #1662).
@Suite struct ThemeRowTintTests {
    @Test func theRulesCheckARowsTextOnTheTintedRow() {
        let names = Set(ThemeTokens.contrastRules.filter { $0.background == "tintedRow" }.map(\.foreground))
        #expect(names == ["meta", "counter"])
        #expect(ThemeTokens.rowTintStrengths(inLight: true) == [0.10, 0.18])
        #expect(ThemeTokens.rowTintStrengths(inLight: false) == [0.16, 0.24])
    }

    /// The first OG gris values (`#3C3F45`, `#0000D8`) passed on `#AAAAAA` by 0.04 and fell to about 4.2:1 on a blue- or
    /// red-flagged row with Increase Contrast: the rule refuses them, and the shipped values pass.
    @Test func ogGrisInfoLineAndCountersHoldOnAFlaggedRow() throws {
        let catalog = ThemeCatalog(files: try ThemeDefinitionTests.bundledFiles())
        guard case .single(let grey)? = catalog.themes.first(where: { $0.id == "og-gris" })?.variants else {
            Issue.record("OG gris is a single variant")
            return
        }
        let tinted = grey.tintedRows(inLight: true)
        let blueFlag = grey.surface.mixed(with: ThemeRGB(red: 0, green: 136, blue: 255), amount: 0.18 * 0.6)
        #expect(tinted.contains(blueFlag))
        for old in ["#3C3F45", "#0000D8"] {
            let colour = try #require(ThemeRGB(hex: old))
            #expect((tinted.map { colour.contrast(with: $0) }.min() ?? 0) < 4.5, "\(old)")
        }
        for shipped in [grey.resolvedMeta, grey.resolvedCounter] {
            #expect((tinted.map { shipped.contrast(with: $0) }.min() ?? 0) >= 4.5, "\(shipped)")
        }
        #expect(grey.contrastViolations(inLight: true).isEmpty)
    }
}
