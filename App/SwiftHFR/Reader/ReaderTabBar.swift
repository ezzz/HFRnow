import SwiftUI

// Moved out of TopicReaderView.swift (file length, #1554); unchanged.
/// Whether the reader's root tab is the selected one; `RootTabsView` sets it per tab (default true outside the tab bar).
private struct IsSelectedRootTabKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var isSelectedRootTab: Bool {
        get { self[IsSelectedRootTabKey.self] }
        set { self[IsSelectedRootTabKey.self] = newValue }
    }
}

/// The tab bar rule of the reader (GAP-008, UXD-02): hidden in compact width while its own tab is selected, so a reader left
/// open in another tab (rotation, tab switch) never hides the shared bar.
enum ReaderTabBar {
    nonisolated static func visibility(sizeClass: UserInterfaceSizeClass?, isSelectedTab: Bool) -> Visibility {
        sizeClass == .compact && isSelectedTab ? .hidden : .automatic
    }
}
