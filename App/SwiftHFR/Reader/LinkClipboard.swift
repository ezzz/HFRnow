import UIKit

/// « Copier le lien », written once (#1547, family W of #836): one pasteboard form (the address as a string), one sentence. The
/// caller shows the sentence through its own notice, which announces itself to VoiceOver (reader toast, viewer banner, menu feedback).
enum LinkClipboard {
    /// What the user is told after a copy.
    static let confirmation = "Lien copié"

    /// Puts `url` on `pasteboard` as a string and returns the sentence to show.
    @MainActor @discardableResult
    static func copy(_ url: URL, to pasteboard: UIPasteboard = .general) -> String {
        pasteboard.string = url.absoluteString
        return confirmation
    }
}
