import HFRClient

/// How the latest write made from a reader ended: what a filter's batch that waited for it must not lose when it takes the reader's
/// place (`NavigationModel.openHeldBatch`, #2031).
enum ReaderWriteOutcome: Equatable, Sendable {
    /// HFR confirmed it: its sentence.
    case confirmed(String)
    /// The end of a private message, as the reader says it.
    case notice(String)
    /// It may have been posted: the topic stays on screen for the member to check.
    case toCheck

    /// The outcome of a reply or an edit whose composer closes for `reason`; nil when nothing was sent.
    init?(closing reason: ReplyComposerModel.CloseReason) {
        switch reason {
        case .sent(let result): self = .confirmed(result.message)
        case .checkTopic: self = .toCheck
        case .keptDraft, .discardedDraft, .closedWithoutSaving: return nil
        }
    }
}

extension TopicReaderModel {
    /// Something is being written or sent from this reader: a composer open or being prepared, a delete, a vote.
    private var isWriting: Bool {
        !composerSlotIsFree || isVoting || composerProbes.values.contains { $0() }
    }

    /// This reader and those its links pushed over it, the one on screen last.
    private var column: [TopicReaderModel] {
        var readers = [self]
        while let next = readers.last?.linkedReader { readers.append(next) }
        return readers
    }

    /// Nothing may take the place of this reader and of those over it: one is writing, or has a write the member must check.
    var holdsColumn: Bool {
        column.contains { $0.isWriting || $0.writeOutcome == .toCheck }
    }

    /// The end of the latest write of the reader on screen in this column.
    var latestOutcome: ReaderWriteOutcome? { column.last?.writeOutcome }

    /// Whatever these readers had to say about a write is behind: the member started something else from the list.
    func forgetWriteOutcomes() {
        for reader in column { reader.writeOutcome = nil }
    }

    /// Says `outcome`, carried from the reader this one replaces.
    func show(_ outcome: ReaderWriteOutcome) {
        switch outcome {
        case .confirmed(let sentence): showConfirmation(sentence)
        case .notice(let text): showMenuFeedback(text)
        case .toCheck: break
        }
    }
}
