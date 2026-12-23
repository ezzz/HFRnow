// Port of HFRswift/Swift/AnswerView.swift (`textView(_:shouldChangeTextIn:replacementText:)`, `:3292-3297`; `containsKeyboardEmoji`,
// `:3367-3373`) @ 87fe0d1c (#437, GAP-095, UXD-16). Difference: SwiftUI's `TextEditor` gives the text after the change, not the
// insertion, so the insertion is read by comparing the two texts.
/// The insertions the composer's text refuses while typing: the ones that hold a keyboard emoji.
enum KeyboardEmoji {
    /// Legacy's rule, on scalars: shown as an emoji by default, or able to take a skin tone. ✅ and ☝ are caught although HFR keeps
    /// them; 🌶 is not although HFR cuts the message at it: the send-time check catches that one.
    static func isIn(_ text: some Sequence<Unicode.Scalar>) -> Bool {
        text.contains { $0.properties.isEmojiPresentation || $0.properties.isEmojiModifierBase }
    }

    /// Whether going from `old` to `new` inserts a keyboard emoji. A deletion inserts nothing; an emoji already there is not looked at.
    static func isInserted(from old: String, to new: String) -> Bool {
        isIn(inserted(from: old, to: new))
    }

    /// What `new` holds between the start and the end it shares with `old`.
    private static func inserted(from old: String, to new: String) -> Substring.UnicodeScalarView {
        var (before, after) = (old[...].unicodeScalars, new[...].unicodeScalars)
        while let first = before.first, first == after.first {
            before.removeFirst()
            after.removeFirst()
        }
        while let last = before.last, last == after.last {
            before.removeLast()
            after.removeLast()
        }
        return after
    }
}
