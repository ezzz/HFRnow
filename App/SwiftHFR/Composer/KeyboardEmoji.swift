import Foundation

// Port of HFRswift/Swift/AnswerView.swift (`textView(_:shouldChangeTextIn:replacementText:)`, `:3292-3297`; `containsKeyboardEmoji`,
// `:3367-3373`) @ 87fe0d1c (#437, GAP-095, UXD-16). Difference: SwiftUI's `TextEditor` gives the text after the change, not the
// insertion, so what was inserted and where is read by comparing the two texts.
/// The insertions the composer's text refuses while typing: the ones that hold a keyboard emoji.
enum KeyboardEmoji {
    /// Legacy's rule, on scalars: shown as an emoji by default, or able to take a skin tone. ✅ and ☝ are caught although HFR keeps
    /// them; 🌶 is not although HFR cuts the message at it: the send-time check catches that one.
    static func isOne(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isEmojiPresentation || scalar.properties.isEmojiModifierBase
    }

    /// Whether `new` holds a keyboard emoji more times than `old`. Counted, not looked for between the first and last difference: one
    /// change can touch two places around an emoji that was already there (a rewrite, a passage moved).
    static func isAdded(from old: String, to new: String) -> Bool {
        let added = new.unicodeScalars.filter(isOne)
        guard !added.isEmpty else { return false }
        var known = Dictionary(old.unicodeScalars.lazy.filter(isOne).map { ($0, 1) }, uniquingKeysWith: +)
        return added.contains { scalar in
            known[scalar, default: 0] -= 1
            return known[scalar, default: 0] < 0
        }
    }

    /// The range of `old` (UTF-16) that `new` replaces: legacy's `range`. The two texts decide; `selection` only settles repeated
    /// characters, where several places give the same `new`, and is ignored when it does not explain it.
    static func replacedRange(from old: String, to new: String, selection: NSRange) -> NSRange {
        let (before, after) = (Array(old.utf16), Array(new.utf16))
        let kept = before.count - selection.length
        if selection.location >= 0, selection.length >= 0, selection.upperBound <= before.count, kept <= after.count,
           before[..<selection.location].elementsEqual(after[..<selection.location]),
           before[selection.upperBound...].elementsEqual(after.suffix(before.count - selection.upperBound)) {
            return selection
        }
        let start = zip(before, after).prefix { $0 == $1 }.count
        let end = zip(before[start...].reversed(), after[start...].reversed()).prefix { $0 == $1 }.count
        return NSRange(location: start, length: before.count - start - end)
    }
}
