@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1147: which column of the split root has the account button (legacy `MainWindow.swift:1876-1904`, `:1927-1992` @ 87fe0d1c).
struct SidebarAccountMenuTests {
    @Test func theThreeForumListsHaveIt() {
        #expect(SidebarAccountMenu.isOnListColumn(of: .tab(.categories)))
        #expect(SidebarAccountMenu.isOnListColumn(of: .tab(.favorites)))
        #expect(SidebarAccountMenu.isOnListColumn(of: .tab(.messages)))
    }

    @Test(arguments: PlusEntry.allCases)
    func noPlusEntryHasIt(entry: PlusEntry) {
        #expect(!SidebarAccountMenu.isOnListColumn(of: .plus(entry)))
    }
}

/// The same on the real split root: exactly one button for a forum list, whichever column holds it, none for Bookmarks.
extension SidebarDetailHostedTests {
    /// The account button's title while the accounts are not restored (`AccountMenuButton`), what the hosted model shows.
    private static let accountTitle = "Comptes"

    /// The account buttons of the screen on top of each navigation stack, hidden columns included.
    private func accountButtons(in window: UIWindow) -> Int {
        var count = 0
        var queue: [UIViewController] = window.rootViewController.map { [$0] } ?? []
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if let item = (controller as? UINavigationController)?.topViewController?.navigationItem {
                let left = (item.leftBarButtonItems ?? []) + item.leadingItemGroups.flatMap(\.barButtonItems)
                count += left.count { ($0.title ?? $0.accessibilityLabel) == Self.accountTitle }
            }
            queue.append(contentsOf: controller.children)
        }
        return count
    }

    @Test(arguments: [RootTab.categories, .favorites, .messages])
    func aForumListHasExactlyOneAccountButton(tab: RootTab) async throws {
        let hosted = try host(initial: .tab(tab))
        defer { hosted.window.isHidden = true }
        #expect(await settle(hosted.window) { accountButtons(in: hosted.window) == 1 }, "\(tab): \(stacks(in: hosted.window))")
    }

    @Test func aPushedCategoryListHasExactlyOneAccountButton() async throws {
        let hosted = try host(initial: .tab(.categories))
        defer { hosted.window.isHidden = true }
        hosted.root.categories.selectedSource = .forum(.forum(13), title: "Catégorie 13")
        let shown = await settle(hosted.window) {
            stack(topped: "Catégorie 13", in: hosted.window)?.count == 2 && accountButtons(in: hosted.window) == 1
        }
        #expect(shown, "\(accountButtons(in: hosted.window)) button(s): \(stacks(in: hosted.window))")
    }

    @Test func bookmarksHasNoAccountButton() async throws {
        let hosted = try host(initial: .plus(.bookmarks))
        defer { hosted.window.isHidden = true }
        #expect(await settle(hosted.window) { stack(topped: PlusEntry.bookmarks.title, in: hosted.window) != nil })
        #expect(accountButtons(in: hosted.window) == 0)
    }
}
