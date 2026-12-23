import Foundation
import Observation

/// The pasteboard as the formatting model reads it; the app's one is `SystemClipboard`, tests script it.
@MainActor
protocol ClipboardReading {
    /// Bumps every time the pasteboard content changes.
    var changeCount: Int { get }
    /// The pasteboard URL, if any.
    var url: URL? { get }
    /// The pasteboard text, if any.
    var string: String? { get }
}

// Port of HFRswift/Swift/AnswerView.swift (performFormatting, PendingClipboardInsertion, clipboard*Candidate)
// @ origin/master 21173e7 (GAP-085). Differences: a model instead of view @State, the pasteboard behind `ClipboardReading`.
/// State of the formatting toolbar (LOT-085): the caret, the colour palette and the clipboard confirmation.
///
/// It edits the text of a `ReplyComposerModel` through `ReplyTextInsertionEngine` and always says where the caret goes
/// (`cursorRevision` changes on every edit), so the editor never jumps to the end.
@MainActor
@Observable
final class ComposerFormattingModel {
    /// A confirmation waiting for the user: the clipboard holds something the tap could use.
    enum Pending: Equatable {
        case link(url: String, range: NSRange, changeCount: Int)
        case formatting(text: String, target: ReplyFormattingTarget, range: NSRange, changeCount: Int)
        /// `[url]` with nothing selected and a clipboard text: the two forms are offered (legacy tag 667).
        case linkChoice(text: String, range: NSRange, changeCount: Int)

        /// The question's message (French).
        var message: String {
            switch self {
            case .link(let url, _, _): url
            case .linkChoice(let text, _, _): ComposerFormattingModel.preview(text)
            case .formatting(let text, let target, _, _):
                "Insérer « \(ComposerFormattingModel.preview(text)) » avec \(target.label) ?"
            }
        }
    }

    /// The caret or selection, UTF-16; kept in step with the editor by the view.
    var selectedRange = NSRange(location: 0, length: 0)
    /// Changes whenever an edit sets `selectedRange`: the view moves the editor's caret then.
    private(set) var cursorRevision = 0
    /// The palette replaces the tag buttons.
    var isPaletteShown = false
    /// The clipboard question, when one is open.
    private(set) var pending: Pending?

    private let composer: ReplyComposerModel
    private let clipboard: any ClipboardReading
    /// A clipboard content already inserted or refused is not offered again (legacy `insertedClipboardChangeCount`).
    private var usedChangeCount: Int?

    /// A toolbar model editing `composer`'s text.
    init(composer: ReplyComposerModel, clipboard: any ClipboardReading) {
        self.composer = composer
        self.clipboard = clipboard
    }

    /// A toolbar button was tapped.
    func tap(_ target: ReplyFormattingTarget) {
        guard composer.canEdit else { return }
        let range = ReplyTextInsertionEngine.clamped(selectedRange, in: composer.text)
        // Legacy closes the palette on the colour tap, even when the clipboard question follows.
        if case .color = target { isPaletteShown = false }
        if case .bbCode(.url) = target, range.length > 0, let candidate = urlCandidate() {
            pending = .link(url: candidate.text, range: range, changeCount: candidate.changeCount)
            return
        }
        if case .bbCode(.url) = target, range.length == 0, let candidate = textCandidate() {
            pending = .linkChoice(text: candidate.text, range: range, changeCount: candidate.changeCount)
            return
        }
        if range.length == 0, let candidate = textCandidate() {
            pending = .formatting(text: candidate.text, target: target, range: range, changeCount: candidate.changeCount)
            return
        }
        apply(target, range: range)
    }

    /// The user accepted the clipboard (« Coller le lien » / « Insérer », #1180).
    func acceptPending(_ current: Pending) {
        if case .linkChoice = current {
            acceptLinkChoice(current, attribute: false)
            return
        }
        pending = nil
        switch current {
        case .link(let url, let range, let changeCount):
            usedChangeCount = changeCount
            commit(ReplyTextInsertionEngine.wrapSelectionWithURL(url, in: composer.text, selectedUTF16Range: range))
        case .formatting(let text, let target, let range, let changeCount):
            usedChangeCount = changeCount
            apply(target, range: range, clipboardText: text)
        case .linkChoice: break
        }
    }

    /// The user picked a form of the empty-selection link: `[url=<clipboard>][/url]` or `[url]<clipboard>[/url]`.
    func acceptLinkChoice(_ current: Pending, attribute: Bool) {
        guard case .linkChoice(let text, let range, let changeCount) = current else { return }
        pending = nil
        usedChangeCount = changeCount
        if attribute {
            commit(ReplyTextInsertionEngine.insertURLAttributeTags(text, in: composer.text, selectedUTF16Range: range))
        } else {
            apply(.bbCode(.url), range: range, clipboardText: text)
        }
    }

    /// The user refused the clipboard (« Insérer sans le presse-papiers », #1180): the plain tags go in.
    func declinePending(_ current: Pending) {
        pending = nil
        switch current {
        case .link(_, let range, _): apply(.bbCode(.url), range: range)
        case .formatting(_, let target, let range, _): apply(target, range: range)
        case .linkChoice(_, let range, _): apply(.bbCode(.url), range: range)
        }
    }

    /// « Annuler », or the question dismissed (Esc, a tap outside): nothing is inserted.
    func dismissPending() { pending = nil }

    /// Puts the caret at the end of the text (after a draft was restored, as legacy does on appear).
    func placeCaretAtEnd() {
        selectedRange = NSRange(location: composer.text.utf16.count, length: 0)
        cursorRevision += 1
    }

    /// The editor's text changed; a refused insertion leaves the caret or selection where it was, as legacy (#437).
    func type(_ newText: String) {
        refusedRange = composer.type(newText) ? selectedRange : nil
    }

    /// The selection before the insertion just refused: the editor moves its caret past what it inserted before it gives it back.
    @ObservationIgnored private var refusedRange: NSRange?

    /// The editor took the refused text: gives it the real text and the selection back.
    func dropRefusedInsertion() {
        guard let range = refusedRange else { return }
        refusedRange = nil
        composer.dropRefusedInsertion()
        selectedRange = range
        cursorRevision += 1
    }

    /// Whether the buttons act (the composer can edit).
    var isEnabled: Bool { composer.canEdit }

    /// The range a sheet (smiley picker, GIF panel, image upload) inserts at: saved when it opens, because the sheet takes
    /// focus and the live caret is then not trusted (#910).
    private var pickedRange = NSRange(location: 0, length: 0)

    /// A sheet is about to open: remembers the caret or selection it will insert at.
    func beginPick() { pickedRange = selectedRange }

    /// Inserts `snippet` (an image or GIF code) over the range saved by `beginPick()`.
    func insertPicked(_ snippet: String) {
        guard composer.canEdit else { return }
        selectedRange = pickedRange
        commit(ReplyTextInsertionEngine.insert(snippet, into: composer.text, selectedUTF16Range: pickedRange))
    }

    /// Inserts the smiley `code` between two spaces over the range saved by `beginPick()`, the caret right after it (#910,
    /// LOT-104). False, nothing changed, when the editor does not accept typing.
    @discardableResult
    func insert(smiley code: String) -> Bool {
        guard composer.canEdit else { return false }
        insertPicked(SmileyInsertion.snippet(for: code))
        return true
    }

    /// The caret (no selection, as legacy's edit-menu item, `AnswerView.swift:3343-3362` @ 87fe0d1c) is strictly inside a quote's
    /// content: « Fractionner la citation » is offered (#1707).
    var canSplitQuote: Bool {
        composer.canEdit && selectedRange.length == 0
            && ReplyTextInsertionEngine.splitQuote(in: composer.text, atUTF16Offset: selectedRange.location) != nil
    }

    /// Splits the quote around the caret; false when the caret is not inside one.
    @discardableResult
    func splitQuoteAtCaret() -> Bool {
        guard composer.canEdit, selectedRange.length == 0,
              let result = ReplyTextInsertionEngine.splitQuote(in: composer.text, atUTF16Offset: selectedRange.location)
        else { return false }
        commit(result)
        return true
    }

    // MARK: - Control row (#653)

    /// "Aa" toggles the bar (legacy `isFormattingBarPresented`, hidden when the composer opens, `AnswerView.swift:367`, `:1040-1053`
    /// @ 87fe0d1c).
    private(set) var isBarShown = false

    /// "Aa": shows or hides the bar; hiding it closes the palette, as legacy.
    func toggleBar() {
        isBarShown.toggle()
        if !isBarShown { isPaletteShown = false }
    }

    /// "Annuler": the text before the last change, the caret at its end (legacy `performUndo`, `AnswerView.swift:1352-1362`).
    func undo() {
        guard composer.canUndo else { return }
        composer.undo()
        moveCaret(to: composer.text.utf16.count)
    }

    /// "Rétablir": the last undone change, the caret at its end (legacy `performRedo`, `AnswerView.swift:1364-1374`).
    func redo() {
        guard composer.canRedo else { return }
        composer.redo()
        moveCaret(to: composer.text.utf16.count)
    }

    /// "Vider le texte": the caret at the start (legacy `clearComposer`, `AnswerView.swift:1345-1350`).
    func clear() {
        guard composer.canClear else { return }
        composer.clearText()
        moveCaret(to: 0)
    }

    private func moveCaret(to location: Int) {
        selectedRange = NSRange(location: location, length: 0)
        cursorRevision += 1
    }

    private func apply(_ target: ReplyFormattingTarget, range: NSRange, clipboardText: String? = nil) {
        commit(ReplyTextInsertionEngine.wrapWithBBCode(
            rawTag: target.rawTag, in: composer.text, selectedUTF16Range: range, textForEmptySelection: clipboardText
        ))
        isPaletteShown = false
    }

    private func commit(_ result: ReplyTextInsertionResult) {
        composer.update(text: result.text)
        selectedRange = NSRange(location: result.cursorLocationUTF16, length: 0)
        cursorRevision += 1
    }

    private func textCandidate() -> (text: String, changeCount: Int)? {
        let count = clipboard.changeCount
        guard count != usedChangeCount, let text = clipboard.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (text, count)
    }

    private func urlCandidate() -> (text: String, changeCount: Int)? {
        let count = clipboard.changeCount
        guard count != usedChangeCount else { return nil }
        if let url = clipboard.url, Self.isHTTP(url) { return (url.absoluteString, count) }
        guard let string = clipboard.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: string), Self.isHTTP(url) else { return nil }
        return (string, count)
    }

    private static func isHTTP(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// One line, at most 140 characters, as the legacy alert shows it.
    nonisolated static func preview(_ text: String) -> String {
        let line = text.replacing("\r\n", with: " ").replacing("\n", with: " ").replacing("\r", with: " ")
        return line.count > 140 ? String(line.prefix(140)) + "…" : line
    }
}
