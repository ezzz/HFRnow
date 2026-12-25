import Foundation

/// Typing in the editor (#437): what legacy's editor refuses never reaches the text, its history or its draft.
extension ReplyComposerModel {
    /// A change the composer refused: what the editor shows, and the selection it had before.
    struct RefusedInsertion: Equatable {
        let text: String
        let selection: NSRange
    }

    /// What the editor shows: the text, or for one update the text with the insertion just refused.
    ///
    /// The editor already shows what was typed when it asks. A value that never moved would leave it there, so it goes to the
    /// refused text and back (`takeRefusedInsertion()`).
    var editorText: String { refused?.text ?? text }

    /// The editor's text changed by the keyboard, a paste, a deletion or the system's undo. A change that adds a keyboard emoji is
    /// refused whole and nothing is said, as legacy (`KeyboardEmoji`); `selection` is the editor's, as last known.
    ///
    /// The system's undo does not ask legacy's rule, and `TextEditor` does not tell it from typing: a text the composer already had is
    /// taken for one. Typing again, at the same place, an emoji just deleted is therefore accepted too.
    func type(_ newText: String, selection: NSRange) {
        guard canEdit, KeyboardEmoji.isAdded(from: text, to: newText), !history.holds(newText) else {
            refused = nil
            update(text: newText)
            return
        }
        let range = KeyboardEmoji.replacedRange(from: text, to: newText, selection: selection)
        refused = RefusedInsertion(text: newText, selection: range)
    }

    /// The editor took the refused text: back to the real one. Returns the selection to give back; nil with nothing refused.
    func takeRefusedInsertion() -> NSRange? {
        defer { refused = nil }
        return refused?.selection
    }
}
