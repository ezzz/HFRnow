import Foundation
import Testing

/// #1150: a sheet closes with the system close button (`SheetCloseToolbarItem`), or with the word « Fermer » where legacy writes it
/// (`SheetCloseTextToolbarItem`, #2056); no screen builds its own.
struct SheetCloseSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static let sharedFile = "Common/SheetCloseToolbarItem.swift"
    private static let sharedTextFile = "Common/SheetCloseTextToolbarItem.swift"

    private static func sources() throws -> [(file: String, text: String)] {
        let root = appSources.standardizedFileURL.path
        let enumerator = try #require(FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil))
        var result: [(file: String, text: String)] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let file = String(url.standardizedFileURL.path.dropFirst(root.count + 1))
            result.append((file, try String(contentsOf: url, encoding: .utf8)))
        }
        return result
    }

    /// The 1-based lines that build a text button « Fermer » (an `xmark` symbol variant is a close button too, but must be the shared one).
    static func textCloseButtons(in text: String) -> [Int] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            line.contains(/Button\("Fermer"/) ? index + 1 : nil
        }
    }

    @Test func detectsTextAndSymbolButtons() {
        #expect(Self.textCloseButtons(in: "ToolbarItem { Button(\"Fermer\") { dismiss() } }") == [1])
        #expect(Self.textCloseButtons(in: "a\nButton(\"Fermer\", systemImage: \"xmark\") {}") == [2])
        #expect(Self.textCloseButtons(in: "Button(role: .close) { dismiss() }").isEmpty)
    }

    @Test func theSharedItemExistsAndUsesTheCloseRole() throws {
        let shared = try #require(try Self.sources().first { $0.file == Self.sharedFile })
        #expect(shared.text.contains("role: .close"))
        #expect(shared.text.contains(".cancellationAction"))
    }

    @Test func noToolbarBuildsATextCloseButtonOutsideTheSharedItem() throws {
        let offenders = try Self.sources().filter { ![Self.sharedFile, Self.sharedTextFile].contains($0.file) }
            .flatMap { source in Self.textCloseButtons(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "use SheetCloseToolbarItem: \(offenders)")
    }

    /// Without the toolbar item, the viewer keeps Escape on a hardware keyboard itself, outside the button a tap shows (#1927).
    @Test func theImageViewerClosesWithTheEscapeKeyWhileItsButtonIsHidden() throws {
        let viewer = try #require(try Self.sources().first { $0.file == "Reader/Viewer/ImageViewerView.swift" })
        #expect(viewer.text.contains(".background { ViewerEscapeKey { dismiss() } }"))
        let key = try #require(viewer.text.components(separatedBy: "struct ViewerEscapeKey").last?.components(separatedBy: "\n}\n").first)
        #expect(key.contains(".keyboardShortcut(.cancelAction)") && !key.contains(".disabled("))
    }

    /// The image viewer is no longer one of them: it has no bar, and legacy's close button comes with a tap (#1927).
    /// The filtered posts are none either: they open as a reader (#2031).
    @Test func theSheetsWithLegacysCrossUseTheSharedItem() throws {
        let sheets = [
            "Smileys/SmileyPickerView.swift", "Composer/Gif/GifPickerView.swift",
            "Composer/ArchivedDraftsView.swift", "Composer/ImageUpload/ImageUploadView.swift",
            "Reader/ReaderPageSheet.swift"
        ]
        let all = try Self.sources()
        for sheet in sheets {
            let source = try #require(all.first { $0.file == sheet }, "\(sheet) not found")
            #expect(source.text.contains("SheetCloseToolbarItem"), "\(sheet)")
        }
    }

    /// Where legacy writes the word (`PollView.swift:148-150`, `UserProfileView.swift:534-538`, `MessagesView.swift:6399-6403` @ 87fe0d1c).
    @Test(arguments: ["Polls/PollSheet.swift", "Profile/UserProfileView.swift", "Reader/Actions/AuthorActionSheet.swift"])
    func theSheetsWithLegacysWordSayFermer(sheet: String) throws {
        let all = try Self.sources()
        let source = try #require(all.first { $0.file == sheet }, "\(sheet) not found")
        #expect(source.text.contains("SheetCloseTextToolbarItem(") && !source.text.contains("SheetCloseToolbarItem"))
        let shared = try #require(all.first { $0.file == Self.sharedTextFile })
        #expect(shared.text.contains("Button(\"Fermer\", action: action)"))
    }
}
