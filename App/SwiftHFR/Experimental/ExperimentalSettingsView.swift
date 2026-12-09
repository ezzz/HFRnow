import SwiftUI

// New in SwiftHFR (#903, operator 2026-11-14): legacy has no experimental options. No GAP row: nothing of legacy changes.
/// What Réglages › Expérimental lists: the options grouped by theme, in display order, empty themes left out (#971).
enum ExperimentalPageLayout {
    /// One theme and its options on the page.
    struct Group: Equatable {
        let theme: ExperimentalTheme
        let features: [ExperimentalFeature]
    }

    /// The groups of the listed options (every theme with at least one), in display order; empty when none is listed, which
    /// hides the Réglages row. Built from `ExperimentalTheme.listed`, the one source of what is listed.
    static func groups() -> [Group] {
        ExperimentalTheme.listed.map { Group(theme: $0, features: $0.listedFeatures) }
    }
}

/// The single "Expérimental" row at the end of Réglages (#971): a monochrome warning symbol and a link to the page of options.
/// Nothing when no option is listed.
struct ExperimentalSettingsSection: View {
    let settings: ExperimentalSettings

    var body: some View {
        let groups = ExperimentalPageLayout.groups()
        if !groups.isEmpty {
            Section {
                ThemedRows {
                    NavigationLink {
                        ExperimentalPageView(groups: groups, settings: settings).appScreenBackground()
                    } label: {
                        Label {
                            Text("Expérimental")
                        } icon: {
                            // Text colour, not tinted; decorative, so VoiceOver reads the row's title only.
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(Color.primary)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }
}

/// The "Expérimental" page: one section per theme with each option's switch and ⓘ, and the footer on the last section.
struct ExperimentalPageView: View {
    let groups: [ExperimentalPageLayout.Group]
    let settings: ExperimentalSettings
    /// Starts every row with its explanation shown (the layout test renders that state).
    var showsExplanations = false

    var body: some View {
        Form {
            ForEach(groups, id: \.theme) { group in
                ThemedSection {
                    ForEach(group.features) { feature in
                        ExperimentalFeatureRow(feature: feature, settings: settings, isExplained: showsExplanations)
                        // EXPERIMENTAL(imageLoadingChoice, #902): the picker shows once the option is on.
                        if feature == .imageLoadingChoice, settings.isOn(feature) {
                            ImageLoadingChoicePicker(store: settings.store)
                        }
                        // EXPERIMENTAL(uploaderV2, #1754): the erase of the upload history and its links, on or off (links may remain).
                        if feature == .uploaderV2 { UploadHistoryEraseButton() }
                    }
                } header: { Text(group.theme.title) } footer: {
                    Group {
                        if group.theme == groups.last?.theme {
                            Text("Options en cours de mise au point, désactivées par défaut (sauf mention contraire).")
                        }
                    }
                }
            }
        }
        .navigationTitle("Expérimental")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A switch and its ⓘ, which shows the explanation under it (the shared `SettingsInfoRow`, #1495).
struct ExperimentalFeatureRow: View {
    let feature: ExperimentalFeature
    let settings: ExperimentalSettings
    /// Starts the row with its explanation shown (the layout test renders that state).
    var isExplained = false
    /// Which display this is: the switch shows what is in force, a default that depends on it included (#1831).
    @Environment(\.phoneDisplayKind) private var displayKind

    /// The ⓘ's VoiceOver label: it names its option, since a page lists several.
    static func infoLabel(for feature: ExperimentalFeature) -> String { "À propos de « \(feature.title) »" }

    var body: some View {
        SettingsInfoRow(infoLabel: Self.infoLabel(for: feature), isExplained: isExplained) {
            Toggle(feature.title, isOn: Binding(
                get: { settings.isOn(feature, on: displayKind) },
                set: { settings.set(feature, isOn: $0) }
            ))
        } explanation: {
            Text(feature.explanation)
        }
    }
}
