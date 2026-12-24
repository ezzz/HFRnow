// Port of HFRswift/Swift/AnswerView.swift (`effectiveSubjectCharacterLimit`, `:444-446`; the counter, `:837-841`;
// `enforceSubjectCharacterLimit`, `:1381-1384`) @ 87fe0d1c (#1720). Differences: none.
/// The subject's length while typing. The send-time check (LOT-048) stays: it counts code units and refuses what HFR would cut.
extension ReplyComposerModel {
    /// The most characters a subject holds (HFR's own `maxlength`, `R45a`, `R45b`).
    static let subjectLimit = 70

    /// « N/70 », never past the limit.
    var subjectCounter: String { "\(min(subject.count, Self.subjectLimit))/\(Self.subjectLimit)" }

    /// The empty field's text (legacy `subjectPlaceholder`, `:385`; the new topic's, `MainWindow.swift:913`).
    var subjectPlaceholder: String { isNewTopic ? "Sujet du topic" : "Sujet du MP" }

    /// `subject`, cut at the limit. What the composer opens on is cut before it is shown, so the cut is no edit of the user's.
    static func withinSubjectLimit(_ subject: String) -> String { String(subject.prefix(subjectLimit)) }

    /// Cuts what was typed or pasted past the limit; does nothing otherwise.
    func enforceSubjectLimit() {
        guard subject.count > Self.subjectLimit else { return }
        update(subject: Self.withinSubjectLimit(subject))
    }
}
