import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// The tab bar wiring of the re-selection (#426) on the real root of `DuoLayoutHostedTests`: the tab bar controller's delegate. The
/// sidebar's has no test in CI (#1323); the model's reloads are in `TabReselectTests`.
@MainActor
@Suite(.serialized)
struct TabReselectHostedTests {
    @MainActor
    private final class HapticLog {
        var played: [HapticFeedback.Kind] = []
        var haptics: HapticFeedback { HapticFeedback(store: InMemorySettingsStore()) { self.played.append($0) } }
    }

    /// Records what UIKit asks the delegate SwiftUI installed, and answers `shouldSelectTab` as told.
    @MainActor
    private final class OriginalDelegate: NSObject, UITabBarControllerDelegate {
        var answer = true
        var shouldSelectCalls = 0
        var didSelectCalls = 0

        func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
            shouldSelectCalls += 1
            return answer
        }

        func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
            didSelectCalls += 1
        }

        func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
            shouldSelectCalls += 1
            return answer
        }

        func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
            didSelectCalls += 1
        }

        func tabBarControllerSupportedInterfaceOrientations(_ tabBarController: UITabBarController) -> UIInterfaceOrientationMask {
            .portrait
        }
    }

    private let duo = DuoLayoutHostedTests()

    private func tabBarController(in window: UIWindow) -> UITabBarController? {
        duo.controllers(in: window).lazy.compactMap { $0 as? UITabBarController }.first
    }

    // MARK: The tab bar controller's delegate

    private struct PlainTabBar {
        let controller: UITabBarController
        let host: TabBarReselectionObserver.HostController
        let tabs: [UITab]
    }

    /// A plain tab bar controller with a delegate of its own, as SwiftUI's is, and the observer's host inside its first tab.
    private func plainTabBar(delegate: OriginalDelegate) -> PlainTabBar {
        let host = TabBarReselectionObserver.HostController()
        let tabs = (0..<3).map { index in
            UITab(title: "T\(index)", image: nil, identifier: "t\(index)") { _ in
                let controller = UIViewController()
                if index == 0 { controller.addChild(host) }
                return controller
            }
        }
        let controller = UITabBarController(tabs: tabs)
        controller.delegate = delegate
        _ = controller.view
        _ = tabs[0].viewController
        return PlainTabBar(controller: controller, host: host, tabs: tabs)
    }

    @Test func theObserverKeepsSwiftUIsDelegateAndForwardsToIt() {
        let original = OriginalDelegate()
        let bar = plainTabBar(delegate: original)
        var reselected: [Int] = []
        let coordinator = TabBarReselectionObserver.Coordinator(onReselect: { reselected.append($0) })
        coordinator.attach(from: bar.host)
        #expect(bar.controller.delegate === coordinator)

        // Another tab: the original delegate decides (here: refuses), and nothing is a re-selection.
        original.answer = false
        #expect(coordinator.tabBarController(bar.controller, shouldSelectTab: bar.tabs[1]) == false)
        #expect(original.shouldSelectCalls == 1)
        #expect(reselected.isEmpty)
        // The selected tab: still asked of the original delegate, and reported.
        original.answer = true
        #expect(coordinator.tabBarController(bar.controller, shouldSelectTab: bar.tabs[0]) == true)
        #expect(original.shouldSelectCalls == 2)
        #expect(reselected == [0])
        // What the observer does not handle goes to the original delegate too.
        let orientations = #selector(UITabBarControllerDelegate.tabBarControllerSupportedInterfaceOrientations(_:))
        #expect(coordinator.responds(to: orientations))
        #expect(coordinator.forwardingTarget(for: orientations) as AnyObject? === original)
    }

    @Test func theObserverTakesTheDelegateBackWhenSwiftUIResetsIt() {
        let first = OriginalDelegate()
        let bar = plainTabBar(delegate: first)
        let coordinator = TabBarReselectionObserver.Coordinator(onReselect: { _ in })
        coordinator.attach(from: bar.host)
        let second = OriginalDelegate()
        bar.controller.delegate = second
        coordinator.attach(from: bar.host)
        #expect(bar.controller.delegate === coordinator)
        _ = coordinator.tabBarController(bar.controller, shouldSelectTab: bar.tabs[1])
        #expect(second.shouldSelectCalls == 1)
        #expect(first.shouldSelectCalls == 0)
    }

    @Test func twoObserversOnOneControllerNeverChainOrRecurse() {
        let original = OriginalDelegate()
        let bar = plainTabBar(delegate: original)
        var firstReselects: [Int] = []
        var secondReselects: [Int] = []
        let first = TabBarReselectionObserver.Coordinator(onReselect: { firstReselects.append($0) })
        let second = TabBarReselectionObserver.Coordinator(onReselect: { secondReselects.append($0) })
        // Two observers (a rebuilt view) taking the controller in turn: each adopts the original delegate, never the other observer.
        first.attach(from: bar.host)
        second.attach(from: bar.host)
        first.attach(from: bar.host)
        #expect(bar.controller.delegate === first)
        #expect(first.tabBarController(bar.controller, shouldSelectTab: bar.tabs[0]) == true)
        #expect(original.shouldSelectCalls == 1)
        #expect(firstReselects == [0])
        #expect(secondReselects.isEmpty)
    }

    /// The iOS 26 delegate (#1740): SwiftUI gives the controller view controllers and no tabs there, so UIKit asks about those.
    @Test func theObserverHearsViewControllersWhereTheControllerHasNoTabs() {
        let original = OriginalDelegate()
        let host = TabBarReselectionObserver.HostController()
        let pages = (0..<3).map { _ in UIViewController() }
        pages[0].addChild(host)
        let controller = UITabBarController()
        controller.viewControllers = pages
        controller.delegate = original
        var reselected: [Int] = []
        var selected: [Int] = []
        let coordinator = TabBarReselectionObserver.ViewControllerCoordinator(
            onReselect: { reselected.append($0) }, onSelect: { selected.append($0) }
        )
        coordinator.attach(from: host)
        // Through the protocol, as UIKit calls it: a method UIKit cannot find by its selector answers nil here.
        let delegate = controller.delegate
        #expect(delegate === coordinator)

        original.answer = false
        #expect(delegate?.tabBarController?(controller, shouldSelect: pages[1]) == false)
        #expect(delegate?.tabBarController?(controller, shouldSelect: pages[0]) == false)
        #expect(original.shouldSelectCalls == 2)
        #expect(reselected.isEmpty)
        original.answer = true
        #expect(delegate?.tabBarController?(controller, shouldSelect: pages[1]) == true)
        #expect(reselected.isEmpty)
        #expect(delegate?.tabBarController?(controller, shouldSelect: pages[0]) == true)
        #expect(original.shouldSelectCalls == 4)
        #expect(reselected == [0])
        delegate?.tabBarController?(controller, didSelect: pages[2])
        #expect(original.didSelectCalls == 1)
        #expect(selected == [2])
    }

    /// Asks the delegate, as UIKit does on this system, whether the tab at `index` may be selected: iOS 27 asks about the tab, iOS 26
    /// about its view controller (SwiftUI gives the controller no `tabs` there, #1740). False when the delegate has no such method.
    private func asksToSelect(_ index: Int, in controller: UITabBarController) throws -> Bool {
        if #available(iOS 27, *) {
            try #require(controller.tabs.count == RootTab.allCases.count)
            return controller.delegate?.tabBarController?(controller, shouldSelectTab: controller.tabs[index]) ?? false
        }
        let pages = try #require(controller.viewControllers)
        try #require(pages.count == RootTab.allCases.count)
        return controller.delegate?.tabBarController?(controller, shouldSelect: pages[index]) ?? false
    }

    /// Tells the delegate, as UIKit does on this system, that the tab at `index` was selected after the one at `previous`.
    private func tellsSelected(_ index: Int, after previous: Int, in controller: UITabBarController) throws {
        if #available(iOS 27, *) {
            try #require(controller.tabs.count == RootTab.allCases.count)
            controller.delegate?.tabBarController?(
                controller, didSelectTab: controller.tabs[index], previousTab: controller.tabs[previous]
            )
        } else {
            let pages = try #require(controller.viewControllers)
            try #require(pages.count == RootTab.allCases.count)
            controller.delegate?.tabBarController?(controller, didSelect: pages[index])
        }
    }

    @Test func theRootTabBarReselectsOnlyTheSelectedTabAndFollowsTheSelection() async throws {
        let log = HapticLog()
        let hosted = try duo.host(initial: .tab(.favorites), haptics: log.haptics)
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        duo.fold(window, host: hosted.host)
        #expect(await duo.settle(window) { tabBarController(in: window)?.delegate is TabBarReselectionObserver.Coordinator })
        let controller = try #require(tabBarController(in: window))
        let delegate = try #require(controller.delegate)
        #expect(controller.selectedIndex == 1)
        // SwiftUI's own delegate was there before the observer: it is kept. Which delegate calls each side answers, for the log.
        let observer = try #require(delegate as? TabBarReselectionObserver.Coordinator)
        #expect(observer.previousDelegate != nil)
        let selectors: [(String, Selector)] = [
            ("shouldSelectTab", #selector(UITabBarControllerDelegate.tabBarController(_:shouldSelectTab:))),
            ("didSelectTab", #selector(UITabBarControllerDelegate.tabBarController(_:didSelectTab:previousTab:))),
            ("shouldSelect", #selector(UITabBarControllerDelegate.tabBarController(_:shouldSelect:))),
            ("didSelect", #selector(UITabBarControllerDelegate.tabBarController(_:didSelect:))),
            ("supportedOrientations", #selector(UITabBarControllerDelegate.tabBarControllerSupportedInterfaceOrientations(_:))),
            ("preferredOrientation", #selector(UITabBarControllerDelegate.tabBarControllerPreferredInterfaceOrientationForPresentation(_:)))
        ]
        let previous = observer.previousDelegate.map { String(describing: type(of: $0)) } ?? "nil"
        for (name, selector) in selectors {
            print("[426] \(name): observer=\(observer.responds(to: selector)) swiftUI(\(previous))="
                + "\(observer.previousDelegate?.responds(to: selector) ?? false)")
        }
        let (selected, other) = (1, 2)

        #expect(try asksToSelect(other, in: controller))
        #expect(log.played.isEmpty)
        #expect(try asksToSelect(selected, in: controller))
        // The reselect reloads Favoris: a light impact at the start and another when the list took its page (#1790).
        #expect(await duo.settle(window) { log.played == [.impact(.light), .impact(.light)] })

        // UIKit tells what it selected: the model follows (legacy `handleUIKitTabSelection`, `MainWindow.swift:1613-1625`).
        try tellsSelected(other, after: selected, in: controller)
        #expect(hosted.root.selectedTab == .messages)
    }
}
