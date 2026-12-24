import Foundation
import HFRNetwork
@testable import SwiftHFR
import Testing
import UIKit

/// #1547 (family W of #836): « open this web link » and « Copier le lien » are each written once.
struct WebLinkActionTests {
    private let web = URL(string: "https://example.org/page")!
    private let insecure = URL(string: "http://example.org/page")!
    private let forum = URL(string: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=1")!

    @Test func aWebLinkOpensInTheBrowserTheSettingChooses() {
        #expect(WebLinkAction(url: web, defaultBrowser: false) == .inAppBrowser(web))
        #expect(WebLinkAction(url: web, defaultBrowser: true) == .defaultBrowser(web))
        #expect(WebLinkAction(url: insecure, defaultBrowser: false) == .inAppBrowser(insecure))
        #expect(WebLinkAction(url: insecure, defaultBrowser: true) == .defaultBrowser(insecure))
        #expect(WebLinkAction(url: forum, defaultBrowser: false) == .inAppBrowser(forum))
    }

    @Test(arguments: ["mailto:a@example.org", "tel:0102030405", "file:///etc/hosts", "hfrreader://x", "javascript:alert(1)"])
    func anotherSchemeDoesNothing(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(WebLinkAction(url: url, defaultBrowser: false) == .ignored)
        #expect(WebLinkAction(url: url, defaultBrowser: true) == .ignored)
    }

    @Test func theSchemeIsReadWithoutCase() throws {
        let url = try #require(URL(string: "HTTPS://example.org/a"))
        #expect(WebLinkAction(url: url, defaultBrowser: false) == .inAppBrowser(url))
    }

    @Test func theReaderWrapsTheSameRule() {
        #expect(ReaderLinkAction.inAppBrowser(web) == .web(.inAppBrowser(web)))
        #expect(ReaderLinkAction.defaultBrowser(web) == .web(.defaultBrowser(web)))
        #expect(ReaderLinkAction.ignored == .web(.ignored))
    }
}

@MainActor
struct LinkClipboardTests {
    @Test func copyWritesTheAddressAsOneStringAndReturnsTheSentence() throws {
        let pasteboard = try #require(UIPasteboard(name: UIPasteboard.Name("hfr.tests.linkclipboard"), create: true))
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        let url = try #require(URL(string: "https://forum.hardware.fr/hfr/Discussions/sujet_1_1.htm#t1"))
        let sentence = LinkClipboard.copy(url, to: pasteboard)
        #expect(sentence == "Lien copié")
        #expect(sentence == LinkClipboard.confirmation)
        #expect(pasteboard.string == url.absoluteString)
    }
}

/// The rule of #1547 as a source test (AGENTS.md §4): a screen that opens a web link or copies one uses the shared pieces.
struct WebLinkOpeningSourceTests {
    private static let app = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private func sources() throws -> [(path: String, text: String)] {
        let enumerator = try #require(FileManager.default.enumerator(at: Self.app, includingPropertiesForKeys: nil))
        var found: [(String, String)] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let path = url.path.replacingOccurrences(of: Self.app.path + "/", with: "")
            found.append((path, try String(contentsOf: url, encoding: .utf8)))
        }
        return found
    }

    @Test func onlyWebLinkActionDecidesTheBrowser() throws {
        let owners = try sources().filter { $0.text.contains("case inAppBrowser(") }.map(\.path).sorted()
        #expect(owners == ["Reader/WebLinkAction.swift"], "a second browser enum: \(owners)")
    }

    @Test func theSafariSheetIsHostedByOneModifier() throws {
        let owners = try sources().filter { $0.text.contains("SafariView(url:") }.map(\.path).sorted()
        #expect(owners == ["Reader/SafariView.swift"], "a screen hosts Safari itself: \(owners)")
        let wrappers = try sources().filter { $0.text.contains("var id: String { url.absoluteString }") }.map(\.path).sorted()
        #expect(wrappers == ["Reader/SafariView.swift"], "a second URL wrapper: \(wrappers)")
    }

    @Test func everyLinkCopyGoesThroughLinkClipboard() throws {
        // The row menus copy through it too (#1548); the others never write a link themselves.
        let allowed: Set = [
            "Reader/LinkClipboard.swift", "Composer/SystemClipboard.swift"
        ]
        let owners = try sources().filter { $0.text.contains("UIPasteboard") }.map(\.path).filter { !allowed.contains($0) }.sorted()
        #expect(owners.isEmpty, "a link copy outside LinkClipboard: \(owners)")
        let users = [
            "Reader/ReaderWebController+LinkMenu.swift", "Navigation/TopicRowMenu.swift"
        ]
        for path in users {
            let text = try #require(sources().first { $0.path == path }).text
            #expect(text.contains("LinkClipboard.copy"), "\(path) does not copy through LinkClipboard")
        }
    }

    /// #2029: « Link » shares, in the reader and in the filtered posts, through one share sheet; neither copies.
    @Test func linkGoesThroughTheOneShareSheet() throws {
        let owners = try sources().filter { $0.text.contains("UIActivityViewController(") }.map(\.path)
        #expect(owners == ["Reader/ReaderWebController+Share.swift"], "a second share sheet: \(owners)")
        for path in ["Reader/TopicReaderView.swift", "FilteredPosts/FilteredPostsView.swift"] {
            let text = try #require(sources().first { $0.path == path }).text
            #expect(text.contains("controller?.share($0)"), "\(path) does not share the link")
            #expect(!text.contains("LinkClipboard.copy"), "\(path) copies a link")
        }
    }

    /// #1534: the filtered-posts page hosts the reader's web view through the one owner of the bars' insets.
    @Test func theFilteredPostsPageHostsItsWebViewUnderTheBars() throws {
        let text = try #require(sources().first { $0.path == "FilteredPosts/FilteredPostsView.swift" }).text
        #expect(text.contains("ReaderUnderBars {"))
        #expect(text.contains("obscured: obscured"))
    }
}

/// « Link » (#2029): legacy's share sheet (`MessagesView.swift:2455-2475` @ 87fe0d1c).
@MainActor
struct MessageLinkShareTests {
    @Test func theSheetSharesThePermalinkAsTextWithoutAirDrop() throws {
        let link = try #require(URL(string: "https://forum.hardware.fr/hfr/Discussions/sujet_1_1.htm#t1"))
        #expect(MessageLinkShare.items(for: link) == [link.absoluteString])
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let sheet = MessageLinkShare.sheet(for: link, over: view)
        #expect(sheet.excludedActivityTypes == [.airDrop])
        // Only where the system shows it as a popover (an iPad): it must have a source there, or presenting it crashes.
        if let popover = sheet.popoverPresentationController {
            #expect(popover.sourceView === view)
            #expect(popover.sourceRect == CGRect(x: 200, y: 400, width: 1, height: 1))
        }
    }

    @Test func theOwnerIsTheControllerThePageIsIn() {
        let owner = UIViewController()
        let view = UIView()
        #expect(MessageLinkShare.owner(of: view) == nil)
        owner.view.addSubview(view)
        #expect(MessageLinkShare.owner(of: view) === owner)
    }
}

@MainActor
@Suite(.serialized)
struct LinkLongPressCopyTests: ReaderWebTesting {
    @Test func copyingFromTheLongPressMenuShowsLienCopie() throws {
        let (controller, recorder) = makeController(transport: MockTransport { HTTPResponse(statusCode: 404, url: $0.url) })
        var copied: [URL] = []
        controller.linkMenuEnvironment = ReaderLinkMenu.Environment(
            open: { _, _ in true }, copy: { copied.append($0) }, savePhoto: { _ in }
        )
        let url = try #require(URL(string: "https://example.org/photo.png"))
        controller.performLinkEntry(.copy, url: url)
        #expect(copied == [url])
        #expect(recorder.notices == ["Lien copié"])
    }
}
