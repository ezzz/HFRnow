import Foundation
import Testing

/// #545: the glass surfaces are legacy's (`HFRswift/Swift/LiquidGlass.swift` and its callers @ 87fe0d1c). The views have no unit seam and
/// glass is private layers, so this guards the modifier of each site; `GlassLeftoversTests` hosts the topic search's panel.
struct LegacyGlassSurfacesTests {
    private func source(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/\(path)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test(arguments: [
        ("Composer/FormattingToolbar.swift", ".glassEffect(.regular, in: .capsule)"), // AnswerView.swift:1056-1062
        ("Composer/ComposerSubjectRow.swift", ".glassEffect(.regular, in: .rect(cornerRadius: 10))"), // AnswerView.swift:914-921
        ("Smileys/SmileySearchBar.swift", ".glassEffect(.regular, in: .rect(cornerRadius: 10))"), // AnswerView.swift:1763-1765
        ("Smileys/SmileySearchBar.swift", ".buttonStyle(.glass)"), // AnswerView.swift:1777-1779
        ("Smileys/SmileyChip.swift", "glassEffect(.regular, in: .capsule)"), // AnswerView.swift:1786-1788
        ("Accounts/AccountMenuButton.swift", ".glassEffect(.regular, in: .circle)") // MainToolbar.swift:78
    ])
    func theSiteIsGlassAsLegacy(file: String, modifier: String) throws {
        #expect(try source(file).contains(modifier), "\(file)")
    }

    /// Both rows of chips (suggested searches, keywords) are the one glass chip.
    @Test func theSmileyChipsShareOneStyle() throws {
        let picker = try source("Smileys/SmileyPickerView.swift")
        #expect(picker.components(separatedBy: ".smileyChip()").count == 3)
        #expect(!picker.contains(".background(.quaternary"))
    }

    /// Legacy's shadow under each floating surface (`LiquidGlass.swift:31-44, 70-76`): opacity 18 % but for a pager's 16 %.
    @Test(arguments: [
        ("Common/FloatingCard.swift", ".glassShadow(radius: 12)"), ("Common/ToastCapsule.swift", ".glassShadow(radius: 10)"),
        ("Common/ResultToast.swift", ".glassEffect(.regular, in: .capsule)"), ("Common/ResultToast.swift", ".glassShadow(radius: 10)"),
        ("FilteredPosts/FilteredPostsView.swift", ".glassShadow(radius: 12)"),
        ("Navigation/PagerToolbar.swift", ".glassShadow(opacity: 0.16, radius: 10)")
    ])
    func theFloatingSurfaceHasLegacysShadow(file: String, modifier: String) throws {
        #expect(try source(file).contains(modifier), "\(file)")
    }
}
