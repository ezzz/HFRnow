import HFRModels
import SwiftUI

// Port of HFRswift/Swift/AQPlusView.swift (AQPlusView) and Classes/AQTableViewController.m @ 87fe0d1c (GAP-005). Differences: rows
// follow the list look of every Plus list (#1107, #842) and are `Button`s opening the reader at the message's page and anchor
// (issues #105, #106) as the entry's reader, on the Plus stack (`PlusStackReader`) or in the detail column of the iPad split
// (`openTopicInDetail`, #685), not the legacy topic row view; a failed load keeps the rows and shows a retry; the list is a plain
// `List`, not the topic row styles (no flag cues); a new row is also spoken as « Nouvelle » (legacy has no accessibility text, #1160).
/// The Alertes Qualitay list: one row per report, bold while new, opening the reported message.
struct QualityAlertsView: View {
    let model: QualityAlertsModel
    let environment: AppEnvironment
    /// Opens a row's topic as the entry's reader: beside the list in the regular-width iPad split (#685), over it on the Plus tab.
    @Environment(\.openTopicInDetail) private var openTopicInDetail
    /// This screen has asked for its list. Per screen, not on the model: legacy builds a new view model on every push
    /// (`PlusTab.swift:38`, `AQPlusView.swift:337, 436-441` @ 87fe0d1c), so each visit fetches and marks the list seen, while coming
    /// back from a message keeps the screen and its list.
    @State private var hasRequestedList = false

    var body: some View {
        List {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                if let failure = model.failure, !model.rows.isEmpty {
                    Label(failure.title, systemImage: "exclamationmark.triangle").foregroundStyle(.themedError)
                }
                ForEach(model.rows) { row in
                    QualityAlertRow(row: row, now: .now) {
                        if let target = row.target { openTopicInDetail?(target, title: row.title) }
                    }
                }
            }
            .listLookRows()
        }
        .listLook()
        .overlay {
            QualityAlertsPlaceholder(model: model)
        }
        .navigationTitle("Alertes Qualitay")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Actualiser", systemImage: "arrow.clockwise") { Task { await model.load() } }
                    .disabled(model.isLoading)
            }
        }
        .appScreenBackground()
        .task {
            guard !hasRequestedList else { return }
            hasRequestedList = true
            await model.load()
            // A tab switch cancels this task and the load with it: the next appearance asks again (legacy's request outlives the view).
            if Task.isCancelled { hasRequestedList = false }
        }
        .refreshable { await model.load() }
    }
}

/// What stands in for the rows: the spinner of the first load, the failure with its retry, or the empty list.
private struct QualityAlertsPlaceholder: View {
    let model: QualityAlertsModel

    var body: some View {
        if model.rows.isEmpty {
            if model.isLoading || !model.hasLoaded {
                ProgressView()
            } else if let failure = model.failure {
                ContentUnavailableView {
                    Label(failure.title, systemImage: "bell.slash")
                } description: {
                    Text(failure.detail)
                } actions: {
                    if failure != .unavailable {
                        Button("Réessayer") { Task { await model.load() } }
                            .appProminentButtonStyle()
                    }
                }
            } else {
                ContentUnavailableView("Aucune AQ", systemImage: "bell")
            }
        }
    }
}

struct QualityAlertRow: View {
    let row: QualityAlertsModel.Row
    let now: Date
    let open: () -> Void
    @Environment(\.listDensity) private var density

    var body: some View {
        // The insets sit outside the button: a list ignores `listRowInsets` set inside a button's label.
        Group {
            if row.target != nil {
                Button(action: open) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
        .listRowInsets(density.rowInsets)
    }

    private var content: some View {
        // The shared title + info line row (#1551); the alert's comment stays this row's own third line.
        VStack(alignment: .leading, spacing: density.lineSpacing) {
            TitledInfoRow(
                title: row.title, titleWeight: row.isNew ? .bold : .regular,
                titleStyle: row.isNew ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary), titleTextStyle: row.titleStyle,
                info: RowInfo(leading: "par \(row.item.initiator)", trailing: QualityAlertAge.label(since: row.item.publishedAt, now: now))
            )
            Text(row.item.comment.isEmpty ? row.item.title : "\(row.item.title)\n\(row.item.comment)")
                .scaledFont(.footnote).foregroundStyle(.secondary)
        }
        // #842: the row's text under a gallery theme (`textPrimary`, `textSecondary`); the row itself is `listLookRows()`'s.
        .themedRowText()
        .accessibilityElement(children: .combine)
        .accessibilityValue(row.accessibilityState)
    }
}

extension QualityAlertsModel.Row {
    /// The title's text style: a seen alert is regular, a new one bold (legacy `titleWeight`, `AQPlusView.swift:405-407` @ 87fe0d1c);
    /// body and headline share their size, headline alone is semibold.
    var titleStyle: Font.TextStyle { isNew ? .headline : .body }
}
