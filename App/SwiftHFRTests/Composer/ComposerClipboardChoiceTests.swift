import Foundation
@testable import SwiftHFR
import Testing

@MainActor
private final class ScriptedClipboard: ClipboardReading {
    var changeCount = 1
    var url: URL?
    var string: String?
}

/// The clipboard question is legacy's alert (`AnswerView.swift:530-566` @ 87fe0d1c, #2033): two buttons, no « Annuler », and the cancel
/// button inserts the plain tags.
@MainActor
struct ComposerClipboardChoiceTests {
    /// The question asked over « mot », ready to be answered.
    private struct Asked {
        let composer: ReplyComposerModel
        let formatting: ComposerFormattingModel
        let pending: ComposerFormattingModel.Pending
    }

    private func ask(_ target: ReplyFormattingTarget, selecting range: NSRange, clipboard text: String) async throws -> Asked {
        let clipboard = ScriptedClipboard()
        clipboard.string = text
        let composer = ComposerFixture.model(poster: ScriptedPoster([]))
        await composer.start()
        composer.update(text: "mot")
        let formatting = ComposerFormattingModel(composer: composer, clipboard: clipboard)
        formatting.selectedRange = range
        formatting.tap(target)
        let pending = try #require(formatting.pending)
        formatting.dismissPending() // SwiftUI clears the alert's state before the button's action runs
        return Asked(composer: composer, formatting: formatting, pending: pending)
    }

    private let word = NSRange(location: 0, length: 3)
    private let end = NSRange(location: 3, length: 0)

    @Test func aLinkOnASelectionAsksNonOui() async throws {
        let asked = try await ask(.bbCode(.url), selecting: word, clipboard: "https://example.org")
        #expect(asked.pending.declineTitle == "Non")
        #expect(asked.pending.acceptTitle == "Oui")
        #expect(asked.pending.message == "https://example.org")
        asked.formatting.acceptPending(asked.pending)
        #expect(asked.composer.text == "[url=https://example.org]mot[/url]")
    }

    @Test func nonWrapsTheSelectionInThePlainTag() async throws {
        let asked = try await ask(.bbCode(.url), selecting: word, clipboard: "https://example.org")
        asked.formatting.declinePending(asked.pending)
        #expect(asked.composer.text == "[url]mot[/url]")
    }

    @Test func aTextOnAnEmptySelectionAsksWithoutTheClipboardOrInsert() async throws {
        let asked = try await ask(.bbCode(.quote), selecting: end, clipboard: "extrait")
        #expect(asked.pending.declineTitle == "Sans le presse-papiers")
        #expect(asked.pending.acceptTitle == "Insérer")
        #expect(asked.pending.message == "Insérer « extrait » avec Citation ?")
        asked.formatting.acceptPending(asked.pending)
        #expect(asked.composer.text == "mot[quote]extrait[/quote]")
    }

    @Test func withoutTheClipboardThePlainTagsGoIn() async throws {
        let asked = try await ask(.bbCode(.bold), selecting: end, clipboard: "extrait")
        asked.formatting.declinePending(asked.pending)
        #expect(asked.composer.text == "mot[b][/b]")
    }

    /// The link tag on an empty selection is asked as any other tag: legacy has no « [url=XXX] » choice there.
    @Test func aLinkOnAnEmptySelectionIsAskedAsAnyTag() async throws {
        let asked = try await ask(.bbCode(.url), selecting: end, clipboard: "https://example.org/")
        #expect(asked.pending.acceptTitle == "Insérer")
        asked.formatting.acceptPending(asked.pending)
        #expect(asked.composer.text == "mot[url]https://example.org/[/url]")
    }
}
