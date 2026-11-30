import Foundation
import Testing

/// #1541: a transient notice is cleared by `ConfirmationAutoDismiss` owned by its model, shown by `ToastCapsule`, and a title
/// is asked by `TitlePromptSheet`: no view re-implements either (AGENTS.md §4 "Reuse the canonical component").
struct TransientNoticeSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    /// The views that showed a notice and slept in their own `.task` before #1541.
    private static let noticeViews = [
        "Reader/ReaderStatusViews.swift", "Smileys/SmileyPickerView.swift", "Reader/Viewer/ImageViewerView.swift"
    ]

    // Not moved, on purpose: ScreenTitle's 1.2 s « Copié » is a pill state (#1153) and VersionCopyModel's tick is a button state.

    @Test func noNoticeViewDismissesItselfWithASleep() throws {
        for file in Self.noticeViews {
            let source = try Self.text(file)
            #expect(!source.contains("Task.sleep"), "\(file): the model's ConfirmationAutoDismiss clears the notice")
            #expect(source.contains("ToastCapsule("), "\(file): shows its notice through ToastCapsule")
        }
    }

    @Test func theNoticeModelsArmTheSharedTimer() throws {
        for file in ["Smileys/SmileyPickerModel.swift", "Reader/Viewer/ImageViewerModel.swift", "Reader/ReaderStatusViews.swift"] {
            #expect(try Self.text(file).contains("arm(delay:"), "\(file) arms ConfirmationAutoDismiss")
        }
    }

    @Test func theCapsuleIsWrittenOnceForNotices() throws {
        for file in Self.noticeViews {
            #expect(!(try Self.text(file)).contains(".glassEffect(.regular, in: .capsule)"), "\(file): use ToastCapsule")
        }
    }

    @Test func bookmarkAndAlerteQualitayShareOneTitleSheet() throws {
        for file in ["Reader/Actions/ReaderBookmarkFlow.swift", "Reader/Actions/ReaderQualityAlertFlow.swift"] {
            let source = try Self.text(file)
            #expect(source.contains("TitlePromptSheet("), "\(file) uses the shared sheet")
            #expect(!source.contains("TextField("), "\(file) builds no title field of its own")
        }
    }
}
