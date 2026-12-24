import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1449: when the detail column offers « Masquer la liste » (legacy `MainWindow.swift:2032-2043` @ 87fe0d1c).
struct HideListColumnTests {
    private static let lists: [SidebarDestination] = [
        .tab(.categories), .tab(.favorites), .tab(.messages), .plus(.bookmarks), .plus(.qualityAlerts)
    ]

    /// Not `.automatic`: SwiftUI resolves it for the device, and on an iPhone it equals `.detailOnly`. The split root never holds it (it
    /// starts from a value of its own, and the system writes the resolved one).
    @Test(arguments: lists)
    func offeredBesideAListWithATopicOpen(destination: SidebarDestination) {
        for visibility in [NavigationSplitViewVisibility.all, .doubleColumn] {
            #expect(HideListColumn.isOffered(visibility: visibility, hasTopic: true, destination: destination), "\(visibility)")
        }
    }

    @Test(arguments: lists)
    func notOfferedOnceTheListIsHiddenNorWithNoTopic(destination: SidebarDestination) {
        #expect(!HideListColumn.isOffered(visibility: .detailOnly, hasTopic: true, destination: destination))
        for visibility in [NavigationSplitViewVisibility.all, .doubleColumn, .automatic, .detailOnly] {
            #expect(!HideListColumn.isOffered(visibility: visibility, hasTopic: false, destination: destination), "\(visibility)")
        }
    }

    @Test(arguments: [PlusEntry.settings, .search, .credits, .charter, .deleteAccount])
    func notOfferedOnAPlusEntryWithNoList(entry: PlusEntry) {
        #expect(!HideListColumn.isOffered(visibility: .all, hasTopic: true, destination: .plus(entry)))
    }

    /// The list hidden by the button stays hidden while the topic is open on an iPad, and comes back when the topic goes.
    @Test func whatTheButtonHidComesBackWithTheTopicGone() {
        let kept = DuoSplitColumns.visibility(.detailOnly, detailOnlyTopic: false, wasDetailOnlyTopic: false, hasTopic: true)
        #expect(kept == .detailOnly)
        let gone = DuoSplitColumns.visibility(.detailOnly, detailOnlyTopic: false, wasDetailOnlyTopic: false, hasTopic: false)
        #expect(gone == .doubleColumn)
    }
}

/// The same on the real split root, at the inner screen's landscape size, where list and topic stand side by side.
extension DuoLayoutHostedTests {
    private func hideListButton(in window: UIWindow) -> UIBarButtonItem? {
        controllers(in: window)
            .flatMap { ($0.navigationItem.leftBarButtonItems ?? []) + $0.navigationItem.leadingItemGroups.flatMap(\.barButtonItems) }
            .first { ($0.title ?? $0.accessibilityLabel) == "Masquer la liste" }
    }

    @Test func masquerLaListeLeavesTheTopicAlone() async throws {
        let hosted = try host()
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        unfoldInLandscape(window, host: hosted.host)
        #expect(await settle(window) { split(in: window) != nil })
        #expect(hideListButton(in: window) == nil, "a button with no topic open")

        hosted.root.favorites.selectedTopic = favoriteTopic(1)
        #expect(await settle(window) { shows("Sujet 1 p1", in: window) && hideListButton(in: window) != nil }, "\(stacks(in: window))")
        let button = try #require(hideListButton(in: window))
        // SwiftUI's bar items carry a target or a `UIAction`; a control given that action runs it, as a tap on the button does.
        if let target = button.target, let action = button.action {
            _ = UIApplication.shared.sendAction(action, to: target, from: button, for: nil)
        } else {
            // Typed as non-optional: `UIButton` takes a `UIAction?`, and `#require` in place would then accept nil.
            let primary: UIAction = try #require(button.primaryAction)
            UIButton(primaryAction: primary).sendActions(for: .primaryActionTriggered)
        }
        let alone = await settle(window) { split(in: window)?.displayMode == .secondaryOnly && hideListButton(in: window) == nil }
        #expect(alone, "display mode \(String(describing: split(in: window)?.displayMode.rawValue))")
        #expect(shows("Sujet 1 p1", in: window))
    }
}
