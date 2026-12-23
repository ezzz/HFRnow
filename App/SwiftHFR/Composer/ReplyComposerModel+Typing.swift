/// Typing in the editor (#437): what legacy's editor refuses never reaches the text, its history or its draft.
extension ReplyComposerModel {
    /// What the editor shows: the text, or for one update the text with the insertion just refused.
    ///
    /// The editor already shows what was typed when it asks. A value that never moved would leave it there, so it goes to the
    /// refused text and back (`dropRefusedInsertion()`).
    var editorText: String { refusedText ?? text }

    /// The editor's text changed by the keyboard, a paste or a deletion. An insertion that holds a keyboard emoji is refused whole
    /// and nothing is said, as legacy (`KeyboardEmoji`). Returns whether the change was refused.
    @discardableResult
    func type(_ newText: String) -> Bool {
        guard canEdit, KeyboardEmoji.isInserted(from: text, to: newText) else {
            refusedText = nil
            update(text: newText)
            return false
        }
        refusedText = newText
        return true
    }

    /// The editor took the refused text: back to the real one.
    func dropRefusedInsertion() { refusedText = nil }
}
