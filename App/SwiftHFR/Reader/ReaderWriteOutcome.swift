import HFRClient

/// How the latest write made from a reader ended: what a filter's batch that waited for it must not lose when it takes the reader's
/// place (`NavigationModel.openHeldBatch`, #2031).
enum ReaderWriteOutcome: Equatable, Sendable {
    /// HFR confirmed it: its sentence.
    case confirmed(String)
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

/// What is written or sent from a reader with its state outside `TopicReaderModel` (`composerProbes`).
enum ReaderWriteProbe: Hashable, Sendable {
    /// The edit or the delete of a message.
    case edit
    /// The author menu: the profile, and the private message it leads to.
    case privateMessage
    /// « Alerter »: the reason, the mail question, the alert being sent, its failure.
    case moderatorAlert
    /// « AQ »: the title, the check, the alert being sent.
    case qualityAlert
    /// « Bookmark »: the title, the consent question, the bookmark being written.
    case bookmark
}

/// What covers a reader while it is open, as its views report it (`TopicReaderModel.covers`).
enum ReaderCover: Hashable, Sendable {
    /// A sheet of the reader's screen: the search, the page number, the login, a smiley, an image, the in-app browser.
    case sheet
    /// The poll.
    case poll
    /// The system's share sheet.
    case share
}

extension TopicReaderModel {
    /// Something is being written or sent from this reader, or a sheet over it may hold typed text: a composer open or being prepared,
    /// an action of a message menu, a delete, an alert, a bookmark, a vote, « Marquer comme non lu ».
    private var isWriting: Bool {
        !composerSlotIsFree || !covers.isEmpty || isPerformingAction || isVoting || markUnreadState == .sending
            || composerProbes.values.contains { $0() }
    }

    /// Asks the message menu's alert, AQ and bookmark whether they are under way; they are replaced at each appearance.
    func watchWrites(alerts: ModeratorAlertModel, bookmarks: BookmarkActionModel, qualityAlerts: QualityAlertActionModel?) {
        composerProbes[.moderatorAlert] = { [weak alerts] in alerts?.isIdle == false }
        composerProbes[.bookmark] = { [weak bookmarks] in bookmarks?.isIdle == false }
        composerProbes[.qualityAlert] = { [weak qualityAlerts] in qualityAlerts?.isIdle == false }
    }

    /// `cover` opened or closed over this reader.
    func cover(_ cover: ReaderCover, isOpen: Bool) {
        if isOpen { covers.insert(cover) } else { covers.remove(cover) }
    }

    /// This reader and those its links pushed over it, the one on screen last.
    private var column: [TopicReaderModel] {
        var readers = [self]
        while let next = readers.last?.linkedReader { readers.append(next) }
        return readers
    }

    /// A write of this column may have been posted, and nothing else is under way: the member checks it.
    var hasWriteToCheck: Bool {
        column.contains { $0.writeOutcome == .toCheck } && !column.contains { $0.isWriting }
    }

    /// Nothing may take the place of this reader and of those over it: one is writing, or has a write the member must check.
    var holdsColumn: Bool {
        column.contains { $0.isWriting || $0.writeOutcome == .toCheck }
    }

    /// The reader on screen in this column: the last one its links pushed.
    var onScreen: TopicReaderModel { column.last ?? self }

    /// Whatever these readers had to say about a write is behind: the member started something else from the list.
    func forgetWriteOutcomes() {
        for reader in column { reader.writeOutcome = nil }
    }

    /// Says `outcome`, carried from the reader this one replaces.
    func show(_ outcome: ReaderWriteOutcome) {
        switch outcome {
        case .confirmed(let sentence): showConfirmation(sentence)
        case .toCheck: break
        }
    }
}
