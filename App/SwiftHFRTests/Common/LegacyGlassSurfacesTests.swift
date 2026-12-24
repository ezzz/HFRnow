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
        ("Accounts/AccountMenuButton.swift", ".glassEffect(.regular, in: .circle)"), // MainToolbar.swift:78
        ("Accounts/LoginView.swift", ".glassEffect(.regular, in: .rect(cornerRadius: 24))"), // AddAccountView.swift:70
        ("Accounts/LoginView.swift", ".buttonStyle(.glassProminent)"), // AddAccountView.swift:67
        ("Search/ForumSearchView.swift", ".glassEffect(.regular, in: .rect(cornerRadius: 10))"), // ForumSearchView.swift:379
        ("Polls/PollSheet.swift", "ProgressView().padding(20).floatingCard(.glass)"), // PollView.swift:211-215
        ("Smileys/SmileyDetailCard.swift", ".buttonStyle(.glassProminent)"), // AnswerView.swift:2522
        ("Smileys/SmileyDetailCard.swift", ".buttonStyle(.glass)"), // AnswerView.swift:2536
        ("Composer/ImageUpload/ImageUploadView.swift", "content.buttonStyle(.glassProminent)"), // AnswerView.swift:2830-2855
        ("Reader/ReaderSmileySheet.swift", "content.buttonStyle(.glassProminent)"), // MessagesView.swift:6187
        ("Profile/UserProfileView.swift", ".buttonStyle(.glass)") // UserProfileView.swift:739, 805
    ])
    func theSiteIsGlassAsLegacy(file: String, modifier: String) throws {
        #expect(try source(file).contains(modifier), "\(file)")
    }

    /// Legacy's material behind its panels (`presentationGlassBackground`, AnswerView.swift:2145, 2936; MessagesView.swift:5228).
    @Test(arguments: ["Smileys/SmileyPickerView.swift", "Composer/ImageUpload/ImageUploadView.swift", "Profile/UserProfileView.swift"])
    func theSheetHasLegacysBackground(file: String) throws {
        #expect(try source(file).contains(".glassSheetBackground()"), "\(file)")
        #expect(try source("Common/FloatingCard.swift").contains("presentationBackground(.thinMaterial)"))
    }

    /// Legacy's glass buttons, not the system's bordered ones: the image panel, the smiley panels, the profile.
    @Test(arguments: [
        "Composer/ImageUpload/ImageUploadView.swift", "Reader/ReaderSmileySheet.swift", "Smileys/SmileyDetailCard.swift",
        "Profile/UserProfileView.swift", "Accounts/LoginView.swift"
    ])
    func noBorderedButtonIsLeft(file: String) throws {
        let text = try source(file)
        #expect(!text.contains(".buttonStyle(.bordered"), "\(file)")
    }

    /// Both rows of chips (suggested searches, keywords) are the one glass chip.
    @Test func theSmileyChipsShareOneStyle() throws {
        let picker = try source("Smileys/SmileyPickerView.swift")
        #expect(picker.components(separatedBy: ".smileyChip()").count == 2)
        #expect(try source("Smileys/SmileyDetailCard.swift").contains(".smileyChip()"))
        #expect(!picker.contains(".background(.quaternary"))
    }

    /// Legacy's shadow under each floating surface (`LiquidGlass.swift:31-44, 70-76`): opacity 18 % but for a pager's 16 %.
    @Test(arguments: [
        ("Common/FloatingCard.swift", ".glassShadow(radius: 12)"), ("Common/ToastCapsule.swift", ".glassShadow(radius: 10)"),
        ("Common/ResultToast.swift", ".glassEffect(.regular, in: .capsule)"), ("Common/ResultToast.swift", ".glassShadow(radius: 10)"),
        ("FilteredPosts/FilteredPostsBanner.swift", ".glassShadow(radius: 12)"),
        ("Navigation/PagerToolbar.swift", ".glassShadow(opacity: 0.16, radius: 10)"),
        ("Accounts/LoginView.swift", ".glassShadow(opacity: 0.16, radius: 10)"),
        ("Search/ForumSearchView.swift", ".glassShadow(opacity: 0.16, radius: 10)")
    ])
    func theFloatingSurfaceHasLegacysShadow(file: String, modifier: String) throws {
        #expect(try source(file).contains(modifier), "\(file)")
    }
}
