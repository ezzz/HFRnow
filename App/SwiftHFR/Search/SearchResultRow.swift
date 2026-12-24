import HFRModels
import SwiftUI

// Port of HFRswift/Swift/ForumSearchView.swift (ForumSearchTopicRow, :288-360) @ 87fe0d1c. Differences: the title and the footer are the
// lists' `TitledInfoRow` (text sizes from the density, two title lines, the footer stacked at accessibility sizes); VoiceOver says
// « Non lu », as in the other lists. The title needs no cleaning: the parser reads the title link alone (LOT-022). GAP-131.
/// What a search result says, as pure rules (#1716).
struct SearchResultLines: Equatable {
    static let caption = "Dernier message correspondant"

    /// The excerpt of the matching message on one line; nil when the row has none, and then no caption either.
    let snippet: String?
    /// « author - date » on the left, « N pages » / « 1 page » on the right.
    let info: RowInfo
    /// Read on the forum, or opened from here: the title is regular and grey, the excerpt grey.
    let isVisited: Bool

    init(_ topic: TopicSummary, isOpened: Bool, now: Date = .now) {
        let words = (topic.searchHit?.snippet ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        snippet = words.isEmpty ? nil : words
        let author = topic.lastPost?.author ?? ""
        info = RowInfo(
            // `trailing` is the lists' « author - date », which needs the date; legacy keeps the author alone without one.
            leading: TopicRowInfoLine.trailing(topic, now: now) ?? (author.isEmpty ? nil : author),
            trailing: FrenchPlural.count(topic.pageCount, "page", "pages"),
            // Legacy's plain `HStack` keeps the short count whole and cuts the left side.
            yields: .leading
        )
        isVisited = isOpened || topic.readState == .read
    }
}

/// A result: the title, the caption and the excerpt of the matching message, then who posted last and the page count.
struct SearchResultRow: View {
    let topic: TopicSummary
    /// Opened from these results.
    var isOpened = false
    let open: () -> Void
    @Environment(\.listDensity) private var density
    #if DEBUG
    /// Test seam (#1510): builds of a result's body per topic id.
    @MainActor private(set) static var builds: [String: Int] = [:]
    #endif

    var body: some View {
        #if DEBUG
        Self.builds[topic.id, default: 0] += 1
        #endif
        let lines = SearchResultLines(topic, isOpened: isOpened)
        return Button(action: open) {
            TitledInfoRow(
                title: topic.displayTitle, titleWeight: lines.isVisited ? .regular : .semibold,
                titleStyle: AnyShapeStyle(lines.isVisited ? .secondary : .primary), titleLines: 2,
                info: lines.info, stacksLead: false,
                lead: {
                    if topic.isSticky { PinnedTopicIcon() }
                    if topic.isClosed {
                        Image(systemName: "lock.fill").legacyMarkFont().foregroundStyle(.secondary).accessibilityLabel("Fermé")
                    }
                },
                badge: { EmptyView() },
                detail: {
                    if let snippet = lines.snippet {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(SearchResultLines.caption).font(.caption).foregroundStyle(.tertiary)
                            Text(snippet).font(.footnote).foregroundStyle(lines.isVisited ? .secondary : .primary).lineLimit(3)
                        }
                    }
                }
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(TopicRowCues.announcesUnread(topic, markedRead: isOpened) ? "Non lu" : "")
        .listRowInsets(density.rowInsets)
    }
}
