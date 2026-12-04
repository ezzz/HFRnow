import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1673: a theme change keeps the user where they are, on Réglages › Thème. A change between Legacy and a gallery theme changed
/// the structure of the views between the stack and the « Thème » row (`appScreenBackground()`, `themedListRow()`), so the
/// screens pushed from them were dropped: Thème popped back to Réglages, and Réglages, pushed over Plus, back to Plus.
@MainActor
@Suite(.serialized)
struct ThemeSwitchNavigationTests {
    /// Where Réglages sits, as the app builds it.
    enum Layout: CaseIterable {
        /// The Plus tab's stack (`RootTabsView`): Réglages pushed by `navigationDestination(item:)` over the Plus list.
        case plusTab
        /// The sidebar's two-column split (`RootSidebarView`), collapsed in a compact width: Réglages at the root of the detail stack.
        case sidebar
        /// The same split in a regular width, both columns shown.
        case wideSidebar
        /// Réglages at the root of a stack.
        case stackRoot

        /// The window's width: compact, or a regular width for the wide sidebar.
        var width: CGFloat { self == .wideSidebar ? 1100 : 402 }
    }

    private struct Host: View {
        let theme: ThemeSettingsModel
        let layout: Layout
        @State private var entry: PlusEntry? = .settings

        var body: some View {
            Group {
                switch layout {
                case .plusTab:
                    ThemedNavigationStack {
                        List { Text("Plus") }
                            .listLook()
                            .navigationTitle("Plus")
                            .navigationDestination(item: $entry) { _ in settings.appScreenBackground() }
                    }
                case .sidebar, .wideSidebar:
                    NavigationSplitView(preferredCompactColumn: .constant(.detail)) {
                        List { Text("Plus") }.listLook().navigationTitle("Plus").appScreenBackground()
                    } detail: {
                        ThemedNavigationStack { settings }
                    }
                case .stackRoot:
                    ThemedNavigationStack { settings }
                }
            }
            .appTheme(theme)
            .environment(GeneralSettingsModel(store: InMemorySettingsStore()))
            .environment(ExperimentalSettings(store: InMemorySettingsStore()))
            .environment(SeasonalThemeModel(store: InMemorySettingsStore()))
            .environment(AccountsModel.preview())
            .environment(AppLockModel.preview())
        }

        private var settings: some View {
            SettingsView(store: InMemorySettingsStore(), notifications: MPNotificationSettingsModel(
                store: InMemorySettingsStore(), ledger: NotificationLedgerStore(persistence: InMemorySmallStorePersistence()),
                reschedule: {}, permission: FakeNotificationPermission(.allowed)
            ))
        }
    }

    /// The navigation controllers below `controller`, deepest last.
    private func stacks(below controller: UIViewController?) -> [UINavigationController] {
        guard let controller else { return [] }
        let own = (controller as? UINavigationController).map { [$0] } ?? []
        return own + controller.children.flatMap { stacks(below: $0) }
    }

    /// The titles of the screens of every stack of `window`, outer first (a collapsed split nests its detail stack in another).
    private func screens(_ window: UIWindow) -> [String] {
        stacks(below: window.rootViewController).flatMap(\.viewControllers).compactMap(\.navigationItem.title).filter { !$0.isEmpty }
    }

    /// Activates the row labelled `label`, as VoiceOver's double tap does.
    private func activate(_ label: String, in window: UIWindow) -> Bool {
        HostedAccessibility.elements(under: window).contains { $0.accessibilityLabel == label && $0.accessibilityActivate() }
    }

    /// Theme ids of the bundled catalog: Legacy (« par Ezzz », the operator's « ezzz »), gallery themes of one family and of two.
    nonisolated static let changes = [["legacy", "og-gris"], ["og-gris", "legacy"], ["og-clair", "og-gris"], ["legacy", "swift"]]

    /// Opens Réglages › Thème, picks another theme, and checks that the same screens are shown, Thème on top. On dev-swift
    /// 5e378ff2 a change from or to Legacy left the Plus tab on the Plus list (Réglages and Thème popped); a change between two
    /// gallery themes (OG clair → OG gris) kept them.
    @Test(arguments: changes, Layout.allCases)
    func aThemeChangeKeepsTheThemeScreenOpen(change: [String], layout: Layout) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let theme = ThemeSettingsModel(store: InMemorySettingsStore())
        theme.select(theme.catalog.theme(id: change[0]))
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        // Tall enough for the lazy form to build the « Thème » row.
        window.frame = CGRect(x: 0, y: 0, width: layout.width, height: 4000)
        window.rootViewController = UIHostingController(rootView: Host(theme: theme, layout: layout))
        window.isHidden = false
        defer { window.isHidden = true }

        try #require(await until(timeout: .seconds(20)) { screens(window).last == "Réglages" }, "\(screens(window))")
        try #require(await until(timeout: .seconds(20)) { activate(SettingsDestination.theme.title, in: window) }, "no « Thème » row")
        try #require(await until(timeout: .seconds(20)) { screens(window).last == "Thème" }, "Thème not pushed: \(screens(window))")
        // The push animation ends before the change, as a user's tap on a theme comes after it.
        try? await Task.sleep(for: .milliseconds(800))
        let shown = screens(window)

        theme.select(theme.catalog.theme(id: change[1]))
        // A pop takes one update and its animation; a screen that stays is still there well after.
        try? await Task.sleep(for: .milliseconds(1500))
        #expect(screens(window) == shown, "\(layout), \(change[0]) → \(change[1]): \(shown) became \(screens(window))")
    }
}
