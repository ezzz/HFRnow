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
    /// This screen's visit: it has asked for its list once, whatever the number of appearances.
    @State private var visit: QualityAlertsVisit

    init(model: QualityAlertsModel, environment: AppEnvironment) {
        self.model = model
        self.environment = environment
        _visit = State(initialValue: QualityAlertsVisit(model: model))
    }

    var body: some View {
        List {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                ForEach(model.rows) { row in
                    QualityAlertRow(row: row, now: .now) {
                        if let target = row.target { openTopicInDetail?(target, title: row.title) }
                    }
                }
            }
            .listLookRows()
        }
        .listLook()
        .overlay { placeholder }
        // The failure of a reload that kept its rows: the shared banner with its retry (#1553).
        .listScreenFooter(loader: model.loader, retry: model.load)
        .navigationTitle("Alertes Qualitay")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await model.load() } } label: {
                    Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: model.isLoading) }
                }
                .disabled(model.isLoading)
            }
        }
        .appScreenBackground()
        .pullToRefresh(isRefreshing: model.isLoading) { await model.load() }
        .sceneAwareListLoad(visit, id: 0)
    }

    /// What stands in for the rows: the build without an address, the empty list, or the first load's spinner or failure.
    @ViewBuilder private var placeholder: some View {
        if model.isUnavailable {
            ContentUnavailableView(
                "Alertes Qualitay indisponibles", systemImage: "bell.slash",
                description: Text("Cette version n'a pas d'adresse pour le service des Alertes Qualitay.")
            )
        } else if model.loader.value?.isEmpty == true {
            EmptyStateView(title: "Aucune AQ", symbol: "bell", refresh: model.load)
        } else if model.rows.isEmpty {
            ScreenStateView(
                state: ScreenLoadState(error: model.failure, isLoading: model.isLoading || !model.hasLoaded), retry: model.load
            )
        }
    }
}

struct QualityAlertRow: View {
    let row: QualityAlertsModel.Row
    let now: Date
    let open: () -> Void

    var body: some View {
        if row.target != nil {
            Button(action: open) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading) {
            Text(row.title)
                .scaledFont(row.titleStyle)
                .bold(row.isNew)
                .foregroundStyle(row.isNew ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            HStack {
                Text("par \(row.item.initiator)")
                Spacer()
                if let age = QualityAlertAge.label(since: row.item.publishedAt, now: now) { Text(age) }
            }
            .scaledFont(.footnote).foregroundStyle(.secondary)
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
