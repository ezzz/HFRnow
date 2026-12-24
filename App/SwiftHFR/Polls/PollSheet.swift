import HFRModels
import SwiftUI

// Port of HFRswift/Swift/PollView.swift (PollSheet, PollContentView, PollResultRow) and HFRswift/Swift/MessagesView.swift:3296-3307,
// 5561-5565 (the toolbar button, `PollToolbarButton`) @ 87fe0d1c. Differences: the closed / already-voted notice HFR prints is shown;
// results bars use system colors (GAP-059).
/// The reader's poll entry (LOT-136): the poll button when the page has a poll, and the sheet.
struct ReaderPollFlow: ViewModifier {
    let model: TopicReaderModel
    /// The current account's services; its voter is nil when logged out, which shows the poll without a vote button.
    let composer: ComposerServices?
    @State private var sheet: PollModel?

    func body(content: Content) -> some View {
        content
            .toolbar {
                // None under an open composer (#653): its sheet could not show over the composer's.
                if let style = model.pollButtonStyle {
                    ToolbarItem(placement: .primaryAction) {
                        PollToolbarButton(style: style) {
                            sheet = model.pollModel(voter: composer?.pollVoter, account: composer?.account)
                        }
                    }
                }
            }
            .sheet(item: $sheet) { poll in PollSheet(model: poll) }
            .onChange(of: sheet != nil, initial: true) { _, isOpen in model.cover(.poll, isOpen: isOpen) }
    }
}

/// The poll: question, numbered answers to choose or results, HFR's notice and total, "Voter", and « Voir les résultats » under the
/// answers, which asks first (#684); an error is an alert, a counted vote shows the results and says nothing more, as legacy (#2056).
struct PollSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: PollModel

    var body: some View {
        ThemedNavigationStack {
            List {
                Section { ThemedRows { Text(model.poll.question).font(.headline) } }
                switch model.poll.kind {
                case .votable(let options, _): votingSection(options)
                case .results(let lines): resultsSection(lines)
                }
                if let notice = model.poll.notice {
                    Section { ThemedRows { Text(notice).font(.footnote).foregroundStyle(.secondary) } }
                }
                if let footer = model.poll.footer {
                    Section { ThemedRows { Text(footer).font(.footnote).foregroundStyle(.secondary) } }
                }
            }
            // Legacy's alert (`PollView.swift:218-225` @ 87fe0d1c, #2056).
            .alert(AlertTitles.error, isPresented: hasError, presenting: model.message) { _ in
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: $0)
            }
            .navigationTitle("Sondage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetCloseTextToolbarItem(isDisabled: model.phase == .sending) { dismiss() }
                if model.offersVote {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Voter") { Task { await model.vote() } }.disabled(!model.canVote)
                    }
                }
            }
            .interactiveDismissDisabled(model.phase == .sending)
            .overlay {
                // Legacy's dimmed sheet and glass panel (`PollView.swift:210-216` @ 87fe0d1c, #545).
                if model.isBusy {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    ProgressView().padding(20).floatingCard(.glass)
                }
            }
        }
        .alert(AlertTitles.pollResultsQuestion, isPresented: $model.asksToShowResults) {
            Button(AlertVerbs.cancel, role: .cancel) {}
            Button(AlertVerbs.showPollResults, role: .destructive) { Task { await model.showResults() } }
        } message: {
            Text(PollMessages.showResultsWarning)
        }
    }

    /// The error is on screen; « OK » forgets it.
    private var hasError: Binding<Bool> {
        Binding(get: { model.message != nil }, set: { if !$0 { model.forgetMessage() } })
    }

    @ViewBuilder
    private func votingSection(_ options: [PollOption]) -> some View {
        Section {
            ThemedRows {
                if let hint = PollMessages.choicesHint(maxChoices: model.poll.maxChoices) {
                    Text(hint).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(options) { option in
                    let isSelected = model.selected.contains(option.id)
                    Button { model.toggle(option.id) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: symbol(isSelected: isSelected))
                                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                .accessibilityHidden(true)
                            // Numbered, as legacy (`PollView.swift:250` @ 87fe0d1c, #2056).
                            Text(verbatim: "\(option.id). \(option.text)").foregroundStyle(.primary).multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.offersVote || model.phase == .sending)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                if model.offersVote {
                    Button(AlertVerbs.showPollResults) { model.askToShowResults() }.disabled(!model.canShowResults)
                }
                if model.voterMissing {
                    Text("Connectez-vous pour voter.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// A radio button, or a checkbox when the poll takes several answers (`PollView.swift:240-244` @ 87fe0d1c).
    private func symbol(isSelected: Bool) -> String {
        if model.poll.maxChoices == 1 { return isSelected ? "circle.inset.filled" : "circle" }
        return isSelected ? "checkmark.square.fill" : "square"
    }

    @ViewBuilder
    private func resultsSection(_ lines: [PollResult]) -> some View {
        Section {
            ThemedRows {
                ForEach(lines) { line in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(line.label)
                        ProgressView(value: min(max(line.percentage, 0), 100), total: 100)
                        Text("\(line.percentage.formatted(.number.precision(.fractionLength(1)))) % · \(votes(line.voteCount))")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func votes(_ count: Int) -> String { count == 1 ? "1 vote" : "\(count) votes" }
}
