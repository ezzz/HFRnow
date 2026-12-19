import Foundation

/// The one rule for « type a page number » (#1548, family L2 of #836): the page picker sheet (`ReaderPageSheet`, opened from the
/// reader's « … », a row menu's « Page numéro… » and the lists' « n / m », #1953) validates, words and sizes the entry through it, so
/// it never closes on nothing (#1154, #1535); `isExact` covers a lower-bound count (#980). Pure, so it is tested as it is.
/// Port of the validity check of `TopicPagePickerSheet` (`isInputValid`, `HFRswift/Swift/Common.swift:3130` @ 87fe0d1c).
struct PageEntryRule: Equatable {
    /// The title of every prompt that asks for a page (legacy sheet title).
    static let title = "Page numéro"

    /// The last page, at least 1.
    let total: Int
    /// Whether `total` is the real last page; false when it is only a lower bound (HFR's pager window), so later pages are accepted.
    let isExact: Bool

    init(total: Int, isExact: Bool = true) {
        self.total = max(total, 1)
        self.isExact = isExact
    }

    /// The page an entry names: digits (surrounding whitespace ignored) within 1...`total` (1 or more when `total` is only a lower
    /// bound), else nil (the entry is refused).
    func page(fromEntry text: String) -> Int? {
        guard let page = Self.number(fromEntry: text), page >= 1, !isExact || page <= total else { return nil }
        return page
    }

    /// The number an entry holds (surrounding whitespace ignored), whatever its range; nil when it is no number.
    static func number(fromEntry text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Whether the confirm button may be pressed for `text`: a refused entry never closes the prompt on nothing.
    func canSubmit(entry text: String) -> Bool { page(fromEntry: text) != nil }

    /// The range the entry must be in.
    var message: String {
        isExact ? "Choisir une page entre 1 et \(total)" : "Choisir une page à partir de 1 (au moins \(total) pages)"
    }

    /// The field's placeholder.
    var placeholder: String { isExact ? "1 à \(total)" : "Numéro" }
}
