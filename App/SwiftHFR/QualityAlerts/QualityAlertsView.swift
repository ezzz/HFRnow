import HFRModels
import SwiftUI

// Port of HFRswift/Swift/AQPlusView.swift (AQPlusView) and Classes/AQTableViewController.m @ 87fe0d1c (GAP-005). Differences: rows
// follow the list look of every Plus list (#1107, #842) and are `Button`s opening the reader at the message's page and anchor
// (issues #105, #106) as the entry's reader, on the Plus stack (`PlusStackReader`) or in the detail column of the iPad split
// (`openTopicInDetail`, #685), not the legacy topic row view; the list is a plain
// `List`, not the topic row styles (no flag cues); a new row is also spoken as « Nouvelle » (legacy has no accessibility text, #1160).
// #1309: « Chargement... », « Erreur : … » and « Aucune AQ » are legacy's rows of the list (`AQPlusView.swift:381-400`, `ListStateRow`).
/// The Alertes Qualitay list: one row per report, bold while new, opening the reported message.
struct QualityAlertsView: View {
    let model: QualityAlertsModel
    let environment: AppEnvironment
    /// The topic shown beside the list; its rows are the selected ones (legacy `selectedTopicID`, `AQPlusView.swift:415` @ 87fe0d1c).
    let openTopic: ReaderTarget.Source?
    /// Opens a row's topic as the entry's reader: beside the list in the regular-width iPad split (#685), over it on the Plus tab.
    @Environment(\.openTopicInDetail) private var openTopicInDetail
    /// This screen's visit: it has asked for its list once, whatever the number of appearances.
    @State private var visit: QualityAlertsVisit
    /// The row « Page numéro… » asks about (#1710).
    @State private var pagePrompt: TopicSummary?

    init(model: QualityAlertsModel, environment: AppEnvironment, openTopic: ReaderTarget.Source? = nil) {
        self.openTopic = openTopic
        self.model = model
        self.environment = environment
        _visit = State(initialValue: QualityAlertsVisit(model: model))
    }

    var body: some View {
        List {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                // Legacy's order: « Chargement... », the error, « Aucune AQ », then the rows (`AQPlusView.swift:381-400` @ 87fe0d1c).
                if !model.isUnavailable { ForEach(model.stateRows) { ListStateRowView(row: $0) } }
                ForEach(model.rows) { row in
                    QualityAlertRow(row: row, now: .now) {
                        if let target = row.target { openTopicInDetail?(target, title: row.title) }
                    }
                    // The quick actions of every topic row (#1710, legacy `.generic`, `TopicQuickActions.menu`).
                    .contextMenu { rowMenu(row).menuItemsInLabelColor() }
                    .listLookRow(isSelected: isSelected(row))
                    .accessibilityAddTraits(isSelected(row) ? .isSelected : [])
                }
            }
            .listLookRows()
        }
        .listLook()
        .overlay { placeholder }
        .navigationTitle("Alertes Qualitay")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await UserRefresh.run(model.loader) { await model.load() } } } label: {
                    Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: model.isLoading) }
                }
                .disabled(model.isLoading)
            }
        }
        .appScreenBackground()
        .modifier(TopicPagePrompt(topic: $pagePrompt, open: { topic, opening in openPage?(topic, opening) }))
        // Legacy's system pull, top only (`AQPlusView.swift:442` @ 87fe0d1c), with its completion haptic (`:316`).
        .refreshable { await UserRefresh.run(model.loader, startsWithHaptic: false) { await model.load() } }
        .sceneAwareListLoad(visit, id: 0)
    }

    /// Selected only while its topic shows beside the list.
    private func isSelected(_ row: QualityAlertsModel.Row) -> Bool {
        openTopicInDetail?.besideTheList == true && openTopic != nil && row.target?.source == openTopic
    }

    /// The shared quick-action menu; the entries that open a page need the detail column (hidden without it, #1162).
    private func rowMenu(_ row: QualityAlertsModel.Row) -> some View {
        TopicRowMenu(topic: row.summary, context: .plusList, open: openPage, askPage: { pagePrompt = $0 })
    }

    /// Opens a page the menu or the page prompt named, as the entry's reader; nil without a detail column.
    private var openPage: ((TopicSummary, TopicOpening) -> Void)? {
        openTopicInDetail.map { opener in { topic, opening in opener(opening.target, title: topic.title) } }
    }

    /// What stands in for the rows on a build without an address; the loading, the failure and the empty list are rows (#1309).
    @ViewBuilder private var placeholder: some View {
        if model.isUnavailable {
            ContentUnavailableView(
                "Alertes Qualitay indisponibles", systemImage: "bell.slash",
                description: Text("Cette version n'a pas d'adresse pour le service des Alertes Qualitay.")
            )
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
        VStack(alignment: .leading, spacing: ListRowMetrics.lineSpacing) {
            TitledInfoRow(
                title: row.title, titleWeight: row.isNew ? .bold : .regular,
                titleStyle: row.isNew ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary), titleTextStyle: row.titleStyle,
                info: RowInfo(leading: "par \(row.item.initiator)", trailing: QualityAlertAge.label(since: row.item.publishedAt, now: now))
            )
            Text(row.item.comment.isEmpty ? row.item.title : "\(row.item.title)\n\(row.item.comment)")
                .scaledFont(.footnote).rowSecondaryStyle()
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(row.accessibilityState)
    }
}

extension QualityAlertsModel.Row {
    /// The title's text style: a seen alert is regular, a new one bold (legacy `titleWeight`, `AQPlusView.swift:405-407` @ 87fe0d1c);
    /// body and headline share their size, headline alone is semibold.
    var titleStyle: Font.TextStyle { isNew ? .headline : .body }
}
