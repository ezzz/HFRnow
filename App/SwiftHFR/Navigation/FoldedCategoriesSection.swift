import SwiftUI

// No legacy counterpart: a deliberate addition (#1791, operator, 2026-12-08). Legacy hides a folded category in the filtered view
// (`Favorites.swift:383-430`, `:608-630` @ 87fe0d1c) and says nothing of it until every section is folded.
/// The folded categories of the favourites, at the bottom of the list, one header row each and no topic: they say that categories
/// are hidden, and a tap unfolds one back to its place in page order (the collapsed-sections store, as the header's chevron).
struct FoldedCategoriesSection: View {
    let group: TopicGroup
    let options: FavoritesOptionsModel
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?

    var body: some View {
        Section {
            ForEach(group.foldedSections) { folded in
                Button {
                    Task { await options.expandSection(folded.id) }
                } label: {
                    HStack {
                        Text(folded.title)
                        Spacer()
                        Text("\(folded.topicCount)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Déplier \(folded.title), \(TopicRowCues.topicCountLabel(folded.topicCount))")
            }
        } header: {
            // The topic list's header look: the dense bold title and the density margin (`TopicListView.header`, #799).
            Text(group.title ?? "").sectionTitleWeight(DenseRowFormat.titleWeight(experimental)).densityHeaderMargin().themedBandHeader()
        }
    }
}
