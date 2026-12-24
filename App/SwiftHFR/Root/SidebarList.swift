import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (iPadSidebarNavigationList, iPadSidebarRow, `:1877-1904, 2365-2382`) @ 87fe0d1c (#2056).
// Difference: a tap on the row already shown reloads its list (#426).
/// The sidebar column's list: the sections of `SidebarDestination.sections` in the system's sidebar style. Its own
/// view, so a hosted test can show it without the split view, whose sidebar column the phone-idiom CI simulator keeps hidden.
struct SidebarList: View {
    let model: RootModel

    /// The count a sidebar row announces: unread private messages, or the new Alertes Qualitay.
    private func badge(of destination: SidebarDestination) -> Int {
        switch destination {
        case .tab(.messages): model.unreadPrivateMessages
        case .plus(let entry): model.badge(for: entry)
        default: 0
        }
    }

    var body: some View {
        List(selection: selection) {
            ForEach(SidebarDestination.sections, id: \.self) { section in
                Section(section.title) {
                    ForEach(section.destinations, id: \.self) { destination in
                        SidebarRow(destination: destination, unread: badge(of: destination)).tag(destination)
                    }
                }
            }
        }
        .navigationTitle("Hardware.fr")
        // Legacy's sidebar column, in both splits (`MainWindow.swift:1903` @ 87fe0d1c).
        .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
    }

    /// A sidebar list selects an optional; deselecting keeps the current destination, and the row already shown reloads its list (#426).
    private var selection: Binding<SidebarDestination?> {
        Binding(get: { model.sidebarDestination }, set: { if let new = $0 { model.selectFromSidebar(new) } })
    }
}

/// A row of the sidebar: its label, « Supprimer mon compte » in red, and the count in a red capsule (legacy `iPadSidebarRow`,
/// `MainWindow.swift:2365-2382` @ 87fe0d1c).
struct SidebarRow: View {
    let destination: SidebarDestination
    let unread: Int

    var body: some View {
        HStack {
            Label(destination.title, systemImage: destination.symbol)
                .foregroundStyle(destination == .plus(.deleteAccount) ? Color.red : Color.primary)
            Spacer()
            if unread > 0 {
                Text(verbatim: "\(unread)")
                    .scaledFont(.caption2).monospacedDigit().fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.red, in: .capsule)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
