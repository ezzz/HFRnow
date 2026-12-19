import SwiftUI

// Port of HFRswift/Swift/StaticInfoPageView.swift (the « Crédits » entry) @ 87fe0d1c. Differences: « Nouveautés » sits beside the
// credits page (#1924); the topic rows, the contact block and the Version row were removed by #1947 (the contact is in the credits
// page, as legacy's `credits.html:7-12`; the version is in Réglages › À propos, `AppSettingsView.swift:580-583`).
/// Crédits (LOT-120): « Nouveautés » and the credits page.
struct AboutView: View {
    var body: some View {
        List {
            Section {
                ThemedRows {
                    NavigationLink { ChangelogView().appScreenBackground() } label: {
                        Label("Nouveautés", systemImage: "sparkles")
                    }
                    NavigationLink { StaticPageView(page: .credits).appScreenBackground() } label: {
                        Label(StaticPage.credits.title, systemImage: "info.circle")
                    }
                }
            }
        }
        .navigationTitle(StaticPage.credits.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// "Nouveautés": the legacy problems SwiftHFR fixes, per section.
struct ChangelogView: View {
    /// Read once the screen appears, not each time a parent's body is evaluated.
    @State private var changelog: Changelog?

    var body: some View {
        List {
            if let changelog {
                if changelog.entries.isEmpty {
                    ThemedRows { ContentUnavailableView("Aucune nouveauté", systemImage: "sparkles") }
                }
                ForEach(changelog.sections, id: \.self) { section in
                    ThemedSection(verbatim: section.title) {
                        ForEach(Array(changelog.entries(in: section).enumerated()), id: \.offset) { _, entry in
                            Text(entry.summary).scaledFont(.body)
                        }
                    }
                }
            }
        }
        .navigationTitle("Nouveautés")
        .navigationBarTitleDisplayMode(.inline)
        .task { if changelog == nil { changelog = Changelog.bundled() } }
    }
}
