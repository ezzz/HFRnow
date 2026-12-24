import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (SidebarVisibilityStorage, `:1336-1342`; `sidebarVisibility(from:)`, `rawValue(for:)`,
// `:1537-1562`) @ 87fe0d1c. Differences: none.
/// The columns of the split root as they are saved (`SettingKey.splitColumnVisibility`), for the destinations that list topics.
enum SplitColumns: String, Sendable {
    case automatic, all, doubleColumn, detailOnly

    /// The saved value; an unknown one is `automatic`.
    init(stored: String) {
        self = SplitColumns(rawValue: stored) ?? .automatic
    }

    init(_ visibility: NavigationSplitViewVisibility) {
        self = switch visibility {
        case .all: .all
        case .doubleColumn: .doubleColumn
        case .detailOnly: .detailOnly
        default: .automatic
        }
    }

    var visibility: NavigationSplitViewVisibility {
        switch self {
        case .automatic: .automatic
        case .all: .all
        case .doubleColumn: .doubleColumn
        case .detailOnly: .detailOnly
        }
    }
}
