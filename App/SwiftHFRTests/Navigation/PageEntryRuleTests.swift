import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// The one « type a page number » rule (#1548, #1535): the pager's alert, a row menu's prompt and the reader's sheet all take it.
struct PageEntryRuleTests {
    /// Empty, spaces, 0, 1, N, N+1, non-numeric, negative, padded, over-large: exact total 12.
    @Test(arguments: [
        ("", nil), (" ", nil), ("0", nil), ("1", 1), ("8", 8), (" 12 ", 12), ("12", 12), ("13", nil), ("9999", nil),
        ("-3", nil), ("huit", nil), ("1.5", nil)
    ] as [(String, Int?)])
    func anExactTotalAcceptsOnlyItsPages(entry: String, page: Int?) {
        let rule = PageEntryRule(total: 12)
        #expect(rule.page(fromEntry: entry) == page)
        #expect(rule.canSubmit(entry: entry) == (page != nil))
    }

    /// A lower-bound total (HFR's pager window): any page from 1 may be typed.
    @Test(arguments: [("", nil), ("0", nil), ("1", 1), ("10", 10), ("11", 11), ("231", 231), ("x", nil)] as [(String, Int?)])
    func aLowerBoundTotalAcceptsLaterPages(entry: String, page: Int?) {
        #expect(PageEntryRule(total: 10, isExact: false).page(fromEntry: entry) == page)
    }

    @Test func theWordsAreOneSetForEveryPresentation() {
        #expect(PageEntryRule.title == "Page numéro")
        #expect(PageEntryRule(total: 12).message == "Choisir une page entre 1 et 12")
        #expect(PageEntryRule(total: 12).placeholder == "1 à 12")
        #expect(PageEntryRule(total: 10, isExact: false).message == "Choisir une page à partir de 1 (au moins 10 pages)")
        #expect(PageEntryRule(total: 10, isExact: false).placeholder == "Numéro")
    }

    @Test func aTotalBelowOneIsRaisedToIt() {
        #expect(PageEntryRule(total: 0).total == 1)
        #expect(PageEntryRule(total: 0).page(fromEntry: "1") == 1)
        #expect(PageEntryRule(total: 0).page(fromEntry: "2") == nil)
    }

    /// The three presentations answer as the rule does.
    @Test func thePagerAndTheReaderSheetDelegateToIt() {
        for entry in ["", " ", "0", "1", "12", "13", "huit"] {
            let rule = PageEntryRule(total: 12)
            #expect(PagerPageMenu(current: 2, total: 12).page(fromEntry: entry) == rule.page(fromEntry: entry))
            #expect(ReaderPagePicker.target(entry, maxPage: 12) == rule.page(fromEntry: entry))
        }
        #expect(PagerPageMenu(current: 1, total: 10, isExact: false).page(fromEntry: "23") == 23)
    }
}

/// The topic lists' row menu is the shared one (#1548): five entries in legacy order, what cannot run left out (#1535, #1162).
@MainActor
struct TopicListRowMenuTests {
    private let topic = TopicID(category: .forum(13), topic: 28563)
    private let canonical = "/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_"

    private func row(pages: Int = 12) -> TopicSummary {
        TopicSummary(
            topicID: topic, title: "Pizza", path: canonical + "1.htm", pageCount: pages, lastPagePath: canonical + "\(pages).htm",
            lastPost: LastPost(author: "a", path: "/forum2.php?config=hfr.inc&cat=13&post=28563&page=1&numreponse=39971312#t39971312")
        )
    }

    private struct ReplyMissing: Error {}

    private func kinds(_ entries: [TopicRowMenuEntry]) -> [String] {
        entries.map {
            switch $0 {
            case .searchMatch: "match"
            case .firstPage: "first"
            case .lastPage: "last"
            case .lastReply: "reply"
            case .pagePrompt: "page"
            case .copyLink: "copy"
            }
        }
    }

    @Test(arguments: [TopicSource.favorites, .flagged, .forum(.forum(13), title: "Discussions")])
    func aTopicListRowOffersTheFiveEntriesInLegacyOrder(source: TopicSource) {
        #expect(kinds(TopicQuickActions.menu(of: row(), in: .topicList(source))) == ["first", "last", "reply", "page", "copy"])
    }

    /// The last reply follows the list's source: the flags list opens the last page, the others the last post's link.
    @Test func theLastReplyDependsOnTheSource() throws {
        func reply(_ source: TopicSource) throws -> TopicOpening {
            let entries = TopicQuickActions.menu(of: row(), in: .topicList(source))
            for case .lastReply(let opening) in entries { return opening }
            throw ReplyMissing()
        }
        #expect(try reply(.flagged) == TopicQuickActions.lastReply(of: row(), in: .flagged))
        #expect(try reply(.favorites) == TopicQuickActions.lastReply(of: row(), in: .favorites))
        #expect(try reply(.flagged) != reply(.favorites))
    }

    /// #1535: no page can be built from a row with no topic number and no forum link, so no « Page numéro… » is offered.
    @Test func aRowWhosePageCannotBeBuiltOffersNoPagePrompt() {
        let elsewhere = TopicSummary(title: "x", path: "https://example.com/elsewhere", pageCount: 5)
        #expect(TopicQuickActions.menu(of: elsewhere, in: .topicList(.favorites)).isEmpty)
        #expect(!kinds(TopicQuickActions.menu(of: elsewhere, in: .topicList(.flagged))).contains("page"))
    }

    /// #1535: the prompt refuses a page the topic does not have, as the pager does.
    @Test func thePromptRefusesAPageOutsideTheTopic() {
        let rule = PageEntryRule(total: row(pages: 7).pageCount)
        #expect(!rule.canSubmit(entry: "0") && !rule.canSubmit(entry: "8") && rule.canSubmit(entry: "7"))
        #expect(TopicQuickActions.page(8, of: row(pages: 7)) == nil)
    }
}

/// No screen declares a quick-action button or checks a typed page of its own (#1548).
struct QuickActionSourceTests {
    private static let app = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private func text(_ path: String) throws -> String {
        try String(contentsOf: Self.app.appending(path: path), encoding: .utf8)
    }

    @Test func theTopicListsDeclareNoQuickActionButton() throws {
        let screens = [
            "Navigation/TopicListView.swift", "Navigation/TopicListRow.swift", "Messages/MessageListView.swift",
            "Search/ForumSearchView.swift"
        ]
        for path in screens {
            let source = try text(path)
            let labels = ["Première page", "Dernière page", "Dernière réponse", "Page numéro…", "Copier le lien"].map { "Button(\"\($0)\"" }
            for label in labels {
                #expect(!source.contains(label), "\(path) declares \(label) itself: use TopicRowMenu")
            }
        }
        #expect(try text("Navigation/TopicListRow.swift").contains("TopicRowMenu("))
    }

    @Test func everyTypedPageGoesThroughPageEntryRule() throws {
        for path in ["Navigation/PagerPageMenu.swift", "Navigation/TopicRowMenu.swift", "Reader/ReaderPageSheet.swift"] {
            let source = try text(path)
            #expect(source.contains("PageEntryRule"), "\(path) does not use PageEntryRule")
            #expect(!source.contains("Int(text.") && !source.contains("Int(input."), "\(path) parses a typed page itself")
        }
    }
}
