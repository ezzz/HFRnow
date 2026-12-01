import SwiftUI

/// The « Minimum de citations » row of Réglages › Filtrer les posts: the picker and an ⓘ that shows, under the row, what the filter
/// and that minimum are (#1072, on this row rather than on the section header: a header button is styled as header text; inline
/// since #1495).
struct FilterMinimumQuotesRow: View {
    @Bindable var general: GeneralSettingsModel
    /// Starts the row with its explanation shown (hosted tests cannot tap).
    var showsExplanation = false

    var body: some View {
        SettingsInfoRow(infoLabel: FilteredPostsMessages.infoLabel, isExplained: showsExplanation) {
            Picker("Minimum de citations", selection: $general.filterMinimumQuotes) {
                ForEach(general.filterMinimumQuoteOptions, id: \.self) { Text("\($0)").tag($0) }
            }
        } explanation: {
            SettingsInfoText(FilteredPostsMessages.explanation)
        }
    }
}
